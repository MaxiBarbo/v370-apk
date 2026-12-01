import 'dart:io';
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'v370_order_code.dart';

/// Local MVP1 QR protocol. The visible order code is never reused in this DB.
/// No URL, customer details, or network dependency.
class V370OrderLabel {
  V370OrderLabel._();

  static const pageFormat = PdfPageFormat(
    50 * PdfPageFormat.mm,
    30 * PdfPageFormat.mm,
  );
  static const _prefix = 'V370:O:';

  static String qrPayload(String code) {
    final number = V370OrderCode.parse(code);
    if (number == null || V370OrderCode.format(number) != code) {
      throw const FormatException('Invalid canonical order code');
    }
    return '$_prefix$code';
  }

  /// Used by the future scanner; reject URLs, unrelated or noncanonical codes.
  static String? codeFromQr(String payload) {
    if (!payload.startsWith(_prefix) || payload.length > 40) return null;
    final code = payload.substring(_prefix.length);
    final number = V370OrderCode.parse(code);
    if (number == null || V370OrderCode.format(number) != code) return null;
    return code;
  }

  /// Standard PDF fonts are local and support Latin-1, including Spanish.
  /// Normalize control characters and unsupported glyphs only on the label.
  static String printable(Object? value, String fallback, {bool extended = false}) {
    final raw = (value?.toString() ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();
    if (raw.isEmpty) return fallback;
    final cleaned = raw.replaceAll('–', '-').replaceAll('—', '-')
        .replaceAll('…', '...').replaceAll('’', "'")
        .replaceAll('“', '"').replaceAll('”', '"');
    return String.fromCharCodes(cleaned.runes.map((r) =>
        (r >= 32 && r <= 255 && !(r >= 127 && r <= 159)) ||
            (extended && r >= 0x0100 && r <= 0x017f) ? r : 63));
  }

  /// Truncate at the measured width, including an explicit continuation marker.
  static String fitLine(String text, double maxWidth, double Function(String) width) {
    if (width(text) <= maxWidth) return text;
    if (width('...') > maxWidth) return '';
    var end = text.length;
    // Binary search: all input is normalized to single-unit printable text.
    var low = 0;
    while (low < end) {
      final mid = (low + end + 1) ~/ 2;
      if (width('${text.substring(0, mid).trimRight()}...') <= maxWidth) {
        low = mid;
      } else {
        end = mid - 1;
      }
    }
    return '${text.substring(0, low).trimRight()}...';
  }

  static List<String> issueLines(String text, double maxWidth, double Function(String) width) {
    if (width(text) <= maxWidth) return [text];
    var cut = 0;
    while (cut < text.length && width(text.substring(0, cut + 1)) <= maxWidth) {
      cut++;
    }
    if (cut == 0) return [fitLine(text, maxWidth, width)];
    final space = text.lastIndexOf(' ', cut);
    if (space > 0) cut = space;
    return [text.substring(0, cut).trimRight(),
      fitLine(text.substring(cut).trimLeft(), maxWidth, width)];
  }

  /// Prefer local Android fonts. If the device has no compatible static TTF,
  /// retain the standard PDF fonts and the existing character normalization.
  static Future<(pw.Font, pw.Font)?> _androidFonts() async {
    if (!Platform.isAndroid) return null;
    for (final pair in [
      ['NotoSans-Regular.ttf', 'NotoSans-Bold.ttf'],
      ['Roboto-Regular.ttf', 'Roboto-Bold.ttf'],
      ['DroidSans.ttf', 'DroidSans-Bold.ttf'],
    ]) {
      try {
        final regular = await File('/system/fonts/${pair[0]}').readAsBytes();
        final bold = await File('/system/fonts/${pair[1]}').readAsBytes();
        return (pw.Font.ttf(ByteData.sublistView(regular)),
            pw.Font.ttf(ByteData.sublistView(bold)));
      } catch (_) {
        // Try the next font family, or retain the offline standard fallback.
      }
    }
    return null;
  }

  static Future<Uint8List> build({
    required String code,
    required Object? brand,
    required Object? model,
    required Object? color,
    required Object? customer,
    required Object? phone,
    required Object? issue,
    required DateTime? receivedAt,
    bool english = false,
    bool useAndroidFonts = true,
  }) async {
    final payload = qrPayload(code);
    final document = pw.Document(title: 'v370 $code');
    final fonts = useAndroidFonts ? await _androidFonts() : null;
    final regular = fonts?.$1 ?? pw.Font.helvetica();
    final bold = fonts?.$2 ?? pw.Font.helveticaBold();
    final missing = english ? 'Not recorded' : 'Sin registrar';
    final date = receivedAt == null ? missing :
        '${receivedAt.day.toString().padLeft(2, '0')}/'
        '${receivedAt.month.toString().padLeft(2, '0')}/${receivedAt.year}';
    final device = printable(
      [brand, model].where((v) => v != null && v.toString().trim().isNotEmpty)
          .map((v) => v.toString().trim()).join(' '), missing, extended: fonts != null);
    final colorText = 'Color: ${printable(color, missing, extended: fonts != null)}';
    final customerText = '${english ? 'Customer' : 'Cliente'}: ${printable(customer, missing, extended: fonts != null)}';
    final phoneText = printable(phone, missing, extended: fonts != null);
    final issueText = printable(issue, missing, extended: fonts != null);

    try {
    document.addPage(pw.Page(
      pageFormat: pageFormat,
      margin: pw.EdgeInsets.zero,
      build: (context) {
        double measure(String value, double size, bool strong) =>
            (strong ? bold : regular).getFont(context).stringMetrics(value).advanceWidth * size;
        pw.Widget line(double x, double y, double width, double height,
            String text, double size, {bool strong = false, bool right = false,
              bool shrink = false}) {
          var fontSize = size;
          if (shrink) {
            while (fontSize > 5.5 && measure(text, fontSize, strong) > width - 1) {
              fontSize -= .25;
            }
          }
          final content = fitLine(text, width - 1,
              (s) => measure(s, fontSize, strong));
          return pw.Positioned(left: x, top: y, child: pw.SizedBox(
            width: width, height: height,
            child: pw.Align(
              alignment: right ? pw.Alignment.centerRight : pw.Alignment.centerLeft,
              child: pw.Text(content, maxLines: 1, softWrap: false,
                overflow: pw.TextOverflow.clip,
                style: pw.TextStyle(font: strong ? bold : regular,
                  fontSize: fontSize, color: PdfColors.black)),
            ),
          ));
        }
        pw.Widget rule(double y) => pw.Positioned(left: 4, top: y,
          child: pw.Container(width: pageFormat.width - 8, height: .4,
            color: PdfColors.black));
        final lines = issueLines(issueText, pageFormat.width - 9,
            (s) => measure(s, 6.2, true));
        return pw.SizedBox(width: pageFormat.width, height: pageFormat.height,
          child: pw.Stack(children: [
            line(4, 2.6, 27, 9, 'v370', 8, strong: true),
            line(31, 2.6, pageFormat.width - 35, 9,
                '${english ? 'Received' : 'Ingreso'}: $date', 5.8, right: true),
            rule(12),
            line(4, 13, 87, 15, code, 12.5, strong: true, shrink: true),
            line(4, 28, 87, 8, device, 7, strong: true, shrink: true),
            line(4, 36, 87, 7, colorText, 6.1),
            line(4, 43, 87, 7, customerText, 6.1),
            line(4, 50, 87, 8, phoneText, 7.1, strong: true, shrink: true),
            // The white margin is at least four QR modules even for version 1.
            pw.Positioned(left: pageFormat.width - 48, top: 13,
              child: pw.Container(width: 45, height: 45, color: PdfColors.white,
                padding: const pw.EdgeInsets.all(6.5),
                child: pw.BarcodeWidget(data: payload, barcode: pw.Barcode.qrCode(),
                  drawText: false, color: PdfColors.black,
                  backgroundColor: PdfColors.white))),
            rule(59),
            line(4, 60, pageFormat.width - 8, 8,
                english ? 'REPORTED FAULT' : 'FALLA DECLARADA', 5.8, strong: true),
            for (var i = 0; i < lines.length; i++)
              line(4, 68 + i * 7.3, pageFormat.width - 8, 7.3,
                lines[i], 6.2, strong: true),
          ]));
      },
    ));
    return await document.save();
    } catch (_) {
      if (fonts == null) rethrow;
      // Some Android builds ship variable fonts unsupported by this PDF engine.
      return build(code: code, brand: brand, model: model, color: color,
        customer: customer, phone: phone, issue: issue, receivedAt: receivedAt,
        english: english, useAndroidFonts: false);
    }
  }
}

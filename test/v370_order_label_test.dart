import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:v370_apk/v370_order_code.dart';
import 'package:v370_apk/v370_order_label.dart';

void main() {
  test('QR is canonical, local, and free of contact data', () {
    for (final code in [
      'A-001',
      'A-999',
      'B-001',
      'AA-001',
      V370OrderCode.format(V370OrderCode.maxNumber),
    ]) {
      final qr = V370OrderLabel.qrPayload(code);
      expect(qr, 'V370:O:$code');
      expect(V370OrderLabel.codeFromQr(qr), code);
    }
    for (final invalid in [
      'V370:O:A-000',
      'V370:O:a-001',
      'V370:O:V370-001',
      'V370:O:A-001\n',
      'https://example.com/A-001',
      '',
      'A-001',
    ]) {
      expect(V370OrderLabel.codeFromQr(invalid), isNull);
    }
    expect(() => V370OrderLabel.qrPayload('V370-001'), throwsFormatException);
  });

  test('label text is normalized and truncated without changing source', () {
    double measure(String s) => s.length.toDouble();
    expect(V370OrderLabel.printable(null, 'Sin registrar'), 'Sin registrar');
    expect(
      V370OrderLabel.printable('  García\n   táctil 😀 ', ''),
      'García táctil ?',
    );
    expect(V370OrderLabel.printable('Łukasz', '', extended: true), 'Łukasz');
    expect(V370OrderLabel.printable('Łukasz', ''), '?ukasz');
    expect(V370OrderLabel.fitLine('1234567890', 7, measure), '1234...');
    final lines = V370OrderLabel.issueLines(
      'Pantalla rota. No carga. No responde.',
      14,
      measure,
    );
    expect(lines, hasLength(2));
    expect(lines.every((s) => s.length <= 14), isTrue);
    expect(lines.last, endsWith('...'));
  });

  test('generates a single exact-size PDF for normal, long and missing fields', () async {
    for (final variant in [0, 1, 2]) {
      final long = List.filled(
        100,
        'Descripción extensa con acentos y 😀',
      ).join(' ');
      final bytes = await V370OrderLabel.build(
        code: variant == 1
            ? V370OrderCode.format(V370OrderCode.maxNumber)
            : 'A-001',
        brand: variant == 2 ? null : 'Samsung',
        model: variant == 1
            ? long
            : variant == 2
            ? null
            : 'Galaxy S22',
        color: variant == 2 ? null : 'Negro',
        customer: variant == 1
            ? long
            : variant == 2
            ? null
            : 'Homero García',
        phone: variant == 2 ? null : '+54 9 341 555 0000',
        issue: variant == 1
            ? long
            : variant == 2
            ? null
            : 'Pantalla rota. No responde al táctil.',
        receivedAt: variant == 2 ? null : DateTime(2026, 11, 30),
        english: variant == 2,
      );
      expect(bytes.length, greaterThan(100));
      final source = latin1.decode(bytes);
      expect(source, startsWith('%PDF-'));
      final boxes = RegExp(
        r'/MediaBox\s*\[\s*([-\d.]+)\s+([-\d.]+)\s+([-\d.]+)\s+([-\d.]+)\s*\]',
      ).allMatches(source).toList();
      expect(boxes, hasLength(1));
      expect(
        double.parse(boxes.single.group(3)!),
        closeTo(50 * 72 / 25.4, .02),
      );
      expect(
        double.parse(boxes.single.group(4)!),
        closeTo(30 * 72 / 25.4, .02),
      );
    }
  });
}

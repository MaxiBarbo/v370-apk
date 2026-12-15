import 'package:flutter_test/flutter_test.dart';
import 'package:v370_apk/v370_order_label.dart';
import 'package:v370_apk/v370_order_qr.dart';

void main() {
  test('accepts existing v370 labels without transforming their codes', () {
    for (final code in ['A-001', 'A-999', 'B-001', 'Z-999', 'AA-001']) {
      expect(V370OrderQr.codes([V370OrderLabel.qrPayload(code)]), {code});
    }
  });
  test('ignores unrelated and noncanonical QR payloads', () {
    expect(
      V370OrderQr.codes([
        null,
        '',
        'A-001',
        'https://example.org',
        'V370:O:a-001',
        'V370:O:A-000',
        'V370:O:V370-001',
        'V370:O:A-001\n',
      ]),
      isEmpty,
    );
  });
  test('deduplicates repeated reads and flags ambiguous captures', () {
    expect(V370OrderQr.codes(['V370:O:A-001', 'V370:O:A-001']), {'A-001'});
    expect(V370OrderQr.codes(['V370:O:A-001', 'V370:O:B-001']), {
      'A-001',
      'B-001',
    });
  });
}

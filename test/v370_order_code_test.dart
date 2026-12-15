import 'package:flutter_test/flutter_test.dart';
import 'package:v370_apk/v370_order_code.dart';

void main() {
  test('order series transitions and round trips', () {
    final cases = <int, String>{
      1: 'A-001',
      999: 'A-999',
      1000: 'B-001',
      25974: 'Z-999',
      25975: 'AA-001',
      26973: 'AA-999',
      26974: 'AB-001',
      701298: 'ZZ-999',
      701299: 'AAA-001',
    };
    for (final entry in cases.entries) {
      expect(V370OrderCode.format(entry.key), entry.value);
      expect(V370OrderCode.parse(entry.value), entry.key);
    }
    expect(
      V370OrderCode.parse(V370OrderCode.format(V370OrderCode.maxNumber)),
      V370OrderCode.maxNumber,
    );
  });
  test('legacy aliases and invalid references', () {
    expect(V370OrderCode.normalize('v370-001'), 'A-001');
    expect(V370OrderCode.normalize('V370-1000'), 'B-001');
    for (final value in [
      'A-000',
      'A-1000',
      'V370-0',
      'A001',
      'Z-99',
      '',
      'ZZZZZZZZZZZZZZZZZZZZZ-999',
    ]) {
      expect(V370OrderCode.parse(value), isNull);
    }
    expect(() => V370OrderCode.format(0), throwsRangeError);
  });
}

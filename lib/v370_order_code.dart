// Public order references are independent of SQLite row identities.
class V370OrderCode {
  const V370OrderCode._();

  static const maxNumber = 9007199254740991;
  static final _legacy = RegExp(r'^V370-([0-9]+)$');
  static final _current = RegExp(r'^([A-Z]+)-([0-9]{3})$');

  static String format(int number) {
    if (number < 1 || number > maxNumber) {
      throw RangeError.range(number, 1, maxNumber);
    }
    var series = (number - 1) ~/ 999 + 1;
    final suffix = (number - 1) % 999 + 1;
    var letters = '';
    while (series > 0) {
      series--;
      letters = String.fromCharCode(65 + series % 26) + letters;
      series ~/= 26;
    }
    return '$letters-${suffix.toString().padLeft(3, '0')}';
  }

  static int? parse(String code) {
    final old = _legacy.firstMatch(code);
    if (old != null && old.group(0) == code) {
      final n = int.tryParse(old.group(1)!);
      return n != null && n > 0 && n <= maxNumber ? n : null;
    }
    final match = _current.firstMatch(code);
    if (match == null || match.group(0) != code) return null;
    final suffix = int.parse(match.group(2)!);
    if (suffix == 0) return null;
    var series = 0;
    final maxSeries = (maxNumber - 1) ~/ 999 + 1;
    for (final c in match.group(1)!.codeUnits) {
      final digit = c - 64;
      if (series > (maxSeries - digit) ~/ 26) return null;
      series = series * 26 + digit;
    }
    final number = (series - 1) * 999 + suffix;
    return number <= maxNumber ? number : null;
  }

  static String? normalize(String code) {
    final n = parse(code.trim().toUpperCase());
    return n == null ? null : format(n);
  }
}

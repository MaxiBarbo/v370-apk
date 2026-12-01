import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class V370NotificationPreferences {
  V370NotificationPreferences._();

  static final instance = V370NotificationPreferences._();

  static const _storage = FlutterSecureStorage();
  static const _key = 'v370_notification_preferences_v1';

  static const Map<String, dynamic> defaults = {
    'enabled': true,
    'pickupEnabled': true,
    'pickupMinutes': 60,
    'repairEnabled': true,
    'repairHours': 24,
    'impedimentEnabled': true,
    'impedimentHours': 24,
    'budgetEnabled': true,
    'budgetHours': 48,
    'personalEnabled': true,
    'soundEnabled': true,
    'vibrationEnabled': true,
    'quietEnabled': false,
    'quietStartMinutes': 1320,
    'quietEndMinutes': 480,
  };

  Future<Map<String, dynamic>> load() async {
    final values = Map<String, dynamic>.from(defaults);
    final raw = await _storage.read(key: _key);

    if (raw == null || raw.isEmpty) {
      return values;
    }

    try {
      final decoded = jsonDecode(raw);

      if (decoded is Map<String, dynamic>) {
        for (final entry in defaults.entries) {
          final value = decoded[entry.key];

          if (entry.value is bool && value is bool) {
            values[entry.key] = value;
          } else if (entry.value is int && value is int) {
            if (_validInt(entry.key, value)) {
              values[entry.key] = value;
            }
          }
        }
      }
    } on FormatException {
      return values;
    }

    return values;
  }

  bool _validInt(String key, int value) {
    switch (key) {
      case 'pickupMinutes':
        return const [30, 60, 120].contains(value);
      case 'repairHours':
      case 'impedimentHours':
        return const [12, 24, 48].contains(value);
      case 'budgetHours':
        return const [24, 48, 72].contains(value);
      case 'quietStartMinutes':
      case 'quietEndMinutes':
        return value >= 0 && value < 1440;
      default:
        return false;
    }
  }

  Future<void> save(Map<String, dynamic> values) async {
    final validated = Map<String, dynamic>.from(defaults);

    for (final entry in defaults.entries) {
      final value = values[entry.key];

      if (entry.value is bool && value is bool) {
        validated[entry.key] = value;
      } else if (entry.value is int && value is int) {
        if (_validInt(entry.key, value)) {
          validated[entry.key] = value;
        }
      }
    }

    await _storage.write(key: _key, value: jsonEncode(validated));
  }

  Future<void> reset() async {
    await _storage.delete(key: _key);
  }
}

import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class V370ReminderRegistry {
  V370ReminderRegistry._();

  static final instance = V370ReminderRegistry._();

  static const _storage = FlutterSecureStorage();
  static const _key = 'v370_reminder_registry_v1';
  static const firstId = 1000000;
  static const lastId = 2147483646;

  Future<Map<String, Map<String, dynamic>>> load() async {
    final raw = await _storage.read(key: _key);

    if (raw == null || raw.isEmpty) {
      return {};
    }

    final decoded = jsonDecode(raw);

    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Invalid reminder registry');
    }

    final result = <String, Map<String, dynamic>>{};

    for (final entry in decoded.entries) {
      final value = entry.value;

      if (value is! Map<String, dynamic>) {
        throw const FormatException('Invalid reminder entry');
      }

      final id = value['id'];

      if (id is! int || id < firstId || id > lastId) {
        throw const FormatException('Invalid reminder ID');
      }

      result[entry.key] = value;
    }

    final ids = result.values.map((value) => value['id']).toList();

    if (ids.toSet().length != ids.length) {
      throw const FormatException('Duplicate reminder ID');
    }

    return result;
  }

  Future<void> save(Map<String, Map<String, dynamic>> records) async {
    await _storage.write(key: _key, value: jsonEncode(records));
  }

  int allocateId(
    Map<String, Map<String, dynamic>> records, {
    Iterable<int> reservedIds = const [],
  }) {
    final used = <int>{
      ...reservedIds,
      ...records.values.map((record) => record['id'] as int),
    };

    var id = firstId;

    while (used.contains(id)) {
      id++;

      if (id > lastId) {
        throw StateError('Reminder ID range exhausted');
      }
    }

    return id;
  }
}

import 'dart:convert';

import 'v370_notifications.dart';
import 'v370_notification_preferences.dart';
import 'v370_reminder_coordinator.dart';
import 'v370_reminder_registry.dart';

class V370ReminderSync {
  V370ReminderSync._();

  static final instance = V370ReminderSync._();

  final _registry = V370ReminderRegistry.instance;
  final _notifications = V370Notifications.instance;

  Future<void> _queue = Future<void>.value();

  Future<void> synchronize({
    required Future<List<V370ReminderCandidate>> Function() loadCandidates,
    bool english = false,
  }) {
    final operation = _queue.then((_) => _synchronize(loadCandidates, english));

    _queue = operation.then<void>(
      (_) {},
      onError: (Object error, StackTrace stack) {},
    );

    return operation;
  }

  Future<void> _synchronize(
    Future<List<V370ReminderCandidate>> Function() loadCandidates,
    bool english,
  ) async {
    final candidates = await loadCandidates();

    final prefs = await V370NotificationPreferences.instance.load();

    final records = await _registry.load();

    final pending = await _notifications.pending();

    final pendingIds = pending.map((item) => item.id).toSet();

    final desired = <String, V370ReminderCandidate>{};

    for (final candidate in candidates) {
      if (candidate.date.isAfter(DateTime.now())) {
        if (desired.containsKey(candidate.key)) {
          throw StateError('Duplicate reminder key');
        }

        desired[candidate.key] = candidate;
      }
    }

    for (final key in records.keys.toList()) {
      if (!desired.containsKey(key)) {
        final id = records[key]!['id'] as int;

        await _notifications.cancel(id);

        records.remove(key);
        pendingIds.remove(id);

        await _registry.save(records);
      }
    }

    for (final candidate in desired.values) {
      final signature = jsonEncode({
        'date': candidate.date.millisecondsSinceEpoch,
        'title': candidate.title,
        'body': candidate.body,
        'type': candidate.type.name,
        'english': english,
        'preferences': prefs,
      });

      final previous = records[candidate.key];

      final id =
          previous?['id'] as int? ??
          _registry.allocateId(records, reservedIds: pendingIds);

      if (previous?['signature'] == signature && pendingIds.contains(id)) {
        continue;
      }

      if (!candidate.date.isAfter(DateTime.now())) {
        continue;
      }

      records[candidate.key] = {
        'id': id,
        'orderCode': candidate.orderCode,
        'signature': null,
        'type': candidate.type.name,
        'date': candidate.date.millisecondsSinceEpoch,
      };

      await _registry.save(records);

      await _notifications.schedule(
        id: id,
        title: candidate.title,
        body: candidate.body,
        date: candidate.date,
        payload: candidate.orderCode,
        english: english,
        type: candidate.type,
      );

      records[candidate.key]!['signature'] = signature;

      await _registry.save(records);

      pendingIds.add(id);
    }
  }
}

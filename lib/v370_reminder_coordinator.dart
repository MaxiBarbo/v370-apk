import 'v370_notifications.dart';

import 'dart:convert';

class V370PlanningReminderData {
  const V370PlanningReminderData({required this.forecast, required this.waits});

  final DateTime? forecast;
  final List<Map<String, dynamic>> waits;
}

class V370ReminderCoordinator {
  V370ReminderCoordinator._();

  static final instance = V370ReminderCoordinator._();

  DateTime day(DateTime date) => DateTime(date.year, date.month, date.day);

  DateTime fromMs(int ms) => day(DateTime.fromMillisecondsSinceEpoch(ms));

  V370PlanningReminderData readPlanning(Map<String, Object?> order) {
    final today = day(DateTime.now());
    final raw = order['planning_json'] as String?;

    final data = raw == null || raw.isEmpty
        ? <String, dynamic>{}
        : Map<String, dynamic>.from(jsonDecode(raw) as Map);

    final waits = ((data['waits'] as List?) ?? [])
        .map((w) => Map<String, dynamic>.from(w as Map))
        .toList();

    final active = waits.where((w) => w['end'] == null).toList();

    final base = fromMs(data['base'] as int? ?? today.millisecondsSinceEpoch);

    var latest = base;
    var partial = base;

    for (final w in waits) {
      final ms = (w['end'] ?? w['expected']) as int?;

      if (ms == null) continue;

      final date = fromMs(ms);

      if (w['blocking'] == true && date.isAfter(latest)) {
        latest = date;
      }

      if (w['end'] == null && date.isAfter(partial)) {
        partial = date;
      }
    }

    final days = data['days'] as int?;
    final unknown = active.any((w) => w['expected'] == null);

    DateTime? forecast = days == null || unknown
        ? null
        : DateTime(latest.year, latest.month, latest.day + days);

    if (forecast != null && partial.isAfter(forecast)) {
      forecast = partial;
    }

    return V370PlanningReminderData(forecast: forecast, waits: active);
  }

  DateTime expirationTime(DateTime date) {
    return DateTime(date.year, date.month, date.day + 1, 8);
  }

  DateTime? pickupTime(String? value, {int? minutes}) {
    if (value == null || value.trim().isEmpty) {
      return null;
    }

    final date = DateTime.tryParse(value);

    if (date == null) return null;

    final time = minutes ?? 480;

    return DateTime(date.year, date.month, date.day, time ~/ 60, time % 60);
  }
}

class V370ReminderCandidate {
  const V370ReminderCandidate({
    required this.key,
    required this.orderCode,
    required this.type,
    required this.date,
    required this.title,
    required this.body,
  });

  final String key;
  final String orderCode;
  final V370ReminderType type;
  final DateTime date;
  final String title;
  final String body;
}

extension V370ReminderRules on V370ReminderCoordinator {
  List<V370ReminderCandidate> buildCandidates(
    Map<String, Object?> order,
    Map<String, dynamic> prefs, {
    required String normalizedStatus,
    bool english = false,
    DateTime? now,
  }) {
    final result = <V370ReminderCandidate>[];
    final current = now ?? DateTime.now();

    if (prefs['enabled'] != true) return result;

    final code = order['code'] as String?;
    if (code == null || code.isEmpty) return result;

    if (const ['Retirado', 'Cancelado'].contains(normalizedStatus)) {
      return result;
    }

    final customer = order['customer'] ?? '';
    final model = order['model'] ?? '';
    final description = '$code · $customer · $model';

    String tr(String es, String en) => english ? en : es;

    void add({
      required String key,
      required V370ReminderType type,
      required DateTime date,
      required String title,
      String? detail,
    }) {
      if (!date.isAfter(current)) return;

      result.add(
        V370ReminderCandidate(
          key: '$code:$key',
          orderCode: code,
          type: type,
          date: date,
          title: title,
          body: detail == null ? description : '$description\\n$detail',
        ),
      );
    }

    if (normalizedStatus == 'Entregar') {
      if (prefs['pickupEnabled'] == true) {
        final minutes = order['pickup_minutes'] as int?;

        final date = pickupTime(
          order['pickup_date'] as String?,
          minutes: minutes,
        );

        if (date != null) {
          final advance = prefs['pickupMinutes'] as int;

          final reminderDate = minutes == null
              ? date
              : date.subtract(Duration(minutes: advance));

          add(
            key: 'pickup',
            type: V370ReminderType.pickup,
            date: reminderDate,
            title: minutes == null
                ? tr('Retiro programado para hoy', 'Pickup scheduled for today')
                : tr('Próximo retiro pactado', 'Upcoming scheduled pickup'),
            detail: minutes == null
                ? null
                : tr(
                    'Retiro a las '
                        '${date.hour.toString().padLeft(2, '0')}:'
                        '${date.minute.toString().padLeft(2, '0')}',
                    'Pickup at '
                        '${date.hour.toString().padLeft(2, '0')}:'
                        '${date.minute.toString().padLeft(2, '0')}',
                  ),
          );
        }
      }

      return result;
    }

    if (!const [
      'Pendiente',
      'Diagnóstico',
      'Presupuestado',
      'Reparación',
    ].contains(normalizedStatus)) {
      return result;
    }

    if (normalizedStatus == 'Presupuestado' &&
        prefs['budgetEnabled'] == true &&
        order['has_budget'] == 1 &&
        order['agreed_cents'] == null) {
      final started = order['budget_followup_at'] as int?;

      if (started != null) {
        final hours = prefs['budgetHours'] as int;

        final date = DateTime.fromMillisecondsSinceEpoch(started)
            .add(Duration(hours: hours));

        add(
          key: 'budget:followup',
          type: V370ReminderType.budget,
          date: date,
          title: tr(
            'Presupuesto pendiente de respuesta',
            'Budget awaiting response',
          ),
          detail: tr(
            'Pendiente de aceptacion del cliente.',
            'Awaiting customer approval.',
          ),
        );
      }
    }

    final planning = readPlanning(order);

    if (prefs['repairEnabled'] == true && planning.forecast != null) {
      final expiration = expirationTime(planning.forecast!);
      final hours = prefs['repairHours'] as int;

      add(
        key: 'repair:before',
        type: V370ReminderType.repair,
        date: expiration.subtract(Duration(hours: hours)),
        title: tr('Reparación próxima a vencer', 'Repair deadline approaching'),
      );

      add(
        key: 'repair:expired',
        type: V370ReminderType.repair,
        date: expiration,
        title: tr('Reparación vencida', 'Repair overdue'),
      );
    }

    if (prefs['impedimentEnabled'] == true) {
      final hours = prefs['impedimentHours'] as int;
      final occurrences = <String, int>{};

      for (final wait in planning.waits) {
        final expected = wait['expected'] as int?;

        if (expected == null) continue;

        final start = wait['start'];
        final reason = wait['reason'] as String? ?? '';

        final identity = start?.toString() ?? 'legacy:$reason';
        final occurrence = occurrences.update(
          identity,
          (value) => value + 1,
          ifAbsent: () => 0,
        );

        final key = 'wait:$identity:$occurrence';
        final expiration = expirationTime(fromMs(expected));

        add(
          key: '$key:before',
          type: V370ReminderType.impediment,
          date: expiration.subtract(Duration(hours: hours)),
          title: tr(
            'Impedimento próximo a vencer',
            'Blocker deadline approaching',
          ),
          detail: reason,
        );

        add(
          key: '$key:expired',
          type: V370ReminderType.impediment,
          date: expiration,
          title: tr('Impedimento vencido', 'Blocker overdue'),
          detail: reason,
        );
      }
    }

    return result;
  }
}

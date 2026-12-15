import 'package:sqflite/sqflite.dart';

import 'v370_public_tracking.dart';
import 'v370_public_tracking_outbox.dart';
import 'v370_tracking_profile_backup.dart';

/// Versioned extension to the existing workshop backup. All calls run inside
/// its transaction (including the rollback-only import preview).
class V370TrackingBackup {
  static const key = 'publicTrackingV1';
  static const _maxRevision = 9007199254740991;
  static const _states = {
    'Pendiente',
    'Diagnóstico',
    'Presupuestado',
    'Reparación',
    'Listo para retirar',
    'Entregado',
    'Cancelado',
  };

  static Never _invalid() => throw const FormatException(
    'La copia contiene identificadores o revisiones de seguimiento incompatibles.',
  );

  static Future<Map<String, Object?>> snapshot(DatabaseExecutor txn) async {
    await V370PublicTracking.migrate(txn);
    await V370TrackingOutbox.capture(txn);
    return {
      'identifiers': await txn.query(V370PublicTracking.table),
      'outbox': await txn.query(V370TrackingOutbox.table),
      'profiles': await V370ProfileBackup.snapshot(txn),
    };
  }

  static List<Map<String, Object?>> _rows(Object? value) {
    if (value is! List) _invalid();
    return value.map((row) {
      if (row is! Map || row.keys.any((k) => k is! String)) _invalid();
      return Map<String, Object?>.from(row);
    }).toList();
  }

  static bool _flag(Object? value) =>
      value is int && (value == 0 || value == 1);
  static bool _validCode(Object? code) =>
      code is String && V370PublicTracking.validCode(code);

  /// Validate the entire extension before mutating tracking data. A missing
  /// extension is accepted only as a legacy backup, not as an empty snapshot.
  static Future<void> restore(
    DatabaseExecutor txn,
    Object? raw,
    Map<int, int> mappedOrders,
  ) async {
    final identifiers = <Map<String, Object?>>[];
    final incomingOutbox = <String, Map<String, Object?>>{};
    Object? profileRows;
    if (raw != null) {
      if (raw is! Map ||
          (raw.length != 2 && raw.length != 3) ||
          (raw.length == 3 && raw['profiles'] is! List) ||
          !raw.containsKey('identifiers') ||
          !raw.containsKey('outbox')) {
        _invalid();
      }
      profileRows = raw['profiles'];
      identifiers.addAll(_rows(raw['identifiers']));
      final seenOrders = <int>{};
      final seenCodes = <String>{};
      for (final row in identifiers) {
        final id = row['order_id'];
        final code = row['public_code'];
        if (row.length != 2 ||
            id is! int ||
            !mappedOrders.containsKey(id) ||
            !_validCode(code) ||
            !seenOrders.add(id) ||
            !seenCodes.add(code as String)) {
          _invalid();
        }
      }
      if (seenOrders.length != mappedOrders.length) _invalid();
      for (final row in _rows(raw['outbox'])) {
        final code = row['public_code'];
        final state = row['estado'];
        final rev = row['revision'];
        final ack = row['ack_revision'];
        if (row.length != 6 ||
            !row.containsKey('estado') ||
            !_validCode(code) ||
            !_flag(row['revoked']) ||
            !_flag(row['conflict']) ||
            rev is! int ||
            rev < 1 ||
            rev > _maxRevision ||
            ack is! int ||
            ack < 0 ||
            ack > rev ||
            (state != null && !_states.contains(state)) ||
            (row['revoked'] == 1 && state != null)) {
          _invalid();
        }
        final key = code as String;
        if (incomingOutbox.containsKey(key) ||
            (!seenCodes.contains(key) && row['revoked'] != 1)) {
          _invalid();
        }
        incomingOutbox[key] = row;
      }
      if (!seenCodes.every(incomingOutbox.containsKey)) _invalid();
    }

    final existingCodes = <String, int>{
      for (final row in await txn.query(V370PublicTracking.table))
        row['public_code'] as String: row['order_id'] as int,
    };
    final localOutbox = <String, Map<String, Object?>>{
      for (final row in await txn.query(V370TrackingOutbox.table))
        row['public_code'] as String: row,
    };
    final affected = <String>{};
    for (final row in identifiers) {
      final id = mappedOrders[row['order_id'] as int]!;
      final code = row['public_code'] as String;
      final local = await txn.query(
        V370PublicTracking.table,
        where: 'order_id = ?',
        whereArgs: [id],
      );
      if ((local.isNotEmpty && local.single['public_code'] != code) ||
          (existingCodes.containsKey(code) && existingCodes[code] != id) ||
          (localOutbox[code]?['revoked'] == 1 &&
              incomingOutbox[code]?['revoked'] != 1)) {
        _invalid();
      }
      if (local.isEmpty) {
        await txn.insert(V370PublicTracking.table, {
          'order_id': id,
          'public_code': code,
        });
      }
      affected.add(code);
    }

    for (final entry in incomingOutbox.entries) {
      final code = entry.key;
      final incoming = entry.value;
      final local = localOutbox[code];
      // An incoming detached tombstone may not silently revoke a local order.
      if (incoming['revoked'] == 1 &&
          existingCodes.containsKey(code) &&
          !affected.contains(code)) {
        _invalid();
      }
      Map<String, Object?> winner = incoming;
      if (local != null) {
        final lr = local['revision'] as int;
        final ir = incoming['revision'] as int;
        if (lr == ir &&
            (local['estado'] != incoming['estado'] ||
                local['revoked'] != incoming['revoked'])) {
          _invalid();
        }
        // Revocation is terminal. Reject inconsistent snapshots instead of
        // fabricating a revision or allowing a previously revoked code to live.
        if ((local['revoked'] == 1 && incoming['revoked'] == 0 && ir >= lr) ||
            (incoming['revoked'] == 1 && local['revoked'] == 0 && lr >= ir)) {
          _invalid();
        }
        if (lr >= ir) winner = local;
      }
      final localAck = (local?['ack_revision'] as int?) ?? 0;
      final remoteAck = incoming['ack_revision'] as int;
      final row = <String, Object?>{
        ...winner,
        'ack_revision': localAck > remoteAck ? localAck : remoteAck,
        // Never resume publication blindly from a restored snapshot.
        'conflict': 1,
      };
      if (local == null) {
        await txn.insert(V370TrackingOutbox.table, row);
      } else {
        await txn.update(
          V370TrackingOutbox.table,
          row,
          where: 'public_code = ?',
          whereArgs: [code],
        );
      }
      affected.add(code);
    }
    // Legacy copies have no codes. Existing codes stay intact; only newly
    // restored orders get a new local code. They cannot recover a lost code.
    for (final id in mappedOrders.values) {
      affected.add(await V370PublicTracking.ensureForOrder(txn, id));
    }
    // Reconcile the projection against the restored order state without
    // sending anything. Capture retains tombstones and conflict flags.
    await V370TrackingOutbox.capture(txn);
    for (final code in affected) {
      await txn.update(
        V370TrackingOutbox.table,
        {'conflict': 1},
        where: 'public_code = ?',
        whereArgs: [code],
      );
    }
    await V370ProfileBackup.restore(txn, profileRows, incomingOutbox);
  }
}

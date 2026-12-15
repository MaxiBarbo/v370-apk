import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import 'v370_public_tracking.dart';
import 'v370_tracking_profile.dart';

/// Preserve independent profile revisions in the existing tracking extension.
/// Imported rows are never eligible for automatic publication until reconciled.
class V370ProfileBackup {
  static Never _invalid() => throw const FormatException(
    'La copia contiene fichas de seguimiento incompatibles.',
  );

  static Future<List<Map<String, Object?>>> snapshot(
    DatabaseExecutor txn,
  ) async {
    await V370ProfileOutbox.capture(txn);
    return txn.query(V370ProfileOutbox.table);
  }

  static Future<void> restore(
    DatabaseExecutor txn,
    Object? raw,
    Map<String, Map<String, Object?>> incomingStates,
  ) async {
    // Old backups do not contain profile revisions. Preserve any local rows.
    if (raw != null) {
      if (raw is! List) {
        _invalid();
      }
      final seen = <String>{};
      for (final item in raw) {
        if (item is! Map ||
            item.length != 5 ||
            ![
              'public_code',
              'ficha_json',
              'revision',
              'ack_revision',
              'conflict',
            ].every(item.containsKey)) {
          _invalid();
        }
        final code = item['public_code'];
        final rev = item['revision'];
        final ack = item['ack_revision'];
        final conflict = item['conflict'];
        final serialized = item['ficha_json'];
        if (code is! String ||
            !V370PublicTracking.validCode(code) ||
            !seen.add(code) ||
            incomingStates[code]?['revoked'] != 0 ||
            rev is! int ||
            rev < 1 ||
            rev > V370ProfileOutbox.maxRevision ||
            ack is! int ||
            ack < 0 ||
            ack > rev ||
            conflict is! int ||
            (conflict != 0 && conflict != 1)) {
          _invalid();
        }
        if (serialized != null) {
          if (serialized is! String || serialized.length > 1024) {
            _invalid();
          }
          final decoded = jsonDecode(serialized);
          if (decoded is! Map || decoded.length != 4) {
            _invalid();
          }
          final projected = V370TrackingProfile.project({
            'customer_name': decoded['nombre'],
            'order_code': decoded['orden'],
            'brand': decoded['marca'],
            'model': decoded['modelo'],
          });
          if (projected == null || jsonEncode(projected) != serialized) {
            _invalid();
          }
        }
        final states = await txn.query(
          'order_public_outbox',
          where: 'public_code=?',
          whereArgs: [code],
        );
        if (states.length != 1 || states.single['revoked'] != 0) {
          _invalid();
        }
        final local = await txn.query(
          V370ProfileOutbox.table,
          where: 'public_code=?',
          whereArgs: [code],
        );
        final incoming = <String, Object?>{
          'public_code': code,
          'ficha_json': serialized,
          'revision': rev,
          'ack_revision': ack,
          'conflict': 1,
        };
        if (local.isEmpty) {
          await txn.insert(V370ProfileOutbox.table, incoming);
        } else {
          final old = local.single;
          final oldRev = old['revision'] as int;
          final oldAck = old['ack_revision'] as int;
          if (oldRev == rev && old['ficha_json'] != serialized) {
            _invalid();
          }
          final winner = oldRev >= rev ? old : incoming;
          await txn.update(
            V370ProfileOutbox.table,
            {
              ...winner,
              'ack_revision': oldAck > ack ? oldAck : ack,
              'conflict': 1,
            },
            where: 'public_code=?',
            whereArgs: [code],
          );
        }
      }
    }
    // Revocation remains terminal. Do not keep local copies of revoked profiles.
    await txn.rawDelete(
      '''DELETE FROM ${V370ProfileOutbox.table} WHERE public_code IN (
      SELECT public_code FROM order_public_outbox WHERE revoked=1)''',
    );
  }
}

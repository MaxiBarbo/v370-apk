import 'package:sqflite/sqflite.dart';

import 'v370_public_tracking.dart';

/// A durable projection of the latest local state, independent of order IDs.
/// Deleting an order retains its code as a revocation until acknowledged.
class V370TrackingOutbox {
  V370TrackingOutbox(this.db);
  final Database db;
  static const table = 'order_public_outbox';

  static Future<void> migrate(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS order_public_outbox (
        public_code TEXT PRIMARY KEY NOT NULL,
        estado TEXT,
        revoked INTEGER NOT NULL DEFAULT 0 CHECK (revoked IN (0,1)),
        revision INTEGER NOT NULL CHECK (revision BETWEEN 1 AND 9007199254740991),
        ack_revision INTEGER NOT NULL DEFAULT 0 CHECK (ack_revision >= 0 AND ack_revision <= revision),
        conflict INTEGER NOT NULL DEFAULT 0 CHECK (conflict IN (0,1)),
        CHECK (revoked = 0 OR estado IS NULL)
      )
    ''');
    await capture(db);
  }

  /// Must run in a transaction, including the migration transaction.
  /// Only the latest status is needed; there is no public event history.
  static Future<void> capture(DatabaseExecutor txn) async {
    final current = await txn.rawQuery('''
      SELECT t.public_code, o.status FROM order_public_tracking t
      JOIN work_orders o ON o.id = t.order_id
    ''');
    final prior = <String, Map<String, Object?>>{
      for (final row in await txn.query(table))
        row['public_code'] as String: row,
    };
    for (final row in current) {
      final code = row['public_code'] as String;
      final old = prior.remove(code);
      if (!V370PublicTracking.validCode(code)) {
        continue;
      }
      final state = V370PublicTracking.publicStatus(row['status'] as String);
      if (old == null) {
        await txn.insert(table, {
          'public_code': code,
          'estado': state,
          'revision': 1,
        });
      } else if (old['revoked'] == 0 && old['estado'] != state) {
        await txn.rawUpdate(
          'UPDATE $table SET estado = ?, revision = revision + 1 WHERE public_code = ?',
          [state, code],
        );
      }
      // A revoked code must never be reactivated, including after a restore.
    }
    for (final old in prior.values) {
      if (old['revoked'] == 0) {
        await txn.rawUpdate(
          'UPDATE $table SET estado = NULL, revoked = 1, revision = revision + 1 WHERE public_code = ?',
          [old['public_code']],
        );
      }
    }
  }

  Future<void> captureLatest() => db.transaction((txn) => capture(txn));

  /// Unknown internal states are never sent as revocations or invented labels.
  Future<List<TrackingPublication>> pending({int limit = 20}) async {
    final rows = await db.query(
      table,
      where: 'ack_revision < revision AND conflict = 0 AND (estado IS NOT NULL OR revoked = 1)',
      orderBy: 'revoked DESC, public_code',
      limit: limit,
    );
    return rows
        .map(
          (r) => TrackingPublication(
            code: r['public_code'] as String,
            state: r['estado'] as String?,
            revision: r['revision'] as int,
          ),
        )
        .toList();
  }

  /// Acknowledging an older in-flight revision cannot acknowledge a newer one.
  Future<void> acknowledge(TrackingPublication item) async {
    await db.rawUpdate(
      'UPDATE $table SET ack_revision = ? WHERE public_code = ? AND revision >= ? AND ack_revision < ? AND conflict = 0',
      [item.revision, item.code, item.revision, item.revision],
    );
  }

  /// A server conflict requires explicit reconciliation, never revision guessing.
  Future<void> blockConflict(TrackingPublication item) async {
    await db.update(
      table,
      {'conflict': 1},
      where: 'public_code = ?',
      whereArgs: [item.code],
    );
  }
}

class TrackingPublication {
  const TrackingPublication({
    required this.code,
    required this.state,
    required this.revision,
  });
  final String code;
  final String? state;
  final int revision;
  Map<String, Object?> toJson() => {
    'codigo': code,
    'estado': state,
    'revision': revision,
  };
}

import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import 'v370_public_tracking.dart';
import 'v370_public_tracking_outbox.dart';

/// Minimal projection. Never serialize the customer, device or order record.
class V370TrackingProfile {
  static final _name = RegExp(
    r"^[A-Za-zÀ-ÖØ-öø-ÿĀ-ſ][A-Za-zÀ-ÖØ-öø-ÿĀ-ſ'’\-]*$",
  );
  static final _device = RegExp(r'^[A-Za-zÀ-ÖØ-öø-ÿĀ-ſ0-9 .()+_\-]+$');
  static final _order = RegExp(r'^[A-Z]+-[0-9]{3,12}$');

  static Map<String, String>? project(Map<String, Object?> row) {
    final full = row['customer_name'];
    final order = row['order_code'];
    final brand = row['brand'];
    final model = row['model'];
    if (full is! String ||
        order is! String ||
        brand is! String ||
        model is! String) {
      return null;
    }
    final name = full.trim().split(RegExp(r'\s+')).first;
    final marca = brand.trim();
    final modelo = model.trim();
    bool validDevice(String value, int max) =>
        value.isNotEmpty &&
        value.length <= max &&
        _device.hasMatch(value) &&
        RegExp(r'[A-Za-zÀ-ÖØ-öø-ÿĀ-ſ]').hasMatch(value) &&
        !RegExp(r'\d{10,}').hasMatch(value);
    // A short numeric model (e.g. Apple 18) is not an IMEI.
    if (name.length > 60 ||
        !_name.hasMatch(name) ||
        order.length > 40 ||
        !_order.hasMatch(order) ||
        !validDevice(marca, 40) ||
        (!validDevice(modelo, 80) &&
            !RegExp(r'^[0-9]{1,6}\+?$').hasMatch(modelo))) {
      return null;
    }
    return {'nombre': name, 'orden': order, 'marca': marca, 'modelo': modelo};
  }
}

class V370ProfilePublication {
  const V370ProfilePublication(this.code, this.revision, this.profile);
  final String code;
  final int revision;
  final Map<String, String>? profile;
  Map<String, Object?> toJson() => {
    'codigo': code,
    'revision': revision,
    'ficha': profile,
  };
}

/// Independent durable revision. Must only be wired to the production database
/// together with the schema/backup integration. No application startup hook yet.
class V370ProfileOutbox {
  V370ProfileOutbox(this.db);
  final Database db;
  static const table = 'order_public_profile_outbox';
  static const maxRevision = 9007199254740991;

  static Future<void> migrate(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS order_public_profile_outbox (
        public_code TEXT PRIMARY KEY NOT NULL REFERENCES order_public_outbox(public_code),
        ficha_json TEXT,
        revision INTEGER NOT NULL CHECK(revision BETWEEN 1 AND 9007199254740991),
        ack_revision INTEGER NOT NULL DEFAULT 0 CHECK(ack_revision BETWEEN 0 AND revision),
        conflict INTEGER NOT NULL DEFAULT 0 CHECK(conflict IN (0,1))
      )
    ''');
  }

  static Future<void> capture(DatabaseExecutor txn) async {
    // A revoked status deletes the remote profile. Do not keep local personal
    // copies or try to reactivate it. Status tombstones remain in their own table.
    await txn.rawDelete('''DELETE FROM $table WHERE public_code IN (
      SELECT public_code FROM order_public_outbox WHERE revoked=1)''');
    final rows = await txn.rawQuery('''
      SELECT t.public_code, o.code AS order_code, c.name AS customer_name,
             d.brand, d.model
      FROM order_public_tracking t
      JOIN work_orders o ON o.id=t.order_id
      JOIN devices d ON d.id=o.device_id
      JOIN customers c ON c.id=d.customer_id
      JOIN order_public_outbox s ON s.public_code=t.public_code
      WHERE s.revoked=0 AND s.conflict=0 AND s.estado IS NOT NULL
    ''');
    for (final row in rows) {
      final code = row['public_code'] as String;
      if (!V370PublicTracking.validCode(code)) {
        continue;
      }
      final profile = V370TrackingProfile.project(row);
      final serialized = profile == null ? null : jsonEncode(profile);
      final previous = await txn.query(
        table,
        where: 'public_code=?',
        whereArgs: [code],
      );
      if (previous.isEmpty) {
        if (serialized != null) {
          await txn.insert(table, {
            'public_code': code,
            'ficha_json': serialized,
            'revision': 1,
          });
        }
      } else if (previous.single['ficha_json'] != serialized) {
        await txn.rawUpdate(
          'UPDATE $table SET ficha_json=?, revision=revision+1 WHERE public_code=?',
          [serialized, code],
        );
      }
    }
  }

  Future<void> captureLatest() => db.transaction(capture);

  /// Counts only, no personal values or tracking codes in diagnostic output.
  Future<({int missing, int pending, int confirmed, int blocked})>
  summary() async {
    final rows = await db.rawQuery('''
      SELECT
        COALESCE(SUM(CASE WHEN s.conflict=1 OR p.conflict=1 THEN 1 ELSE 0 END),0) AS blocked,
        COALESCE(SUM(CASE WHEN s.conflict=0 AND COALESCE(p.conflict,0)=0 AND p.ficha_json IS NULL THEN 1 ELSE 0 END),0) AS missing,
        COALESCE(SUM(CASE WHEN s.conflict=0 AND p.conflict=0 AND p.ficha_json IS NOT NULL AND (s.ack_revision<s.revision OR p.ack_revision<p.revision) THEN 1 ELSE 0 END),0) AS pending,
        COALESCE(SUM(CASE WHEN s.conflict=0 AND p.conflict=0 AND p.ficha_json IS NOT NULL AND s.ack_revision=s.revision AND p.ack_revision=p.revision THEN 1 ELSE 0 END),0) AS confirmed
      FROM order_public_outbox s LEFT JOIN $table p ON p.public_code=s.public_code
      WHERE s.revoked=0 AND s.estado IS NOT NULL
    ''');
    final row = rows.single;
    return (
      missing: row['missing'] as int,
      pending: row['pending'] as int,
      confirmed: row['confirmed'] as int,
      blocked: row['blocked'] as int,
    );
  }

  Future<List<V370ProfilePublication>> pending({
    int limit = 20,
    String? onlyCode,
  }) async {
    if (onlyCode != null && !V370PublicTracking.validCode(onlyCode)) {
      return [];
    }
    final rows = await db.rawQuery(
      '''SELECT p.* FROM $table p
      JOIN order_public_outbox s ON s.public_code=p.public_code
      WHERE p.ack_revision < p.revision AND p.conflict=0 AND s.conflict=0
        AND s.revoked=0 AND s.estado IS NOT NULL AND s.ack_revision=s.revision
      AND (? IS NULL OR p.public_code=?)
      ORDER BY p.public_code LIMIT ?''',
      [onlyCode, onlyCode, limit],
    );
    return rows.map((r) {
      final raw = r['ficha_json'] as String?;
      return V370ProfilePublication(
        r['public_code'] as String,
        r['revision'] as int,
        raw == null ? null : Map<String, String>.from(jsonDecode(raw) as Map),
      );
    }).toList();
  }

  Future<void> acknowledge(V370ProfilePublication item) async {
    await db.rawUpdate(
      'UPDATE $table SET ack_revision=? WHERE public_code=? AND revision>=? AND ack_revision<? AND conflict=0',
      [item.revision, item.code, item.revision, item.revision],
    );
  }

  Future<void> blockConflict(V370ProfilePublication item) async {
    await db.update(
      table,
      {'conflict': 1},
      where: 'public_code=?',
      whereArgs: [item.code],
    );
  }
}

enum ProfileSyncResult {
  disabled,
  paused,
  notConfigured,
  idle,
  ready,
  unauthorized,
  unavailable,
  conflict,
}

typedef ProfileTransport = Future<({int status, String body})> Function(
  String token,
  V370ProfilePublication item,
);

/// Separate gate and injectable transport. The status publisher remains unchanged.
class V370ProfilePublisher {
  V370ProfilePublisher({
    required this.outbox,
    required this.readToken,
    required this.enabled,
    required this.transport,
    this.onlyCode,
  });
  final V370ProfileOutbox outbox;
  final Future<String?> Function() readToken;
  final bool Function() enabled;
  final ProfileTransport transport;
  final String? onlyCode;
  bool _busy = false;

  Future<ProfileSyncResult> run({required bool Function() active}) async {
    if (_busy || !active()) {
      return ProfileSyncResult.paused;
    }
    if (!enabled()) {
      return ProfileSyncResult.disabled;
    }
    _busy = true;
    try {
      final token = await readToken();
      if (token == null || !RegExp(r'^[0-9a-f]{64}$').hasMatch(token)) {
        return ProfileSyncResult.notConfigured;
      }
      await V370TrackingOutbox(outbox.db).captureLatest();
      await outbox.captureLatest();
      final items = await outbox.pending(onlyCode: onlyCode);
      var conflict = false;
      for (final item in items) {
        if (!active() ||
            !enabled() ||
            await readToken() != token ||
            !active() ||
            !enabled()) {
          return ProfileSyncResult.paused;
        }
        // Recheck eligibility immediately before dispatch, including restore or revocation.
        final current = await outbox.pending(limit: 20, onlyCode: onlyCode);
        if (!current.any(
          (x) => x.code == item.code && x.revision == item.revision,
        )) {
          continue;
        }
        if (!active() || !enabled()) {
          return ProfileSyncResult.paused;
        }
        final response = await transport(token, item);
        if (response.status == 401) {
          return ProfileSyncResult.unauthorized;
        }
        if (response.status == 409) {
          await outbox.blockConflict(item);
          conflict = true;
          continue;
        }
        if (response.status != 200) {
          return ProfileSyncResult.unavailable;
        }
        final decoded = jsonDecode(response.body);
        if (decoded is! Map ||
            decoded['ok'] != true ||
            decoded['revision'] is! int ||
            decoded['revision'] != item.revision) {
          return ProfileSyncResult.unavailable;
        }
        await outbox.acknowledge(item);
      }
      return conflict
          ? ProfileSyncResult.conflict
          : items.isEmpty
          ? ProfileSyncResult.idle
          : ProfileSyncResult.ready;
    } catch (_) {
      return ProfileSyncResult.unavailable;
    } finally {
      _busy = false;
    }
  }
}

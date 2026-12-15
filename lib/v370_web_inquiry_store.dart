import 'dart:convert';

import 'package:sqflite/sqflite.dart';

/// Local cache of the public web inbox, independent of customers and orders.
class WebInquiryStore {
  WebInquiryStore(this.db);

  final Database db;
  static const table = 'web_inquiries';

  static Future<void> create(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS web_inquiries (
        server_id INTEGER PRIMARY KEY CHECK (server_id > 0),
        referencia TEXT NOT NULL UNIQUE,
        marca TEXT NOT NULL,
        modelo TEXT,
        modelo_desconocido INTEGER NOT NULL CHECK (modelo_desconocido IN (0, 1)),
        sintomas TEXT NOT NULL,
        descripcion TEXT,
        nombre TEXT NOT NULL,
        telefono TEXT NOT NULL,
        correo TEXT,
        origen TEXT NOT NULL CHECK (origen = 'web'),
        fecha_recepcion TEXT NOT NULL,
        leida_en TEXT
      )
    ''');
    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_web_inquiries_unread
      ON web_inquiries(leida_en, server_id)
    ''');
    await migrateLocalActions(db);
  }

  // Local overrides and deletion markers survive remote retries. The original
  // record stays intact, and its ID remains part of the synchronization cursor.
  static Future<void> migrateLocalActions(DatabaseExecutor db) async {
    await db.execute("""
      CREATE TABLE IF NOT EXISTS web_inquiry_local (
        server_id INTEGER PRIMARY KEY REFERENCES web_inquiries(server_id) ON DELETE CASCADE,
        deleted INTEGER NOT NULL DEFAULT 0 CHECK (deleted IN (0, 1)),
        contact_json TEXT
      )
    """);
  }

  Future<void> deleteLocal(int id) async {
    await db.transaction((txn) async {
      await txn.insert('web_inquiry_local', {
        'server_id': id,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
      await txn.update(
        'web_inquiry_local',
        {'deleted': 1, 'contact_json': null},
        where: 'server_id = ?',
        whereArgs: [id],
      );
    });
  }

  Future<void> editContact(
    int id,
    String name,
    String phone,
    String? email,
  ) async {
    if (name.trim().isEmpty || phone.trim().isEmpty) {
      throw ArgumentError('Missing contact');
    }
    await db.transaction((txn) async {
      await txn.insert('web_inquiry_local', {
        'server_id': id,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
      final count = await txn.update(
        'web_inquiry_local',
        {
          'contact_json': jsonEncode({
            'nombre': name.trim(),
            'telefono': phone.trim(),
            'correo': email == null || email.trim().isEmpty
                ? null
                : email.trim(),
          }),
        },
        where: 'server_id = ? AND deleted = 0',
        whereArgs: [id],
      );
      if (count != 1) throw StateError('Inquiry unavailable');
    });
  }

  Future<int> cursor() async {
    final rows = await db.rawQuery(
      'SELECT COALESCE(MAX(server_id), 0) AS cursor FROM web_inquiries',
    );
    return rows.single['cursor'] as int;
  }

  Future<int> unreadCount() async {
    final rows = await db.rawQuery(
      'SELECT COUNT(*) AS total FROM web_inquiries WHERE leida_en IS NULL AND NOT EXISTS (SELECT 1 FROM web_inquiry_local l WHERE l.server_id = web_inquiries.server_id AND l.deleted = 1)',
    );
    return rows.single['total'] as int;
  }

  Future<List<Map<String, Object?>>> list() async {
    final rows = await db.rawQuery(
      'SELECT w.*, l.contact_json AS local_contact FROM web_inquiries w LEFT JOIN web_inquiry_local l ON l.server_id = w.server_id WHERE COALESCE(l.deleted, 0) = 0 ORDER BY w.server_id DESC',
    );
    return rows
        .map(
          (row) => <String, Object?>{
            ...(Map<String, Object?>.from(row)..remove('local_contact')),
            if (row['local_contact'] != null)
              ...Map<String, Object?>.from(
                jsonDecode(row['local_contact'] as String) as Map,
              ),
            'sintomas': List<String>.from(
              jsonDecode(row['sintomas'] as String) as List,
            ),
            'modelo_desconocido': row['modelo_desconocido'] == 1,
          },
        )
        .toList();
  }

  Future<void> markRead(int id) async {
    await db.update(
      table,
      {'leida_en': DateTime.now().toUtc().toIso8601String()},
      where: 'server_id = ? AND leida_en IS NULL',
      whereArgs: [id],
    );
  }

  Future<void> markUnread(int id) async {
    await db.update(
      table,
      {'leida_en': null},
      where: 'server_id = ?',
      whereArgs: [id],
    );
  }

  /// Full inbox snapshot; exported in the same transaction as workshop data.
  static Future<Map<String, Object?>> backupSnapshot(
    DatabaseExecutor txn,
  ) async => {
    'version': 1,
    'inquiries': await txn.query(table, orderBy: 'server_id'),
    'local': await txn.query('web_inquiry_local', orderBy: 'server_id'),
  };

  /// Merge a complete inbox snapshot. Original server IDs never get remapped;
  /// customer IDs do. Existing local read/contact state wins, except deletion
  /// markers are monotonic. Any conflict rolls back the entire workshop import.
  static Future<({int added, int updated, int kept})> restoreBackup(
    DatabaseExecutor txn,
    Object? payload,
    Map<int, int> customers,
  ) async {
    const invalid = FormatException(
      'Copia de consultas web inválida o incompatible.',
    );
    if (payload is! Map ||
        payload.length != 3 ||
        payload['version'] != 1 ||
        payload['inquiries'] is! List ||
        payload['local'] is! List) {
      throw invalid;
    }
    final inquiries = payload['inquiries'] as List;
    final local = payload['local'] as List;
    final rows = <int, Map<String, Object?>>{};
    final refs = <String>{};
    bool validDate(Object? value) =>
        value is String && (DateTime.tryParse(value)?.isUtc ?? false);
    for (final raw in inquiries) {
      if (raw is! Map) {
        throw invalid;
      }
      final row = Map<String, Object?>.from(raw);
      final unknown = row['modelo_desconocido'];
      final symptoms = row['sintomas'];
      if ((unknown != 0 && unknown != 1) || symptoms is! String) {
        throw invalid;
      }
      final original = _encode({
        ...row,
        'id': row['server_id'],
        'modelo_desconocido': unknown == 1,
        'sintomas': jsonDecode(symptoms),
      });
      if (row.length != original.length + 2 ||
          !row.keys.every(
            (key) =>
                original.containsKey(key) ||
                key == 'leida_en' ||
                key == 'cliente_id',
          ) ||
          !row.containsKey('leida_en') ||
          !row.containsKey('cliente_id') ||
          (row['leida_en'] != null && !validDate(row['leida_en']))) {
        throw invalid;
      }
      final id = original['server_id'] as int;
      final ref = original['referencia'] as String;
      final sourceCustomer = row['cliente_id'];
      if (sourceCustomer != null &&
          (sourceCustomer is! int || !customers.containsKey(sourceCustomer))) {
        throw invalid;
      }
      if (rows.containsKey(id) || !refs.add(ref)) {
        throw invalid;
      }
      rows[id] = {
        ...original,
        'leida_en': row['leida_en'],
        'cliente_id': sourceCustomer == null ? null : customers[sourceCustomer],
      };
    }
    final actions = <int, Map<String, Object?>>{};
    for (final raw in local) {
      if (raw is! Map || raw.length != 3 || !raw.containsKey('contact_json')) {
        throw invalid;
      }
      final id = raw['server_id'];
      final deleted = raw['deleted'];
      final contact = raw['contact_json'];
      if (id is! int ||
          !rows.containsKey(id) ||
          actions.containsKey(id) ||
          (deleted != 0 && deleted != 1)) {
        throw invalid;
      }
      if (contact != null) {
        if (deleted == 1 || contact is! String) {
          throw invalid;
        }
        final data = jsonDecode(contact);
        if (data is! Map ||
            data.length != 3 ||
            !data.containsKey('correo') ||
            data['nombre'] is! String ||
            (data['nombre'] as String).trim().isEmpty ||
            data['telefono'] is! String ||
            (data['telefono'] as String).trim().isEmpty ||
            (data['correo'] != null && data['correo'] is! String)) {
          throw invalid;
        }
      }
      actions[id] = {
        'server_id': id,
        'deleted': deleted,
        'contact_json': contact,
      };
    }
    var added = 0;
    var updated = 0;
    var kept = 0;
    for (final entry in rows.entries) {
      final id = entry.key;
      final row = entry.value;
      final existing = await txn.query(
        table,
        where: 'server_id = ? OR referencia = ?',
        whereArgs: [id, row['referencia']],
      );
      var changed = false;
      if (existing.isEmpty) {
        await txn.insert(table, row);
      } else {
        if (existing.length != 1) {
          throw invalid;
        }
        final current = existing.single;
        for (final key in row.keys) {
          if (key == 'leida_en' || key == 'cliente_id') continue;
          if (current[key] != row[key]) {
            throw invalid;
          }
        }
        final oldCustomer = current['cliente_id'];
        final newCustomer = row['cliente_id'];
        if (oldCustomer != null &&
            newCustomer != null &&
            oldCustomer != newCustomer) {
          throw invalid;
        }
        if (oldCustomer == null && newCustomer != null) {
          await txn.update(
            table,
            {'cliente_id': newCustomer},
            where: 'server_id = ?',
            whereArgs: [id],
          );
          changed = true;
        }
      }
      final incoming = actions[id];
      if (incoming != null) {
        final prior = await txn.query(
          'web_inquiry_local',
          where: 'server_id = ?',
          whereArgs: [id],
        );
        if (prior.isEmpty) {
          await txn.insert('web_inquiry_local', incoming);
          changed = true;
        } else {
          final old = prior.single;
          final deleted = old['deleted'] == 1 || incoming['deleted'] == 1
              ? 1
              : 0;
          final contact = deleted == 1
              ? null
              : old['contact_json'] ?? incoming['contact_json'];
          if (deleted != old['deleted'] || contact != old['contact_json']) {
            await txn.update(
              'web_inquiry_local',
              {'deleted': deleted, 'contact_json': contact},
              where: 'server_id = ?',
              whereArgs: [id],
            );
            changed = true;
          }
        }
      }
      if (existing.isEmpty) {
        added++;
      } else if (changed) {
        updated++;
      } else {
        kept++;
      }
    }
    return (added: added, updated: updated, kept: kept);
  }

  /// Accepts a complete page in ascending server ID order. Invalid pages roll
  /// back in full. A retry cannot duplicate a record or reset its read state.
  Future<int> cachePage(List<Map<String, Object?>> items) async {
    final rows = items.map(_encode).toList();
    for (var i = 1; i < rows.length; i++) {
      if ((rows[i]['server_id'] as int) <= (rows[i - 1]['server_id'] as int)) {
        throw const FormatException('Invalid web inquiry page order');
      }
    }
    return db.transaction((txn) async {
      var inserted = 0;
      for (final row in rows) {
        final existing = await txn.query(
          table,
          columns: ['server_id', 'referencia'],
          where: 'server_id = ? OR referencia = ?',
          whereArgs: [row['server_id'], row['referencia']],
        );
        if (existing.isNotEmpty) {
          if (existing.length != 1 ||
              existing.single['server_id'] != row['server_id'] ||
              existing.single['referencia'] != row['referencia']) {
            throw const FormatException('Conflicting web inquiry identity');
          }
          continue;
        }
        await txn.insert(table, row);
        inserted++;
      }
      return inserted;
    });
  }

  static Map<String, Object?> _encode(Map<String, Object?> item) {
    String requiredText(String key) {
      final value = item[key];
      if (value is! String || value.trim().isEmpty) {
        throw const FormatException('Invalid web inquiry text');
      }
      return value;
    }

    String? optionalText(String key) {
      final value = item[key];
      if (value != null && value is! String) {
        throw const FormatException('Invalid optional web inquiry text');
      }
      return value as String?;
    }

    final id = item['id'];
    final unknown = item['modelo_desconocido'];
    final symptoms = item['sintomas'];
    final date = requiredText('fecha_recepcion');
    final parsedDate = DateTime.tryParse(date);
    if (id is! int ||
        id <= 0 ||
        unknown is! bool ||
        symptoms is! List ||
        symptoms.any((value) => value is! String) ||
        item['origen'] != 'web' ||
        parsedDate == null ||
        !parsedDate.isUtc) {
      throw const FormatException('Invalid web inquiry record');
    }
    final model = optionalText('modelo');
    if (unknown && model != null) {
      throw const FormatException('Conflicting web inquiry model');
    }
    final description = optionalText('descripcion');
    if (symptoms.isEmpty &&
        (description == null || description.trim().isEmpty)) {
      throw const FormatException('Missing web inquiry problem');
    }
    return {
      'server_id': id,
      'referencia': requiredText('referencia'),
      'marca': requiredText('marca'),
      'modelo': model,
      'modelo_desconocido': unknown ? 1 : 0,
      'sintomas': jsonEncode(symptoms),
      'descripcion': description,
      'nombre': requiredText('nombre'),
      'telefono': requiredText('telefono'),
      'correo': optionalText('correo'),
      'origen': 'web',
      'fecha_recepcion': date,
    };
  }
}

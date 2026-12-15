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

import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import 'v370_customer_uid.dart';

/// Source snapshots live on the equipment so that workshop backups retain them.
class WebIntake {
  const WebIntake(this.db);
  final Database db;

  static Future<void> migrate(DatabaseExecutor db) async {
    for (final entry in {
      'devices': 'web_intake_json',
      'work_orders': 'web_inquiry_ref',
    }.entries) {
      final cols = await db.rawQuery('PRAGMA table_info(${entry.key})');
      if (!cols.any((c) => c['name'] == entry.value)) {
        await db.execute(
          'ALTER TABLE ${entry.key} ADD COLUMN ${entry.value} TEXT',
        );
      }
    }
    await db.execute(
      'CREATE UNIQUE INDEX IF NOT EXISTS idx_order_web_ref ON work_orders(web_inquiry_ref)',
    );
  }

  static List<Map<String, Object?>> snapshots(Object? raw) {
    if (raw == null) return [];
    final decoded = jsonDecode(raw as String);
    if (decoded is! List) throw const FormatException('Invalid web source');
    final result = <Map<String, Object?>>[];
    final refs = <String>{};
    for (final value in decoded) {
      if (value is! Map) throw const FormatException('Invalid web source');
      final row = Map<String, Object?>.from(value);
      final ref = row['referencia'];
      if (ref is! String ||
          ref.trim().isEmpty ||
          !refs.add(ref) ||
          row['origen'] != 'web' ||
          row['falla'] is! String ||
          text(row['falla']).isEmpty) {
        throw const FormatException('Invalid web source');
      }
      result.add(row);
    }
    return result;
  }

  /// Called during backup import inside the existing transaction. Source
  /// references are stable across remapped device/customer/order IDs.
  static Future<void> validateReferences(DatabaseExecutor txn) async {
    final owners = <String, Map<String, Object?>>{};
    for (final device in await txn.query('devices')) {
      for (final source in snapshots(device['web_intake_json'])) {
        final ref = source['referencia'] as String;
        if (owners.containsKey(ref)) {
          throw const FormatException('Duplicate web source');
        }
        owners[ref] = device;
      }
    }
    for (final order in await txn.query(
      'work_orders',
      where: 'web_inquiry_ref IS NOT NULL',
    )) {
      final device = owners[order['web_inquiry_ref']];
      if (device == null || device['id'] != order['device_id']) {
        throw const FormatException('Invalid web order link');
      }
    }
    for (final entry in owners.entries) {
      final cached = await txn.query(
        'web_inquiries',
        where: 'referencia=?',
        whereArgs: [entry.key],
      );
      if (cached.isEmpty) continue;
      final customerId = entry.value['customer_id'];
      if (cached.single['cliente_id'] != null &&
          cached.single['cliente_id'] != customerId) {
        throw const FormatException('Conflicting cached web customer');
      }
      await txn.update(
        'web_inquiries',
        {'cliente_id': customerId},
        where: 'referencia=?',
        whereArgs: [entry.key],
      );
    }
  }

  static String text(Object? value) => (value ?? '').toString().trim();
  static String phone(Object? value) =>
      text(value).replaceAll(RegExp(r'[^0-9]'), '');
  static String issue(Map<String, Object?> row) {
    final symptoms = row['sintomas'];
    final list = symptoms is String
        ? jsonDecode(symptoms) as List
        : symptoms as List;
    return [
      if (list.isNotEmpty) list.join(', '),
      if (text(row['descripcion']).isNotEmpty) text(row['descripcion']),
    ].join('\n');
  }

  static List<Map<String, Object?>> matching(
    List<Map<String, Object?>> rows,
    Map<String, Object?> source,
  ) => rows
      .where(
        (r) =>
            (phone(source['telefono']).isNotEmpty &&
                phone(r['phone']) == phone(source['telefono'])) ||
            (text(source['correo']).isNotEmpty &&
                text(r['email']).toLowerCase() ==
                    text(source['correo']).toLowerCase()),
      )
      .toList();

  Future<Map<String, Object?>> convert(
    int inquiryId, {
    int? customerId,
    int? deviceId,
    required String brand,
    required String model,
  }) async {
    if (brand.trim().isEmpty || model.trim().isEmpty) {
      throw StateError('Missing equipment');
    }
    return db.transaction((txn) async {
      final rows = await txn.rawQuery(
        'SELECT w.*, l.contact_json, COALESCE(l.deleted,0) AS deleted FROM web_inquiries w LEFT JOIN web_inquiry_local l ON l.server_id=w.server_id WHERE w.server_id=?',
        [inquiryId],
      );
      if (rows.length != 1 || rows.single['deleted'] == 1) {
        throw StateError('Inquiry unavailable');
      }
      final original = Map<String, Object?>.of(rows.single)..remove('deleted');
      final local = original.remove('contact_json');
      final source = {
        ...original,
        if (local != null)
          ...Map<String, Object?>.from(jsonDecode(local as String) as Map),
      };
      final normalizedPhone = text(source['telefono'])
          .replaceAll(RegExp(r'[\s().-]'), '');
      final normalizedEmail = text(source['correo']).toLowerCase();
      if (!RegExp(r'^\+?[0-9]{6,15}$').hasMatch(normalizedPhone) ||
          (normalizedEmail.isNotEmpty &&
              !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                  .hasMatch(normalizedEmail))) {
        throw StateError('Invalid contact');
      }
      final ref = source['referencia'] as String;
      final allDevices = await txn.query('devices');
      final imported = allDevices
          .where(
            (d) =>
                snapshots(d['web_intake_json'])
                    .any((s) => s['referencia'] == ref),
          )
          .toList();
      if (imported.length > 1) throw StateError('Conflicting source reference');
      if (imported.isNotEmpty) {
        final d = imported.single;
        if (source['cliente_id'] != null &&
            source['cliente_id'] != d['customer_id']) {
          throw StateError('Conflicting customer');
        }
        await txn.update(
          'web_inquiries',
          {'cliente_id': d['customer_id']},
          where: 'server_id=?',
          whereArgs: [inquiryId],
        );
        return d;
      }
      final linked = source['cliente_id'] as int?;
      if (linked != null && linked != customerId) {
        throw StateError('Customer already linked');
      }
      final clients = await txn.query('customers');
      final matches = matching(clients, source);
      int cid;
      if (customerId == null) {
        if (matches.isNotEmpty) throw StateError('Choose existing customer');
        if (text(source['nombre']).isEmpty || phone(source['telefono']).isEmpty) {
          throw StateError('Missing contact');
        }
        cid = await txn.insert('customers', {
          'name': text(source['nombre']),
          'phone': normalizedPhone,
          'email': normalizedEmail.isEmpty ? null : normalizedEmail,
          'sync_uid': V370CustomerUid.newUid(),
        });
      } else {
        if (!clients.any((c) => c['id'] == customerId) ||
            (linked == null && !matches.any((c) => c['id'] == customerId))) {
          throw StateError('Invalid customer');
        }
        cid = customerId;
        final c = clients.singleWhere((c) => c['id'] == cid);
        // Do not overwrite a different contact in an existing record.
        final updates = <String, Object?>{
          if (text(c['phone']).isEmpty &&
              !clients.any(
                (other) =>
                    other['id'] != cid &&
                    phone(other['phone']) == phone(normalizedPhone),
              ))
            'phone': normalizedPhone,
          if (text(c['email']).isEmpty &&
              normalizedEmail.isNotEmpty &&
              !clients.any(
                (other) =>
                    other['id'] != cid &&
                    text(other['email']).toLowerCase() == normalizedEmail,
              ))
            'email': normalizedEmail,
        };
        if (updates.isNotEmpty) {
          await txn.update(
            'customers',
            updates,
            where: 'id=?',
            whereArgs: [cid],
          );
        }
      }
      final snapshot = <String, Object?>{
        for (final key in [
          'referencia',
          'marca',
          'modelo',
          'modelo_desconocido',
          'sintomas',
          'descripcion',
          'nombre',
          'telefono',
          'correo',
          'origen',
          'fecha_recepcion',
        ])
          key: source[key],
        'falla': issue(source),
        if (local != null)
          'contacto_original': {
            for (final key in ['nombre', 'telefono', 'correo'])
              key: original[key],
          },
      };
      int did;
      if (deviceId == null) {
        did = await txn.insert('devices', {
          'customer_id': cid,
          'brand': brand.trim(),
          'model': model.trim(),
          'web_intake_json': jsonEncode([snapshot]),
        });
      } else {
        final d = allDevices.singleWhere(
          (d) => d['id'] == deviceId && d['customer_id'] == cid,
        );
        if (text(d['brand']).toLowerCase() != brand.trim().toLowerCase() ||
            text(d['model']).toLowerCase() != model.trim().toLowerCase()) {
          throw StateError('Equipment mismatch');
        }
        did = deviceId;
        await txn.update(
          'devices',
          {
            'web_intake_json': jsonEncode([
              ...snapshots(d['web_intake_json']),
              snapshot,
            ]),
          },
          where: 'id=?',
          whereArgs: [did],
        );
      }
      await txn.update(
        'web_inquiries',
        {'cliente_id': cid},
        where: 'server_id=?',
        whereArgs: [inquiryId],
      );
      return (await txn.query(
        'devices',
        where: 'id=?',
        whereArgs: [did],
      )).single;
    });
  }

  Future<List<Map<String, Object?>>> pending(
    Map<String, Object?> device,
  ) async {
    final rows = await db.query(
      'devices',
      where: 'id=?',
      whereArgs: [device['id']],
    );
    if (rows.isEmpty) return [];
    final used = (await db.query(
      'work_orders',
      columns: ['web_inquiry_ref'],
      where: 'web_inquiry_ref IS NOT NULL',
    )).map((r) => r['web_inquiry_ref']).toSet();
    return snapshots(rows.single['web_intake_json'])
        .where((s) => !used.contains(s['referencia']))
        .toList();
  }
}

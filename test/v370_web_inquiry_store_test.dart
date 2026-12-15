import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;
import 'package:v370_apk/v370_web_inquiry_store.dart';
import 'package:v370_apk/workshop_sample.dart';

Map<String, Object?> inquiry(int id) => {
  'id': id,
  'referencia': 'reference-$id',
  'marca': 'iPhone',
  'modelo': 'S22',
  'modelo_desconocido': false,
  'sintomas': ['No carga', 'Diagnóstico'],
  'descripcion': '  Texto original  ',
  'nombre': 'Prueba',
  'telefono': '3410000000',
  'correo': null,
  'origen': 'web',
  'fecha_recepcion': '2026-12-02T19:28:00.123Z',
};

void main() {
  late Directory dir;
  late String path;
  Database? db;

  setUpAll(() {
    ffi.sqfliteFfiInit();
    databaseFactory = ffi.databaseFactoryFfi;
  });
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('v370_web_');
    path = '${dir.path}${Platform.pathSeparator}test.db';
  });
  tearDown(() async {
    if (db?.isOpen ?? false) await db!.close();
    db = null;
    await dir.delete(recursive: true);
  });

  test('Fresh SQLite v36 creates empty isolated inbox', () async {
    db = await openWorkshopForTesting(databasePath: path);
    final store = WebInquiryStore(db!);
    expect(await db!.getVersion(), 40);
    expect(await store.cursor(), 0);
    expect(await store.unreadCount(), 0);
    expect(await store.list(), isEmpty);
  });

  test('v33 to v36 preserves existing customers and orders', () async {
    db = await openWorkshopForTesting(databasePath: path);
    await db!.insert('customers', {'id': 1, 'name': 'Cliente existente'});
    await db!.insert('devices', {'id': 1, 'customer_id': 1, 'model': 'Prueba'});
    await db!.insert('work_orders', {
      'id': 1,
      'device_id': 1,
      'code': 'A-001',
      'issue': 'Prueba',
      'status': 'Pendiente',
    });
    final before = await db!.query('work_orders');
    final customers = await db!.query('customers');
    // Reconstruct the v33 schema: this patch adds only the inbox table/index.
    await db!.execute('DROP TABLE order_public_profile_outbox');
    await db!.execute('DROP TABLE order_public_outbox');
    await db!.execute('DROP TABLE order_public_tracking');
    await db!.execute('DROP TABLE web_inquiry_local');
    await db!.execute('DROP TABLE web_inquiries');
    await db!.setVersion(33);
    await db!.close();
    db = await openWorkshopForTesting(databasePath: path);
    expect(await db!.getVersion(), 40);
    expect(await db!.query('work_orders'), before);
    expect(await db!.query('customers'), customers);
    expect(await WebInquiryStore(db!).list(), isEmpty);
    expect(await db!.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    expect(
      (await db!.rawQuery('PRAGMA integrity_check')).single.values.single,
      'ok',
    );
  });

  test(
    'Retry preserves exact fields, read status and cursor after reopen',
    () async {
      db = await openWorkshopForTesting(databasePath: path);
      var store = WebInquiryStore(db!);
      expect(await store.cachePage([inquiry(1), inquiry(3)]), 2);
      await store.markRead(1);
      expect(await store.cachePage([inquiry(1), inquiry(3)]), 0);
      await db!.close();
      db = await openWorkshopForTesting(databasePath: path);
      store = WebInquiryStore(db!);
      expect(await store.cursor(), 3);
      expect(await store.unreadCount(), 1);
      final rows = await store.list();
      expect(rows.map((r) => r['server_id']), [3, 1]);
      expect(rows.last['leida_en'], isNotNull);
      expect(rows.last['descripcion'], '  Texto original  ');
      expect(rows.last['sintomas'], ['No carga', 'Diagnóstico']);
      expect(rows.last['marca'], 'iPhone');
      expect(rows.last['modelo'], 'S22');
      expect(await db!.query('customers'), isEmpty);
      expect(await db!.query('work_orders'), isEmpty);
    },
  );

  test('Conflicting identity rolls back entire page', () async {
    db = await openWorkshopForTesting(databasePath: path);
    final store = WebInquiryStore(db!);
    await store.cachePage([inquiry(1)]);
    await expectLater(
      store.cachePage([
        inquiry(2),
        {...inquiry(3), 'referencia': 'reference-1'},
      ]),
      throwsFormatException,
    );
    expect(await store.cursor(), 1);
    expect(await store.unreadCount(), 1);
    await expectLater(
      store.cachePage([inquiry(3), inquiry(2)]),
      throwsFormatException,
    );
    expect(await store.cursor(), 1);
  });
}

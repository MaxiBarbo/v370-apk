import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;
import 'package:v370_apk/v370_web_customer_link.dart';
import 'package:v370_apk/v370_web_inquiry_store.dart';
import 'package:v370_apk/workshop_sample.dart';

Map<String, Object?> inquiry(int id) => {
  'id': id,
  'referencia': 'ref-$id',
  'marca': 'Motorola',
  'modelo': 'g10',
  'modelo_desconocido': false,
  'sintomas': ['No carga'],
  'descripcion': 'Original',
  'nombre': 'Prueba',
  'telefono': '3410000000',
  'correo': 'test@example.com',
  'origen': 'web',
  'fecha_recepcion': '2026-12-02T19:28:00Z',
};
Map<String, Object?> customer(String phone) => {
  'name': 'Prueba',
  'phone': phone,
  'email': 'test@example.com',
  'address': null,
  'sync_uid': 'test-$phone',
};

void main() {
  late Directory dir;
  late String path;
  late Database db;
  setUpAll(() {
    ffi.sqfliteFfiInit();
    databaseFactory = ffi.databaseFactoryFfi;
  });
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('v370_customer_link_');
    path = '${dir.path}/test.db';
    db = await openWorkshopForTesting(databasePath: path);
  });
  tearDown(() async {
    if (db.isOpen) await db.close();
    await dir.delete(recursive: true);
  });

  test(
    'manual registration preserves source, creates no order or device',
    () async {
      final store = WebInquiryStore(db);
      await store.cachePage([inquiry(1)]);
      await store.markRead(1);
      final old = (await store.list()).single;
      final id = await WebInquiryCustomerLink(db)
          .createCustomer(1, customer('3410000000'));
      final record = (await db.query('customers')).single;
      expect(record['id'], id);
      expect(record['name'], 'Prueba');
      expect(record['phone'], '3410000000');
      expect(record['email'], 'test@example.com');
      expect(record['address'], isNull);
      expect((await store.list()).single, {...old, 'cliente_id': id});
      expect(await db.query('devices'), isEmpty);
      expect(await db.query('work_orders'), isEmpty);
      await db.close();
      db = await openWorkshopForTesting(databasePath: path);
      expect((await WebInquiryStore(db).list()).single['cliente_id'], id);
    },
  );
  test(
    'repeat and conflicting contacts cannot create duplicate customers',
    () async {
      final store = WebInquiryStore(db);
      await store.cachePage([inquiry(1), inquiry(2)]);
      final service = WebInquiryCustomerLink(db);
      await service.createCustomer(1, customer('3410000000'));
      await expectLater(
        service.createCustomer(1, customer('3410000001')),
        throwsStateError,
      );
      await expectLater(
        service.createCustomer(2, customer('3410000000')),
        throwsStateError,
      );
      expect(await db.query('customers'), hasLength(1));
      expect((await store.list()).first['cliente_id'], isNull);
    },
  );
  test('deletion unlinks but preserves original inquiry', () async {
    final store = WebInquiryStore(db);
    await store.cachePage([inquiry(1)]);
    final id = await WebInquiryCustomerLink(db)
        .createCustomer(1, customer('3410000000'));
    await db.delete('customers', where: 'id = ?', whereArgs: [id]);
    expect((await store.list()).single['cliente_id'], isNull);
    expect((await store.list()).single['descripcion'], 'Original');
    expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
  });
  test('v34 to v36 preserves cached records and existing customers', () async {
    await WebInquiryStore(db).cachePage([inquiry(1)]);
    await WebInquiryStore(db).markRead(1);
    await db.insert('customers', customer('3410000000'));
    final old = (await WebInquiryStore(db).list()).single;
    final clients = await db.query('customers');
    await db.execute('DROP TABLE order_public_profile_outbox');
    await db.execute('DROP TABLE order_public_outbox');
    await db.execute('DROP TABLE order_public_tracking');
    await db.execute('DROP TABLE web_inquiry_local');
    await db.execute('DROP INDEX idx_web_inquiries_customer');
    await db.execute('ALTER TABLE web_inquiries DROP COLUMN cliente_id');
    await db.setVersion(34);
    await db.close();
    db = await openWorkshopForTesting(databasePath: path);
    expect(await db.getVersion(), 40);
    expect((await WebInquiryStore(db).list()).single, old);
    expect(await db.query('customers'), clients);
    expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
  });
}

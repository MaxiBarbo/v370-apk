import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;
import 'package:v370_apk/v370_web_intake.dart';
import 'package:v370_apk/v370_web_customer_link.dart';
import 'package:v370_apk/v370_web_inquiry_store.dart';
import 'package:v370_apk/v370_public_tracking.dart';
import 'package:v370_apk/workshop_sample.dart';

Map<String, Object?> inquiry(int id) => {
  'id': id,
  'referencia': 'source-$id',
  'marca': 'Samsung',
  'modelo': 'Galaxy S22',
  'modelo_desconocido': false,
  'sintomas': ['No carga', 'Reinicios'],
  'descripcion': 'Se apaga al conectar el cargador.',
  'nombre': 'Cliente de prueba',
  'telefono': '+54 9 341 1234567',
  'correo': 'prueba@example.com',
  'origen': 'web',
  'fecha_recepcion': '2026-12-02T19:28:00Z',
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
    dir = await Directory.systemTemp.createTemp('v370_intake_');
    path = '${dir.path}/source.db';
    db = await openWorkshopForTesting(databasePath: path);
  });
  tearDown(() async {
    if (db.isOpen) await db.close();
    await dir.delete(recursive: true);
  });
  Future<Map<String, Object?>> convert(
    int id, {
    int? customerId,
    int? deviceId,
  }) => WebIntake(db).convert(
    id,
    customerId: customerId,
    deviceId: deviceId,
    brand: 'Samsung',
    model: 'Galaxy S22',
  );
  Future<Map<String, Object?>> first() async {
    await WebInquiryStore(db).cachePage([inquiry(1)]);
    return convert(1);
  }

  test('full backup restores inbox, read state, local contact, deletion and customer link offline', () async {
    final store = WebInquiryStore(db);
    await store.cachePage([inquiry(1), inquiry(2), inquiry(3), inquiry(4)]);
    final device = await convert(1);
    await store.markRead(1);
    await store.editContact(
      2,
      'Contacto corregido',
      '3415551234',
      'otro@example.com',
    );
    await store.deleteLocal(3);
    final bytes = await exportWorkshopBackupForTesting(db);
    final target = await openWorkshopForTesting(
      databasePath: '${dir.path}/inbox.db',
    );
    try {
      await target.insert('customers', {
        'id': 1,
        'name': 'Cliente preexistente',
      });
      await importWorkshopBackupForTesting(target, bytes);
      final restored = WebInquiryStore(target);
      expect(await restored.cursor(), 4);
      expect(await restored.unreadCount(), 2);
      final list = await restored.list();
      expect(list.map((r) => r['server_id']), [4, 2, 1]);
      expect(list[1]['nombre'], 'Contacto corregido');
      expect(list[1]['telefono'], '3415551234');
      expect(list[1]['correo'], 'otro@example.com');
      expect(list[2]['leida_en'], isNotNull);
      final restoredDevice = (await target.query('devices')).single;
      expect(restoredDevice['customer_id'], isNot(device['customer_id']));
      expect(list[2]['cliente_id'], restoredDevice['customer_id']);
      expect(
        await restored.cachePage([
          inquiry(1),
          inquiry(2),
          inquiry(3),
          inquiry(4),
        ]),
        0,
      );
      await importWorkshopBackupForTesting(target, bytes);
      expect((await restored.list()).map((r) => r['server_id']), [4, 2, 1]);
      expect(await target.query('devices'), hasLength(1));
      expect(await target.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    } finally {
      await target.close();
    }
  });

  test('merge keeps local edits and read state and never resurrects deleted inquiries', () async {
    final store = WebInquiryStore(db);
    await store.cachePage([inquiry(1), inquiry(2), inquiry(3)]);
    await store.editContact(1, 'Anterior', '1111', null);
    await store.markRead(1);
    await store.deleteLocal(2);
    final bytes = await exportWorkshopBackupForTesting(db);
    await store.editContact(1, 'Actual', '2222', null);
    await store.markUnread(1);
    await store.deleteLocal(3);
    await store.cachePage([inquiry(4)]);
    await importWorkshopBackupForTesting(db, bytes);
    final list = await store.list();
    expect(list.map((r) => r['server_id']), [4, 1]);
    expect(list.last['nombre'], 'Actual');
    expect(list.last['leida_en'], isNull);
    expect(await store.cursor(), 4);
  });

  test('restoring deletion also hides an already synced inquiry', () async {
    final store = WebInquiryStore(db);
    await store.cachePage([inquiry(1)]);
    await store.deleteLocal(1);
    final bytes = await exportWorkshopBackupForTesting(db);
    final target = await openWorkshopForTesting(
      databasePath: '${dir.path}/synced.db',
    );
    try {
      final restored = WebInquiryStore(target);
      await restored.cachePage([inquiry(1)]);
      await restored.editContact(1, 'Local', '12345', null);
      await importWorkshopBackupForTesting(target, bytes);
      expect(await restored.list(), isEmpty);
      expect(
        (await target.query('web_inquiry_local')).single['contact_json'],
        isNull,
      );
      expect(await restored.cursor(), 1);
    } finally {
      await target.close();
    }
  });

  test(
    'invalid inbox action or conflicting original rolls back entire backup',
    () async {
      await first();
      final source = await exportWorkshopBackupForTesting(db);
      final payload = jsonDecode(utf8.decode(source)) as Map;
      final inbox = payload['webInboxV1'] as Map;
      inbox['local'] = [
        {'server_id': 999, 'deleted': 1, 'contact_json': null},
      ];
      final target = await openWorkshopForTesting(
        databasePath: '${dir.path}/invalid.db',
      );
      try {
        await expectLater(
          importWorkshopBackupForTesting(
            target,
            Uint8List.fromList(utf8.encode(jsonEncode(payload))),
          ),
          throwsA(isA<FormatException>()),
        );
        expect(await target.query('customers'), isEmpty);
        expect(await target.query('web_inquiries'), isEmpty);
        await WebInquiryStore(target).cachePage([
          {...inquiry(1), 'referencia': 'otro-origen'},
        ]);
        await expectLater(
          importWorkshopBackupForTesting(target, source),
          throwsA(isA<FormatException>()),
        );
        expect(await target.query('customers'), isEmpty);
        expect(
          (await target.query('web_inquiries')).single['referencia'],
          'otro-origen',
        );
      } finally {
        await target.close();
      }
    },
  );

  test('old backup without inbox extension remains readable and leaves local inbox intact', () async {
    final store = WebInquiryStore(db);
    await store.cachePage([inquiry(1)]);
    final old = jsonDecode(
      utf8.decode(await exportWorkshopBackupForTesting(db)),
    ) as Map;
    old.remove('webInboxV1');
    await store.deleteLocal(1);
    await importWorkshopBackupForTesting(
      db,
      Uint8List.fromList(utf8.encode(jsonEncode(old))),
    );
    expect(await store.list(), isEmpty);
    expect(await store.cursor(), 1);
  });

  test('new conversion preserves all available contact and equipment data without receiving an order', () async {
    final device = await first();
    final customer = (await db.query('customers')).single;
    expect(customer['name'], 'Cliente de prueba');
    expect(customer['phone'], '+5493411234567');
    expect(customer['email'], 'prueba@example.com');
    expect(device['customer_id'], customer['id']);
    expect(device['brand'], 'Samsung');
    expect(device['model'], 'Galaxy S22');
    final snapshot = (await WebIntake(db).pending(device)).single;
    expect(
      snapshot['falla'],
      'No carga, Reinicios\nSe apaga al conectar el cargador.',
    );
    expect(snapshot['referencia'], 'source-1');
    expect(snapshot['fecha_recepcion'], '2026-12-02T19:28:00Z');
    expect(snapshot['telefono'], inquiry(1)['telefono']);
    expect(snapshot['origen'], 'web');
    expect(await db.query('work_orders'), isEmpty);
    expect(
      (await WebInquiryStore(db).list()).single['cliente_id'],
      customer['id'],
    );
    await db.close();
    db = await openWorkshopForTesting(databasePath: path);
    expect((await convert(1))['id'], device['id']);
    expect(await db.query('customers'), hasLength(1));
    expect(await db.query('devices'), hasLength(1));
    expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
  });
  test('explicit match reuses customer and physical device; independent inquiries retained', () async {
    final device = await first();
    await WebInquiryStore(db).cachePage([inquiry(2)]);
    await expectLater(convert(2), throwsStateError);
    final same = await convert(
      2,
      customerId: device['customer_id'] as int,
      deviceId: device['id'] as int,
    );
    expect(same['id'], device['id']);
    expect(await db.query('customers'), hasLength(1));
    expect(await db.query('devices'), hasLength(1));
    expect((await WebIntake(db).pending(same)).map((s) => s['referencia']), [
      'source-1',
      'source-2',
    ]);
  });
  test('previously linked customer can receive a device; existing contact not overwritten', () async {
    await WebInquiryStore(db).cachePage([inquiry(1)]);
    final cid = await WebInquiryCustomerLink(db).createCustomer(1, {
      'name': 'Nombre existente',
      'phone': '3417654321',
      'sync_uid': 'existing',
    });
    final d = await convert(1, customerId: cid);
    final c = (await db.query('customers')).single;
    expect(c['name'], 'Nombre existente');
    expect(c['phone'], '3417654321');
    expect(c['email'], 'prueba@example.com');
    expect(d['customer_id'], cid);
    expect(
      (await WebIntake(db).pending(d)).single['telefono'],
      inquiry(1)['telefono'],
    );
  });
  test('edited contact used, original source retained', () async {
    final store = WebInquiryStore(db);
    await store.cachePage([inquiry(1)]);
    await store.editContact(
      1,
      'Nombre corregido',
      '3419999999',
      'otro@example.com',
    );
    final d = await convert(1);
    final c = (await db.query('customers')).single;
    expect(c['name'], 'Nombre corregido');
    expect(c['phone'], '3419999999');
    final snap = (await WebIntake(db).pending(d)).single;
    expect(snap['contacto_original'], {
      'nombre': inquiry(1)['nombre'],
      'telefono': inquiry(1)['telefono'],
      'correo': inquiry(1)['correo'],
    });
    expect(
      (await db.query('web_inquiries')).single['nombre'],
      inquiry(1)['nombre'],
    );
  });
  test('unknown model, wrong device and deleted inquiry cannot leave partial records', () async {
    final store = WebInquiryStore(db);
    await store.cachePage([
      {...inquiry(1), 'modelo': null, 'modelo_desconocido': true},
      inquiry(2),
    ]);
    await expectLater(
      WebIntake(db).convert(1, brand: 'Samsung', model: ''),
      throwsStateError,
    );
    await expectLater(convert(1, deviceId: 999), throwsStateError);
    expect(await db.query('customers'), isEmpty);
    expect(await db.query('devices'), isEmpty);
    await store.deleteLocal(2);
    await expectLater(convert(2), throwsStateError);
    expect(await db.query('customers'), isEmpty);
  });
  test('confirmed order copies editable issue, reserves a normal code and cannot be duplicated', () async {
    final device = await first();
    final source = (await WebIntake(db).pending(device)).single;
    final code = await createWorkshopOrderFromWebForTesting(
      db,
      device,
      source,
      'Falla confirmada por el cliente',
    );
    final order = (await db.query('work_orders')).single;
    expect(order['code'], code);
    expect(order['issue'], 'Falla confirmada por el cliente');
    expect(order['web_inquiry_ref'], 'source-1');
    expect(order['device_id'], device['id']);
    expect(order['received_at'], isA<int>());
    expect(
      (await db.query(V370PublicTracking.table)).single['order_id'],
      order['id'],
    );
    await expectLater(
      createWorkshopOrderFromWebForTesting(db, device, source, 'Duplicada'),
      throwsStateError,
    );
    expect(await db.query('work_orders'), hasLength(1));
    expect(await WebIntake(db).pending(device), isEmpty);
    expect(
      (await db.query('order_sequence')).single['last_number'],
      order['id'],
    );
  });
  test('backup restores source, remaps links, and prevents reimport after syncing same inquiry', () async {
    final device = await first();
    final source = (await WebIntake(db).pending(device)).single;
    await createWorkshopOrderFromWebForTesting(
      db,
      device,
      source,
      'Falla de prueba',
    );
    await WebInquiryStore(db).cachePage([inquiry(2)]);
    await convert(
      2,
      customerId: device['customer_id'] as int,
      deviceId: device['id'] as int,
    );
    final bytes = await exportWorkshopBackupForTesting(db);
    final target = await openWorkshopForTesting(
      databasePath: '${dir.path}/target.db',
    );
    try {
      await target.insert('customers', {'id': 1, 'name': 'Otro cliente'});
      await target.insert('devices', {
        'id': 1,
        'customer_id': 1,
        'model': 'Otro teléfono',
      });
      await WebInquiryStore(target).cachePage([inquiry(1), inquiry(2)]);
      await importWorkshopBackupForTesting(target, bytes);
      final order = (await target.query('work_orders')).single;
      expect(order['web_inquiry_ref'], 'source-1');
      expect(order['device_id'], isNot(1));
      final d = (await target.query(
        'devices',
        where: 'id=?',
        whereArgs: [order['device_id']],
      )).single;
      expect(
        (await WebIntake(target).pending(d)).single['referencia'],
        'source-2',
      );
      final imported = await WebIntake(target).convert(
        1,
        customerId: d['customer_id'] as int,
        brand: 'Samsung',
        model: 'Galaxy S22',
      );
      expect(imported['id'], d['id']);
      expect(await target.query('devices'), hasLength(2));
      expect(await target.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    } finally {
      await target.close();
    }
  });
  test(
    'older backup cannot erase existing inquiry snapshot or order link',
    () async {
      final d = await first();
      final src = (await WebIntake(db).pending(d)).single;
      await createWorkshopOrderFromWebForTesting(db, d, src, 'Falla');
      final payload = jsonDecode(
        utf8.decode(await exportWorkshopBackupForTesting(db)),
      ) as Map;
      for (final row in payload['tables']['devices'] as List) {
        (row as Map).remove('web_intake_json');
      }
      for (final row in payload['tables']['work_orders'] as List) {
        (row as Map).remove('web_inquiry_ref');
      }
      await importWorkshopBackupForTesting(
        db,
        Uint8List.fromList(utf8.encode(jsonEncode(payload))),
      );
      expect(
        (await db.query('work_orders')).single['web_inquiry_ref'],
        'source-1',
      );
      expect(
        WebIntake.snapshots(
          (await db.query('devices')).single['web_intake_json'],
        ).single['referencia'],
        'source-1',
      );
    },
  );
  test('v39 to v40 preserves prior records and tracking identity', () async {
    await db.insert('customers', {'id': 1, 'name': 'Cliente histórico'});
    await db.insert('devices', {
      'id': 1,
      'customer_id': 1,
      'model': 'Histórico',
    });
    await db.insert('work_orders', {
      'id': 1,
      'device_id': 1,
      'code': 'A-001',
      'issue': 'Falla histórica',
      'status': 'Pendiente',
    });
    final code = await db.transaction(
      (txn) => V370PublicTracking.ensureForOrder(txn, 1),
    );
    final before = (await db.query('work_orders')).single;
    await db.execute('DROP INDEX idx_order_web_ref');
    await db.execute('ALTER TABLE work_orders DROP COLUMN web_inquiry_ref');
    await db.execute('ALTER TABLE devices DROP COLUMN web_intake_json');
    await db.setVersion(39);
    await db.close();
    db = await openWorkshopForTesting(databasePath: path);
    expect(await db.getVersion(), 40);
    expect((await db.query('work_orders')).single, before);
    expect(
      (await db.query(V370PublicTracking.table)).single['public_code'],
      code,
    );
    expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    expect(
      (await db.rawQuery('PRAGMA integrity_check')).single.values.single,
      'ok',
    );
  });
}

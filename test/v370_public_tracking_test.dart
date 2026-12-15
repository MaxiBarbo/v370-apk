import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;
import 'package:v370_apk/v370_public_tracking.dart';
import 'package:v370_apk/workshop_sample.dart';

void main() {
  late Directory dir;
  late String path;
  Database? db;
  setUpAll(() {
    ffi.sqfliteFfiInit();
    databaseFactory = ffi.databaseFactoryFfi;
  });
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('v370_tracking_');
    path = '${dir.path}${Platform.pathSeparator}test.db';
  });
  tearDown(() async {
    if (db?.isOpen ?? false) {
      await db!.close();
    }
    db = null;
    await dir.delete(recursive: true);
  });

  Future<void> seedOrder(Database database, int id) async {
    await database.insert('customers', {'id': id, 'name': 'Prueba $id'});
    await database.insert('devices', {
      'id': id,
      'customer_id': id,
      'model': 'Prueba',
    });
    await database.insert('work_orders', {
      'id': id,
      'device_id': id,
      'code': 'A-00$id',
      'issue': 'Prueba',
      'status': 'Pendiente',
    });
  }

  test('Secure code format, distinct sample and no ambiguous characters', () {
    final codes = List.generate(1000, (_) => V370PublicTracking.generateCode());
    expect(codes.every(V370PublicTracking.validCode), isTrue);
    expect(codes.toSet().length, codes.length);
    expect(V370PublicTracking.validCode('A-001'), isFalse);
    expect(V370PublicTracking.validCode('0000-0000-0000-0000-0000'), isFalse);
  });

  test('Public state mapping matches actual SQLite status values', () {
    const expected = {
      'Pendiente': 'Pendiente',
      'Diagnóstico': 'Diagnóstico',
      'Presupuestado': 'Presupuestado',
      'Reparación': 'Reparación',
      'Entregar': 'Listo para retirar',
      'Retirado': 'Entregado',
      'Cancelado': 'Cancelado',
    };
    for (final pair in expected.entries) {
      expect(V370PublicTracking.publicStatus(pair.key), pair.value);
    }
    expect(V370PublicTracking.publicStatus('Desconocido'), isNull);
  });

  test('Fresh v37 and stable independent codes across reopen', () async {
    db = await openWorkshopForTesting(databasePath: path);
    expect(await db!.getVersion(), 40);
    await seedOrder(db!, 1);
    await seedOrder(db!, 2);
    final first = await db!.transaction(
      (txn) => V370PublicTracking.ensureForOrder(txn, 1),
    );
    final second = await db!.transaction(
      (txn) => V370PublicTracking.ensureForOrder(txn, 2),
    );
    expect(first, isNot(second));
    await db!.close();
    db = await openWorkshopForTesting(databasePath: path);
    expect(
      await db!.transaction((txn) => V370PublicTracking.ensureForOrder(txn, 1)),
      first,
    );
    expect(
      await db!.transaction((txn) => V370PublicTracking.ensureForOrder(txn, 2)),
      second,
    );
    await expectLater(
      db!.transaction((txn) => V370PublicTracking.ensureForOrder(txn, 999)),
      throwsStateError,
    );
    expect(await db!.rawQuery('PRAGMA foreign_key_check'), isEmpty);
  });

  test(
    'Upgrade v36 backfills codes without changing orders or customers',
    () async {
      db = await openWorkshopForTesting(databasePath: path);
      await seedOrder(db!, 1);
      await seedOrder(db!, 2);
      final orders = await db!.query('work_orders');
      final customers = await db!.query('customers');
      await db!.execute('DROP TABLE order_public_profile_outbox');
      await db!.execute('DROP TABLE order_public_outbox');
      await db!.execute('DROP TABLE order_public_tracking');
      await db!.setVersion(36);
      await db!.close();
      db = await openWorkshopForTesting(databasePath: path);
      expect(await db!.getVersion(), 40);
      expect(await db!.query('work_orders'), orders);
      expect(await db!.query('customers'), customers);
      final rows = await db!.query(V370PublicTracking.table);
      expect(rows.length, 2);
      expect(rows.map((r) => r['public_code']).toSet().length, 2);
      expect(await db!.rawQuery('PRAGMA foreign_key_check'), isEmpty);
      expect(
        (await db!.rawQuery('PRAGMA integrity_check')).single.values.single,
        'ok',
      );
    },
  );
}

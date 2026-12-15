import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;
import 'package:v370_apk/workshop_sample.dart';

import 'support/legacy_workshop_fixture.dart';

void main() {
  late Directory temporaryDirectory;
  late String databasePath;

  setUpAll(() {
    ffi.sqfliteFfiInit();
    databaseFactory = ffi.databaseFactoryFfi;
  });

  setUp(() async {
    temporaryDirectory = await Directory.systemTemp.createTemp('v370_aud002_');
    addTearDown(() => temporaryDirectory.delete(recursive: true));
    databasePath =
        '${temporaryDirectory.path}${Platform.pathSeparator}aud002_temporal.db';
  });

  test('AUD-002: crea y reabre el esquema v40', () async {
    final db = await openWorkshopForTesting(databasePath: databasePath);
    try {
      expect(await db.getVersion(), 40);
      expect(await db.rawQuery('PRAGMA foreign_keys'), [
        {'foreign_keys': 1},
      ]);
      final tables = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      );
      expect(
        tables.map((row) => row['name']),
        containsAll([
          'customers',
          'devices',
          'work_orders',
          'order_status_history',
          'order_sequence',
          'budgets',
          'budget_items',
          'suppliers',
          'stock_items',
          'stock_movements',
          'order_photos',
          'order_payments',
          'paid_orders',
          'device_frp',
          'frp_pending_devices',
        ]),
      );
      final orderColumns = await db.rawQuery('PRAGMA table_info(work_orders)');
      expect(
        orderColumns.map((row) => row['name']),
        contains('work_performed'),
      );

      await db.insert('customers', {'name': 'Sintético', 'sync_uid': 'aud002'});
      await _expectUniqueSyncUid(db);
      await expectLater(
        db.insert('devices', {'customer_id': -1, 'model': 'Sintético'}),
        throwsA(
          isA<DatabaseException>().having(
            (error) => error.toString(),
            'restricción de clave foránea',
            contains('FOREIGN KEY constraint failed'),
          ),
        ),
      );
    } finally {
      await db.close();
    }

    final reopened = await openWorkshopForTesting(databasePath: databasePath);
    addTearDown(reopened.close);
    expect(await reopened.getVersion(), 40);
    expect(await reopened.query('customers', columns: ['name', 'sync_uid']), [
      {'name': 'Sintético', 'sync_uid': 'aud002'},
    ]);
  });

  test('AUD-002: migra clientes sintéticos de v23 a v40', () async {
    final previous = await openLegacyWorkshopFixture(databasePath, 23);
    expect(await previous.getVersion(), 23);
    final columns = await previous.rawQuery('PRAGMA table_info(customers)');
    expect(columns.map((row) => row['name']), isNot(contains('sync_uid')));
    late Map<String, Object?> original;
    try {
      await previous.insert('customers', {
        'id': 7,
        'name': 'Sintético v23',
        'phone': '3410000000',
      });
      original = (await previous.query('customers')).single;
    } finally {
      await previous.close();
    }

    final migrated = await openWorkshopForTesting(databasePath: databasePath);
    addTearDown(migrated.close);
    expect(await migrated.getVersion(), 40);
    expect(await migrated.query('customers'), [
      {...original, 'sync_uid': null},
    ]);
    expect(
      await migrated.update(
        'customers',
        {'sync_uid': 'aud002'},
        where: 'id = ?',
        whereArgs: [7],
      ),
      1,
    );
    await _expectUniqueSyncUid(migrated);
    expect(await migrated.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    expect(
      (await migrated.rawQuery('PRAGMA integrity_check')).single.values.single,
      'ok',
    );
  });
}

Future<void> _expectUniqueSyncUid(Database db) => expectLater(
  db.insert('customers', {'name': 'Duplicado', 'sync_uid': 'aud002'}),
  throwsA(
    isA<DatabaseException>().having(
      (error) => error.isUniqueConstraintError(),
      'restricción de unicidad',
      isTrue,
    ),
  ),
);

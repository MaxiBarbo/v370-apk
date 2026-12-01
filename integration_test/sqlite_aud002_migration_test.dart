import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sqflite/sqflite.dart';
import 'package:v370_apk/workshop_sample.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('AUD-002: migracion SQLite 23 a 25', (tester) async {
    final directory = await getDatabasesPath();
    final path = '$directory/v370_aud002_migration23.db';

    await deleteDatabase(path);

    Database? db;

    try {
      db = await openWorkshopForTesting(databasePath: path);

      await db.insert('customers', {'id': 900001, 'name': 'Cliente auditoria'});

      await db.insert('devices', {
        'id': 900001,
        'customer_id': 900001,
        'model': 'Equipo auditoria',
      });

      await db.insert('work_orders', {
        'id': 900001,
        'device_id': 900001,
        'code': 'AUD-002-23',
        'issue': 'Prueba de migracion',
        'status': 'Pendiente',
        'work_performed': 'Trabajo conservado',
      });

      await db.close();
      db = null;

      // Simular el esquema anterior sin sync_uid.
      db = await openDatabase(path);

      await db.execute('PRAGMA foreign_keys = OFF');

      await db.transaction((txn) async {
        await txn.execute('''
          CREATE TABLE customers_v23 (
            id INTEGER PRIMARY KEY,
            name TEXT NOT NULL
          )
        ''');

        await txn.execute('''
          INSERT INTO customers_v23 (id, name)
          SELECT id, name FROM customers
        ''');

        await txn.execute('DROP TABLE customers');

        await txn.execute('ALTER TABLE customers_v23 RENAME TO customers');
      });
      for (final column in ['cancellation_reason', 'cancelled_at', 'returned_at']) {
        await db.execute('ALTER TABLE work_orders DROP COLUMN $column');
      }
      await db.setVersion(23);

      await db.close();
      db = null;

      // Ejecutar la migracion real de la aplicacion.
      db = await openWorkshopForTesting(databasePath: path);

      expect(await db.getVersion(), 25);

      final columns = await db.rawQuery('PRAGMA table_info(customers)');
      expect(columns.map((row) => row['name']), contains('sync_uid'));

      final indexes = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'index'",
      );

      expect(
        indexes.map((row) => row['name']),
        contains('idx_customers_sync_uid'),
      );

      final customers = await db.query(
        'customers',
        where: 'id = ?',
        whereArgs: [900001],
      );

      expect(customers.single['name'], 'Cliente auditoria');

      final orders = await db.query(
        'work_orders',
        where: 'id = ?',
        whereArgs: [900001],
      );

      expect(orders.single['work_performed'], 'Trabajo conservado');

      final integrity = await db.rawQuery('PRAGMA integrity_check');
      expect(integrity.first.values.first, 'ok');

      final violations = await db.rawQuery('PRAGMA foreign_key_check');
      expect(violations, isEmpty);
    } finally {
      if (db != null && db.isOpen) {
        await db.close();
      }

      await deleteDatabase(path);
    }
  });
}

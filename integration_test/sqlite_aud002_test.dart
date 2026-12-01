import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sqflite/sqflite.dart';
import 'package:v370_apk/workshop_sample.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('AUD-002: inicializacion limpia SQLite', (tester) async {
    final directory = await getDatabasesPath();
    final path = '$directory/v370_aud002_test.db';

    // Solo se elimina la base temporal de auditoria.
    await deleteDatabase(path);

    Database? db;

    try {
      db = await openWorkshopAuditDatabase();

      final version = await db.getVersion();
      expect(version, 25);

      final integrity = await db.rawQuery('PRAGMA integrity_check');
      expect(integrity.first.values.first, 'ok');

      final foreignKeys = await db.rawQuery('PRAGMA foreign_keys');
      expect(foreignKeys.first.values.first, 1);

      final violations = await db.rawQuery('PRAGMA foreign_key_check');
      expect(violations, isEmpty);

      final tables = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      );

      final tableNames = tables.map((row) => row['name']).toSet();

      expect(tableNames, contains('customers'));
      expect(tableNames, contains('devices'));
      expect(tableNames, contains('work_orders'));

      for (final table in ['customers', 'devices', 'work_orders']) {
        final result = await db.rawQuery(
          'SELECT COUNT(*) AS total FROM $table',
        );

        expect(
          result.first['total'],
          0,
          reason: 'La tabla $table debe comenzar vacia.',
        );
      }

      await db.close();
      db = null;

      // Verifica que la base se pueda abrir nuevamente.
      db = await openWorkshopAuditDatabase();

      expect(await db.getVersion(), 25);
      expect(await db.rawQuery('PRAGMA integrity_check'), isNotEmpty);
    } finally {
      if (db != null && db.isOpen) {
        await db.close();
      }

      // Limpieza exclusiva de la base temporal.
      await deleteDatabase(path);
    }
  });
}

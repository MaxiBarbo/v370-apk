import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;
import 'package:v370_apk/workshop_sample.dart';

void main() {
  test('Tracking: v24 a v25 conserva órdenes e historial', () async {
    ffi.sqfliteFfiInit();
    databaseFactory = ffi.databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('v370_tracking_');
    final path = '${dir.path}/audit.db';
    Database? db;
    try {
      db = await openWorkshopForTesting(databasePath: path);
      await db.insert('customers', {'id': 1, 'name': 'Auditoria'});
      await db.insert('devices', {'id': 1, 'customer_id': 1, 'model': 'Prueba'});
      await db.insert('work_orders', {'id': 1, 'device_id': 1, 'code': 'V370-001', 'issue': 'Prueba', 'status': 'Pendiente'});
      await db.insert('order_status_history', {'order_id': 1, 'previous_status': 'Diagnóstico', 'new_status': 'Pendiente', 'changed_at': 1000});
      for (final column in ['cancellation_reason', 'cancelled_at', 'returned_at']) {
        await db.execute('ALTER TABLE work_orders DROP COLUMN $column');
      }
      await db.setVersion(24);
      final before = (await db.query('work_orders')).single;
      final history = await db.query('order_status_history');
      await db.close();
      db = await openWorkshopForTesting(databasePath: path);
      expect(await db.getVersion(), 25);
      expect((await db.query('work_orders')).single, {...before, 'cancellation_reason': null, 'cancelled_at': null, 'returned_at': null});
      expect(await db.query('order_status_history'), history);
      expect((await db.rawQuery('PRAGMA integrity_check')).single.values.first, 'ok');
      expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    } finally {
      if (db != null && db.isOpen) await db.close();
      await dir.delete(recursive: true);
    }
  });
}

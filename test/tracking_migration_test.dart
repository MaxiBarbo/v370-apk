import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;
import 'package:v370_apk/workshop_sample.dart';
import 'package:v370_apk/v370_public_tracking.dart';

import 'support/legacy_workshop_fixture.dart';

void main() {
  test(
    'Tracking: v24 a v40 conserva órdenes, historial y datos económicos',
    () async {
      ffi.sqfliteFfiInit();
      databaseFactory = ffi.databaseFactoryFfi;
      final dir = await Directory.systemTemp.createTemp('v370_tracking_');
      final path = '${dir.path}/audit.db';
      Database? db;
      try {
        db = await openLegacyWorkshopFixture(path, 24);
        expect(await db.getVersion(), 24);
        final columns = await db.rawQuery('PRAGMA table_info(work_orders)');
        expect(columns.map((r) => r['name']), isNot(contains('planning_json')));
        expect(
          columns.map((r) => r['name']),
          isNot(contains('cancellation_reason')),
        );
        await db.insert('customers', {
          'id': 1,
          'name': 'Auditoria',
          'sync_uid': 'legacy-test',
        });
        await db.insert('devices', {
          'id': 1,
          'customer_id': 1,
          'model': 'Prueba',
        });
        await db.insert('work_orders', {
          'id': 1,
          'device_id': 1,
          'code': 'V370-001',
          'issue': 'Prueba',
          'status': 'Pendiente',
          'agreed_cents': 8000000,
        });
        await db.insert('order_status_history', {
          'order_id': 1,
          'previous_status': 'Diagnóstico',
          'new_status': 'Pendiente',
          'changed_at': 1000,
        });
        await db.insert('budgets', {'id': 1, 'order_id': 1});
        await db.insert('budget_items', {
          'budget_id': 1,
          'description': 'Repuesto',
          'amount_cents': 3500000,
        });
        await db.insert('order_payments', {
          'order_id': 1,
          'amount_cents': 2000000,
          'is_deposit': 1,
          'received_at': 1000,
        });
        await db.insert('stock_items', {
          'id': 1,
          'name': 'Pantalla',
          'model': 'Prueba',
          'quantity': 5,
        });
        await db.insert('stock_movements', {
          'stock_item_id': 1,
          'delta': 5,
          'reason': 'Saldo inicial',
          'recorded_at': 1000,
        });
        final before = (await db.query('work_orders')).single;
        final history = await db.query('order_status_history');
        final original = <String, List<Map<String, Object?>>>{};
        for (final table in [
          'customers',
          'devices',
          'budgets',
          'budget_items',
          'order_payments',
          'stock_items',
          'stock_movements',
        ]) {
          original[table] = await db.query(table);
        }
        await db.close();
        db = await openWorkshopForTesting(databasePath: path);
        expect(await db.getVersion(), 40);
        expect((await db.query('work_orders')).single, {
          ...before,
          'code': 'A-001',
          'cancellation_reason': null,
          'cancelled_at': null,
          'returned_at': null,
          'planning_json': null,
          'pickup_minutes': null,
          'web_inquiry_ref': null,
        });
        expect(await db.query('order_status_history'), [
          for (final row in history) {...row, 'cancellation_log': null},
        ]);
        for (final entry in original.entries) {
          final rows = await db.query(entry.key);
          expect(rows.length, entry.value.length);
          for (var i = 0; i < rows.length; i++) {
            expect(rows[i], containsPair('id', entry.value[i]['id']));
            for (final field in entry.value[i].entries) {
              expect(
                rows[i][field.key],
                field.value,
                reason: '${entry.key}.${field.key}',
              );
            }
          }
        }
        expect((await db.query('order_sequence')).single['last_number'], 1);
        final tracking = (await db.query('order_public_tracking')).single;
        expect(tracking['order_id'], 1);
        expect(
          V370PublicTracking.validCode(tracking['public_code'] as String),
          isTrue,
        );
        expect(
          (await db.query('order_public_outbox')).single['estado'],
          'Pendiente',
        );
        expect(
          (await db.rawQuery('PRAGMA integrity_check')).single.values.single,
          'ok',
        );
        expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
        await db.close();
        db = await openWorkshopForTesting(databasePath: path);
        expect((await db.query('order_public_tracking')).single, tracking);
      } finally {
        if (db != null && db.isOpen) await db.close();
        await dir.delete(recursive: true);
      }
    },
  );
}

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;
import 'package:v370_apk/v370_web_inquiry_store.dart';
import 'package:v370_apk/v370_web_customer_link.dart';
import 'package:v370_apk/v370_web_inbox.dart';
import 'package:v370_apk/v370_web_inquiry_detail.dart';
import 'package:v370_apk/workshop_sample.dart';

Map<String, Object?> source(int id) => {
  'id': id,
  'referencia': 'ref-$id',
  'marca': 'Motorola',
  'modelo': 'g10',
  'modelo_desconocido': false,
  'sintomas': ['No carga'],
  'descripcion': 'Original',
  'nombre': 'Prueba $id',
  'telefono': '3410000000',
  'correo': null,
  'origen': 'web',
  'fecha_recepcion': '2026-12-02T19:28:00Z',
};
Map<String, Object?> uiRow(int id) => {
  ...source(id),
  'server_id': id,
  'leida_en': '2026-12-03T00:00:00Z',
};
void largeScreen(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(800, 1600);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  group('local inquiry actions', () {
    late Directory dir;
    late String path;
    late Database db;
    setUpAll(() {
      ffi.sqfliteFfiInit();
      databaseFactory = ffi.databaseFactoryFfi;
    });
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('v370_actions_');
      path = '${dir.path}/test.db';
      db = await openWorkshopForTesting(databasePath: path);
    });
    tearDown(() async {
      if (db.isOpen) await db.close();
      await dir.delete(recursive: true);
    });
    test('deleting latest unread inquiry preserves cursor and survives retry and reopen', () async {
      var store = WebInquiryStore(db);
      await store.cachePage([source(1), source(2)]);
      await store.deleteLocal(2);
      expect(await store.cursor(), 2);
      expect(await store.unreadCount(), 1);
      expect(await store.cachePage([source(1), source(2)]), 0);
      await db.close();
      db = await openWorkshopForTesting(databasePath: path);
      store = WebInquiryStore(db);
      expect((await store.list()).single['server_id'], 1);
      expect(await store.cursor(), 2);
      expect(await store.unreadCount(), 1);
    });
    test(
      'local contact edit preserves submitted values and survives retry',
      () async {
        final store = WebInquiryStore(db);
        await store.cachePage([source(1)]);
        await store.editContact(
          1,
          'Nombre corregido',
          '3411234567',
          'nuevo@example.com',
        );
        await store.cachePage([source(1)]);
        expect((await store.list()).single['nombre'], 'Nombre corregido');
        expect((await store.list()).single['correo'], 'nuevo@example.com');
        expect((await db.query('web_inquiries')).single['nombre'], 'Prueba 1');
        expect((await db.query('web_inquiries')).single['correo'], isNull);
      },
    );
    test(
      'deleting linked inquiry leaves customer and prevents reconversion',
      () async {
        final store = WebInquiryStore(db);
        await store.cachePage([source(1)]);
        final link = WebInquiryCustomerLink(db);
        final customer = <String, Object?>{
          'name': 'Prueba',
          'phone': '3410000000',
          'sync_uid': 'action-test',
        };
        final id = await link.createCustomer(1, customer);
        await store.deleteLocal(1);
        expect(await store.list(), isEmpty);
        expect((await db.query('customers')).single['id'], id);
        await expectLater(link.createCustomer(1, customer), throwsStateError);
        await expectLater(
          store.editContact(1, 'Cambio', '3411234567', null),
          throwsStateError,
        );
      },
    );
    test('v35 to v36 preserves previous link and unread state', () async {
      final store = WebInquiryStore(db);
      await store.cachePage([source(1)]);
      final id = await WebInquiryCustomerLink(db)
          .createCustomer(1, {'name': 'Prueba', 'sync_uid': 'migration-test'});
      await store.markRead(1);
      await db.execute('DROP TABLE order_public_profile_outbox');
      await db.execute('DROP TABLE order_public_outbox');
      await db.execute('DROP TABLE order_public_tracking');
      await db.execute('DROP TABLE web_inquiry_local');
      await db.setVersion(35);
      await db.close();
      db = await openWorkshopForTesting(databasePath: path);
      expect(await db.getVersion(), 40);
      final row = (await WebInquiryStore(db).list()).single;
      expect(row['cliente_id'], id);
      expect(row['leida_en'], isNotNull);
    });
  });
  testWidgets('inbox trash confirms without opening the inquiry', (
    tester,
  ) async {
    largeScreen(tester);
    final changes = ValueNotifier(0);
    final rows = [uiRow(1)];
    var deleted = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: V370WebInbox(
            english: false,
            changes: changes,
            load: () async => List.of(rows),
            deleteInquiry: (id) async {
              deleted = id;
              rows.clear();
              changes.value++;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Eliminar consulta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(deleted, 0);
    await tester.tap(find.byTooltip('Eliminar consulta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar'));
    await tester.pumpAndSettle();
    expect(deleted, 1);
    expect(find.byType(V370WebInquiryDetail), findsNothing);
    expect(find.text('Prueba 1'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    changes.dispose();
  });
  testWidgets('detail edits contacts and confirms deletion', (tester) async {
    largeScreen(tester);
    String? name;
    int? deleted;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (_) => V370WebInquiryDetail(
                    row: uiRow(1),
                    english: false,
                    setRead: (_, _) async {},
                    editContact: (_, n, p, e) async {
                      name = n;
                    },
                    deleteInquiry: (id) async {
                      deleted = id;
                    },
                  ),
                ),
              ),
              child: const Text('Abrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Editar datos'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Corregido');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(name, 'Corregido');
    expect(find.text('Corregido'), findsNWidgets(2));
    await tester.tap(find.byTooltip('Eliminar consulta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eliminar'));
    await tester.pumpAndSettle();
    expect(deleted, 1);
    expect(find.text('Abrir'), findsOneWidget);
  });
}

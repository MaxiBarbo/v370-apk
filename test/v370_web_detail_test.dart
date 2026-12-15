import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;
import 'package:v370_apk/v370_web_inbox.dart';
import 'package:v370_apk/v370_web_inquiry_detail.dart';
import 'package:v370_apk/v370_web_inquiry_store.dart';

Map<String, Object?> inquiry(int id, {bool read = false}) => {
  'server_id': id,
  'referencia': 'ref-$id',
  'marca': 'Motorola',
  'modelo': 'g10',
  'modelo_desconocido': false,
  'sintomas': ['No carga', 'Diagnóstico'],
  'descripcion': '  Texto original  ',
  'nombre': 'Cliente $id',
  'telefono': '3410000000',
  'correo': 'prueba@example.com',
  'origen': 'web',
  'fecha_recepcion': '2026-12-02T19:28:00Z',
  'leida_en': read ? '2026-12-02T19:30:00Z' : null,
};

void largeScreen(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(800, 1600);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  testWidgets(
    'whole card opens detail, marks read once and returns to shared inbox',
    (tester) async {
      largeScreen(tester);
      final changes = ValueNotifier(0);
      final rows = [inquiry(2), inquiry(1)];
      final calls = <(int, bool)>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: V370WebInbox(
              english: false,
              load: () async =>
                  rows.map((r) => Map<String, Object?>.from(r)).toList(),
              changes: changes,
              refreshRemote: () async {},
              setRead: (id, read) async {
                calls.add((id, read));
                rows.singleWhere((r) => r['server_id'] == id)['leida_en'] = read
                    ? '2026-12-03T00:00:00Z'
                    : null;
                changes.value++;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('2 sin leer'), findsOneWidget);
      expect(calls, isEmpty);
      await tester.tap(find.text('Cliente 2'));
      await tester.pumpAndSettle();
      expect(find.byType(V370WebInquiryDetail), findsOneWidget);
      expect(find.text('Detalle de consulta'), findsOneWidget);
      expect(find.text('Datos de contacto'), findsOneWidget);
      expect(find.text('3410000000'), findsOneWidget);
      expect(find.text('prueba@example.com'), findsOneWidget);
      expect(find.text('  Texto original  '), findsOneWidget);
      expect(find.text('Consulta leída'), findsOneWidget);
      expect(calls, [(2, true)]);
      Navigator.of(tester.element(find.byType(V370WebInquiryDetail))).pop();
      await tester.pumpAndSettle();
      expect(find.text('1 sin leer'), findsOneWidget);
      await tester.tap(find.text('No leídas'));
      await tester.pumpAndSettle();
      expect(find.text('Cliente 2'), findsNothing);
      expect(find.text('Cliente 1'), findsOneWidget);
      await tester.tap(find.text('Todas'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cliente 2'));
      await tester.pumpAndSettle();
      expect(calls, [(2, true)]);
      await tester.pumpWidget(const SizedBox());
      changes.dispose();
    },
  );

  testWidgets('mark unread stays unread until detail is opened again', (
    tester,
  ) async {
    largeScreen(tester);
    final calls = <(int, bool)>[];
    await tester.pumpWidget(
      MaterialApp(
        home: V370WebInquiryDetail(
          row: inquiry(1, read: true),
          english: false,
          setRead: (id, read) async {
            calls.add((id, read));
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(calls, isEmpty);
    await tester.tap(find.text('Marcar como no leída'));
    await tester.pumpAndSettle();
    expect(calls, [(1, false)]);
    expect(find.text('Consulta sin leer'), findsOneWidget);
    await tester.tap(find.text('Marcar como leída'));
    await tester.pumpAndSettle();
    expect(calls, [(1, false), (1, true)]);
  });

  testWidgets('failed local write does not pretend the inquiry was read', (
    tester,
  ) async {
    largeScreen(tester);
    var fail = true;
    await tester.pumpWidget(
      MaterialApp(
        home: V370WebInquiryDetail(
          row: inquiry(1),
          english: false,
          setRead: (_, _) async {
            if (fail) throw StateError('test');
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Consulta sin leer'), findsOneWidget);
    expect(
      find.text('No se pudo guardar el estado. Reintentá.'),
      findsOneWidget,
    );
    fail = false;
    await tester.tap(find.text('Marcar como leída'));
    await tester.pumpAndSettle();
    expect(find.text('Consulta leída'), findsOneWidget);
  });

  testWidgets(
    'English detail respects unknown model and missing optional fields',
    (tester) async {
      largeScreen(tester);
      final row = {
        ...inquiry(1, read: true),
        'modelo_desconocido': true,
        'modelo': null,
        'correo': null,
        'descripcion': null,
      };
      await tester.pumpWidget(
        MaterialApp(
          home: V370WebInquiryDetail(
            row: row,
            english: true,
            setRead: (_, _) async {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Inquiry details'), findsOneWidget);
      expect(find.text('Unknown model'), findsOneWidget);
      expect(find.text('Not charging'), findsOneWidget);
      expect(find.text('Not provided'), findsNWidgets(2));
      expect(find.text('Read inquiry'), findsOneWidget);
    },
  );

  test('local read and unread persist across retries and reopen', () async {
    ffi.sqfliteFfiInit();
    final factory = ffi.databaseFactoryFfi;
    final dir = await Directory.systemTemp.createTemp('v370_read_');
    final path = '${dir.path}/web.db';
    Database? db;
    final first = {...inquiry(1), 'id': 1};
    final second = {...inquiry(2), 'id': 2};
    try {
      db = await factory.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (d, _) => WebInquiryStore.create(d),
        ),
      );
      var store = WebInquiryStore(db);
      await store.cachePage([first, second]);
      expect(await store.unreadCount(), 2);
      await store.markRead(1);
      expect(await store.unreadCount(), 1);
      final stamp = (await store.list()).last['leida_en'];
      await store.markRead(1);
      expect((await store.list()).last['leida_en'], stamp);
      await store.markUnread(1);
      await store.markRead(2);
      expect(await store.cachePage([first, second]), 0);
      await db.close();
      db = await factory.openDatabase(path);
      store = WebInquiryStore(db);
      final rows = await store.list();
      expect(rows.first['leida_en'], isNotNull);
      expect(rows.last['leida_en'], isNull);
      expect(await store.unreadCount(), 1);
      expect(await store.cursor(), 2);
    } finally {
      if (db?.isOpen ?? false) await db!.close();
      await dir.delete(recursive: true);
    }
  });
}

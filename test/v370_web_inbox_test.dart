import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:v370_apk/v370_web_inbox.dart';

Map<String, Object?> inquiry(int id, {bool read = false}) => {
  'server_id': id,
  'marca': 'Samsung',
  'modelo': 'S22',
  'modelo_desconocido': false,
  'sintomas': ['No carga', 'Diagnóstico'],
  'descripcion': 'Texto original',
  'nombre': 'Prueba $id',
  'telefono': '3410000000',
  'correo': 'prueba@example.com',
  'fecha_recepcion': '2026-12-02T19:28:00Z',
  'leida_en': read ? '2026-12-02T19:30:00Z' : null,
};

Widget subject(
  Future<List<Map<String, Object?>>> Function() load,
  ValueNotifier<int> changes, {
  bool english = false,
}) => MaterialApp(
  home: Scaffold(
    body: V370WebInbox(
      english: english,
      load: load,
      changes: changes,
      refreshRemote: () async {},
    ),
  ),
);

void main() {
  testWidgets('shows original data without exposing contact fields in list', (
    tester,
  ) async {
    final changes = ValueNotifier(0);
    await tester.pumpWidget(subject(() async => [inquiry(1)], changes));
    await tester.pumpAndSettle();
    expect(find.text('1 sin leer'), findsOneWidget);
    expect(find.text('Prueba 1'), findsOneWidget);
    expect(find.text('Samsung · S22'), findsOneWidget);
    expect(find.text('No carga · Diagnóstico'), findsOneWidget);
    expect(find.text('Texto original'), findsOneWidget);
    expect(find.text('3410000000'), findsNothing);
    expect(find.text('prueba@example.com'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    changes.dispose();
  });

  testWidgets('empty cache shows empty state', (tester) async {
    final changes = ValueNotifier(0);
    await tester.pumpWidget(subject(() async => [], changes));
    await tester.pumpAndSettle();
    expect(find.text('Todavía no hay consultas web.'), findsOneWidget);
    expect(find.text('0 sin leer'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    changes.dispose();
  });

  testWidgets('new local records refresh list without marking read', (
    tester,
  ) async {
    final changes = ValueNotifier(0);
    var rows = [inquiry(1)];
    await tester.pumpWidget(subject(() async => rows, changes));
    await tester.pumpAndSettle();
    rows = [inquiry(2), inquiry(1)];
    changes.value++;
    await tester.pumpAndSettle();
    expect(find.text('2 sin leer'), findsOneWidget);
    expect(find.text('Prueba 2'), findsOneWidget);
    expect(find.text('Prueba 1'), findsOneWidget);
    expect(rows.every((row) => row['leida_en'] == null), isTrue);
    await tester.pumpWidget(const SizedBox());
    changes.dispose();
  });

  testWidgets('local error retains cached cards and English labels', (
    tester,
  ) async {
    final changes = ValueNotifier(0);
    var fail = false;
    await tester.pumpWidget(
      subject(
        () async {
          if (fail) throw StateError('test');
          return [inquiry(1, read: true)];
        },
        changes,
        english: true,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('0 unread'), findsOneWidget);
    expect(find.text('Not charging · Diagnosis'), findsOneWidget);
    fail = true;
    changes.value++;
    await tester.pumpAndSettle();
    expect(find.text('Prueba 1'), findsOneWidget);
    expect(
      find.text('Could not refresh the local inbox. Try again.'),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());
    changes.dispose();
  });

  testWidgets('unread filter keeps read records in All', (tester) async {
    final changes = ValueNotifier(0);
    await tester.pumpWidget(
      subject(() async => [inquiry(2), inquiry(1, read: true)], changes),
    );
    await tester.pumpAndSettle();
    expect(find.text('Prueba 1'), findsOneWidget);
    await tester.tap(find.text('No leídas'));
    await tester.pumpAndSettle();
    expect(find.text('Prueba 2'), findsOneWidget);
    expect(find.text('Prueba 1'), findsNothing);
    await tester.tap(find.text('Todas'));
    await tester.pumpAndSettle();
    expect(find.text('Prueba 1'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    changes.dispose();
  });
}

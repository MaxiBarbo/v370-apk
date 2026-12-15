import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:v370_apk/v370_web_inbox.dart';

Map<String, Object?> row({
  bool read = false,
  String name = 'Cliente de prueba',
}) => {
  'server_id': 1,
  'marca': 'Motorola',
  'modelo': 'g10',
  'modelo_desconocido': false,
  'sintomas': ['No carga'],
  'descripcion': 'Consulta original',
  'nombre': name,
  'fecha_recepcion': '2026-12-02T19:28:00Z',
  'leida_en': read ? '2026-12-02T19:30:00Z' : null,
};

Widget subject(
  Map<String, Object?> data, {
  required VoidCallback onTap,
  required VoidCallback onDelete,
  bool english = false,
  Brightness brightness = Brightness.dark,
}) => MaterialApp(
  theme: ThemeData(brightness: brightness),
  home: Scaffold(
    body: Align(
      alignment: Alignment.topCenter,
      child: SizedBox(
        width: 320,
        child: V370WebInquiryCard(
          row: data,
          english: english,
          onTap: onTap,
          onDelete: onDelete,
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('delete is in header and card tap is independent', (
    tester,
  ) async {
    var opened = 0;
    var deleted = 0;
    await tester.pumpWidget(
      subject(row(), onTap: () => opened++, onDelete: () => deleted++),
    );
    final trash = find.byTooltip('Eliminar consulta');
    final divider = find.byType(Divider);
    expect(trash, findsOneWidget);
    expect(find.byIcon(Icons.chevron_right), findsNothing);
    expect(
      tester.getBottomRight(trash).dy,
      lessThan(tester.getCenter(divider).dy),
    );
    expect(
      tester.getCenter(trash).dx,
      greaterThan(tester.getCenter(find.text('Consulta web')).dx),
    );
    expect(tester.getSize(trash).width, greaterThanOrEqualTo(48));
    expect(tester.getSize(trash).height, greaterThanOrEqualTo(48));
    await tester.tap(trash);
    await tester.pumpAndSettle();
    expect(deleted, 1);
    expect(opened, 0);
    await tester.tap(find.text('Consulta original'));
    await tester.pumpAndSettle();
    expect(opened, 1);
    expect(deleted, 1);
  });
  testWidgets('read dot is conditional; no unused footer', (tester) async {
    final semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(subject(row(), onTap: () {}, onDelete: () {}));
      expect(find.byKey(const ValueKey('v370-web-unread-dot')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'\bSin leer\b')), findsOneWidget);
      await tester.pumpWidget(
        subject(row(read: true), onTap: () {}, onDelete: () {}),
      );
      expect(find.byKey(const ValueKey('v370-web-unread-dot')), findsNothing);
      expect(find.bySemanticsLabel(RegExp(r'\bSin leer\b')), findsNothing);
      expect(find.byTooltip('Eliminar consulta'), findsOneWidget);
      final bottom = tester.getBottomRight(find.byType(Card)).dy;
      final textBottom = tester
          .getBottomRight(find.text('Consulta original'))
          .dy;
      expect(bottom - textBottom, lessThanOrEqualTo(20));
    } finally {
      semantics.dispose();
    }
  });
  testWidgets('long names fit narrow card in light theme and English', (
    tester,
  ) async {
    await tester.pumpWidget(
      subject(
        row(
          name: 'A very long customer name that should wrap without covering the delete action',
        ),
        onTap: () {},
        onDelete: () {},
        english: true,
        brightness: Brightness.light,
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.byTooltip('Delete inquiry'), findsOneWidget);
    expect(find.text('Web inquiry'), findsOneWidget);
    expect(find.text('Not charging'), findsOneWidget);
  });
}

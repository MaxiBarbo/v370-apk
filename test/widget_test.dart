import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:v370_apk/main.dart';

void main() {
  testWidgets('AUD-003: navegación principal por barra inferior', (
    tester,
  ) async {
    await tester.pumpWidget(const V370App());
    // Avances acotados: la interfaz puede contener animaciones permanentes.
    await tester.pump(const Duration(milliseconds: 300));

    const secciones = ['Inicio', 'Órdenes', 'Clientes', 'Gestión'];
    for (var i = 0; i < secciones.length; i++) {
      final barra = find.byType(NavigationBar).last;
      expect(barra, findsOneWidget);
      expect(tester.widget<NavigationBar>(barra).selectedIndex, i);

      if (i == secciones.length - 1) break;
      final destino = find.descendant(
        of: barra,
        matching: find.widgetWithText(NavigationDestination, secciones[i + 1]),
      );
      expect(destino, findsOneWidget);
      await tester.tap(destino);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
    }

    // Se verifica que el menú Gestión ofrece los accesos acordados.
    for (final acceso in [
      'Presupuestos',
      'Ingresos',
      'Inventario',
      'Proveedores',
      'Indicadores',
      'Guía de uso',
    ]) {
      final entry = find.text(acceso);
      if (entry.evaluate().isEmpty || entry.hitTestable().evaluate().isEmpty) {
        await tester.scrollUntilVisible(
          entry,
          150,
          scrollable: find.byType(Scrollable).last,
        );
        await tester.pump(const Duration(milliseconds: 350));
      }
      expect(entry.hitTestable(), findsWidgets);
    }
  });
}

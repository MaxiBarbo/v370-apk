import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:v370_apk/v370_web_bell_badge.dart';

void main() {
  Widget subject(int unread) => MaterialApp(
    home: Scaffold(
      body: V370WebBellBadge(
        unread: unread,
        child: const Icon(Icons.notifications_none),
      ),
    ),
  );

  testWidgets('zero preserves the bell without a badge', (tester) async {
    await tester.pumpWidget(subject(0));
    expect(find.byIcon(Icons.notifications_none), findsOneWidget);
    expect(find.text('0'), findsNothing);
  });

  testWidgets('new unread count updates without replacing the bell', (
    tester,
  ) async {
    await tester.pumpWidget(subject(1));
    expect(find.text('1'), findsOneWidget);
    await tester.pumpWidget(subject(2));
    expect(find.text('1'), findsNothing);
    expect(find.text('2'), findsOneWidget);
    await tester.pumpWidget(subject(0));
    expect(find.text('2'), findsNothing);
    expect(find.byIcon(Icons.notifications_none), findsOneWidget);
  });

  testWidgets('large counts are capped visually', (tester) async {
    await tester.pumpWidget(subject(120));
    expect(find.text('99+'), findsOneWidget);
    expect(find.text('120'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

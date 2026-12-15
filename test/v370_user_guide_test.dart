import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:v370_apk/v370_user_guide.dart';
import 'package:v370_apk/v370_user_guide_content.dart';

Widget app(String lang) => MaterialApp(
  locale: Locale(lang),
  supportedLocales: const [Locale('es'), Locale('en')],
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  home: const V370UserGuidePage(),
);
void main() {
  test('guide is bilingual and complete', () {
    expect(guideCategories.length, 14);
    final topics = guideCategories.expand((c) => c.topics).toList();
    expect(topics.length, 91);
    expect(topics.where((t) => t.hasDetail).length, 41);
    for (final t in topics) {
      expect(
        t.es.isNotEmpty &&
            t.en.isNotEmpty &&
            t.summaryEs.isNotEmpty &&
            t.summaryEn.isNotEmpty,
        isTrue,
      );
      expect(t.detailEs.isEmpty, t.detailEn.isEmpty);
    }
  });
  testWidgets('search without accents opens detailed explanation and returns', (
    tester,
  ) async {
    await tester.pumpWidget(app('es'));
    await tester.enterText(find.byType(TextField), 'finalizacion prevista');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Finalización prevista').first);
    await tester.pumpAndSettle();
    expect(find.text('Cómo funciona'), findsOneWidget);
    final back = find.byType(BackButton);
    expect(back, findsOneWidget);
    await tester.tap(back);
    await tester.pumpAndSettle();
    expect(find.text('Finalización prevista'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller?.text,
      'finalizacion prevista',
    );
  });
  testWidgets('English search and empty results', (tester) async {
    await tester.pumpWidget(app('en'));
    expect(find.text('User guide'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'zzzznotfound');
    await tester.pumpAndSettle();
    expect(find.text('No topics found.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'agreed total');
    await tester.pumpAndSettle();
    expect(find.text('Agreed total'), findsWidgets);
  });
}

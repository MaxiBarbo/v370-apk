import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:v370_apk/v370_public_tracking_panel.dart';

const code = '7K9M-4X2R-8H6T-P3W5-C6N2';

Widget app({
  required Future<String?> Function() load,
  Future<String?> Function(String)? short,
  Future<void> Function(String)? copy,
  Future<bool> Function(Uri)? draft,
}) => MaterialApp(
  home: Scaffold(
    body: V370PublicTrackingPanel(
      loadCode: load,
      loadShortCode: short ?? (_) async => 'K7M4XP',
      copyCode: copy,
      openDraft: draft,
    ),
  ),
);

void main() {
  testWidgets('confirmed short code can be copied; original is hidden', (
    tester,
  ) async {
    String? copied;
    await tester.pumpWidget(
      app(
        load: () async => code,
        short: (_) async => 'K7M4XP',
        copy: (v) async {
          copied = v;
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('public_tracking_short_code')),
      findsOneWidget,
    );
    expect(find.text(code), findsNothing);
    await tester.tap(find.text('Copy'));
    await tester.pumpAndSettle();
    expect(copied, 'K7M4XP');
  });
  testWidgets('unconfirmed short code is not shareable and can retry', (
    tester,
  ) async {
    var attempts = 0;
    await tester.pumpWidget(
      app(
        load: () async => code,
        short: (_) async => ++attempts == 1 ? null : 'K7M4XP',
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('public_tracking_short_code')),
      findsNothing,
    );
    expect(find.text(code), findsNothing);
    expect(find.byKey(const ValueKey('public_tracking_copy')), findsNothing);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('public_tracking_short_code')),
      findsOneWidget,
    );
  });

  testWidgets('shows only short code; copy only on tap', (tester) async {
    String? copied;
    await tester.pumpWidget(
      app(
        load: () async => code,
        copy: (value) async {
          copied = value;
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('public_tracking_short_code')),
      findsOneWidget,
    );
    expect(find.text('Check status at v370.pages.dev.'), findsOneWidget);
    expect(copied, isNull);
    await tester.tap(find.byKey(const ValueKey('public_tracking_copy')));
    await tester.pumpAndSettle();
    expect(copied, 'K7M4XP');
    expect(find.text('Code copied.'), findsOneWidget);
  });
  testWidgets('share requires confirmation and opens draft only', (
    tester,
  ) async {
    Uri? opened;
    await tester.pumpWidget(
      app(
        load: () async => code,
        draft: (uri) async {
          opened = uri;
          return true;
        },
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('public_tracking_share')));
    await tester.pumpAndSettle();
    expect(opened, isNull);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(opened, isNull);
    await tester.tap(find.byKey(const ValueKey('public_tracking_share')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open WhatsApp'));
    await tester.pumpAndSettle();
    expect(opened?.host, 'wa.me');
    expect(opened?.queryParameters['text'], contains('K7M4XP'));
    expect(
      opened?.queryParameters['text'],
      contains('https://v370.pages.dev/'),
    );
  });
  testWidgets(
    'invalid or missing code cannot be shared; retry loads real code',
    (tester) async {
      var calls = 0;
      await tester.pumpWidget(
        app(load: () async => ++calls == 1 ? 'A-001' : code),
      );
      await tester.pumpAndSettle();
      expect(find.text('Code unavailable.'), findsOneWidget);
      expect(find.byKey(const ValueKey('public_tracking_copy')), findsNothing);
      expect(find.byKey(const ValueKey('public_tracking_share')), findsNothing);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('public_tracking_short_code')),
        findsOneWidget,
      );
    },
  );

  testWidgets('tracking code inside a collapsed order accordion', (
    tester,
  ) async {
    String? copied;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: 340,
              child: ListView(
                children: [
                  const ExpansionTile(
                    title: Text('Customer'),
                    children: [Text('Customer details')],
                  ),
                  const ExpansionTile(
                    title: Text('Device'),
                    children: [Text('Device details')],
                  ),
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: Theme(
                      data: ThemeData.dark().copyWith(
                        dividerColor: Colors.transparent,
                      ),
                      child: ExpansionTile(
                        key: const PageStorageKey<String>(
                          'order_accordion_A-003_tracking',
                        ),
                        title: const Text('Web tracking'),
                        childrenPadding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                        children: [
                          V370PublicTrackingPanel(
                            key: const ValueKey('tracking_A-003'),
                            loadCode: () async => code,
                            loadShortCode: (_) async => 'K7M4XP',
                            copyCode: (value) async {
                              copied = value;
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    final header = find.text('Web tracking');
    final codeFinder = find.byKey(const ValueKey('public_tracking_short_code'));
    expect(codeFinder, findsNothing);
    for (var i = 0; i < 3; i++) {
      await tester.ensureVisible(header);
      await tester.tap(header);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(codeFinder, findsOneWidget);
      expect(tester.widget<Text>(codeFinder).data, 'K7M4XP');
      expect(find.byType(EditableText), findsNothing);
      final copy = find.byKey(const ValueKey('public_tracking_copy'));
      await tester.ensureVisible(copy);
      await tester.tap(copy);
      await tester.pumpAndSettle();
      expect(copied, 'K7M4XP');
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(header);
      await tester.tap(header);
      await tester.pumpAndSettle();
      expect(codeFinder, findsNothing);
      expect(tester.takeException(), isNull);
      copied = null;
    }
  });
}

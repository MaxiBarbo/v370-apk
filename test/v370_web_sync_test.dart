import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;
import 'package:v370_apk/v370_web_inquiry_store.dart';
import 'package:v370_apk/v370_web_sync.dart';
import 'package:v370_apk/workshop_sample.dart';

import 'v370_web_inquiry_store_test.dart' show inquiry;

({int status, String body}) page(
  List<Map<String, Object?>> items,
  int cursor, {
  bool more = false,
}) => (
  status: 200,
  body: jsonEncode({
    'ok': true,
    'consultas': items,
    'siguiente_desde_id': cursor,
    'hay_mas': more,
  }),
);

void main() {
  late Directory dir;
  late Database db;
  late WebInquiryStore store;
  final token = List.filled(64, 'a').join();
  setUpAll(() {
    ffi.sqfliteFfiInit();
    databaseFactory = ffi.databaseFactoryFfi;
  });
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('v370_sync_');
    db = await openWorkshopForTesting(databasePath: '${dir.path}/sync.db');
    store = WebInquiryStore(db);
  });
  tearDown(() async {
    await db.close();
    await dir.delete(recursive: true);
  });

  test('pages advance persisted cursor, repeat does not duplicate or reset read status', () async {
    final requested = <int>[];
    final sync = WebInquirySync(
      readToken: () async => token,
      openStore: () async => store,
      transport: (key, cursor, limit) async {
        expect(key, token);
        expect(limit, 50);
        requested.add(cursor);
        return switch (cursor) {
          0 => page([inquiry(1)], 1, more: true),
          1 => page([inquiry(3)], 3),
          _ => page([], cursor),
        };
      },
    );
    final first = await sync.run(active: () => true);
    expect(first.status, WebSyncStatus.ready);
    expect(first.inserted, 2);
    expect(first.cursor, 3);
    expect(first.unread, 2);
    await store.markRead(1);
    final again = await sync.run(active: () => true, previous: first);
    expect(again.inserted, 0);
    expect(again.unread, 1);
    expect(requested, [0, 1, 3]);
    expect(await db.query('customers'), isEmpty);
    expect(await db.query('work_orders'), isEmpty);
  });

  test(
    'offline after first page preserves cache; retry resumes from committed ID',
    () async {
      var offline = true;
      final sync = WebInquirySync(
        readToken: () async => token,
        openStore: () async => store,
        transport: (_, cursor, _) async {
          if (cursor == 0) return page([inquiry(1)], 1, more: true);
          if (offline) throw const SocketException('offline');
          return page([inquiry(4)], 4);
        },
      );
      final first = await sync.run(active: () => true);
      expect(first.status, WebSyncStatus.unavailable);
      expect(first.cursor, 1);
      expect(first.unread, 1);
      offline = false;
      final second = await sync.run(active: () => true, previous: first);
      expect(second.status, WebSyncStatus.ready);
      expect(second.cursor, 4);
      expect(second.inserted, 1);
      expect(second.unread, 2);
    },
  );

  test('wrong cursor or descending page cannot write', () async {
    for (final reply in [
      page([inquiry(2)], 8),
      page([inquiry(2), inquiry(1)], 1),
      page([], 0, more: true),
    ]) {
      final sync = WebInquirySync(
        readToken: () async => token,
        openStore: () async => store,
        transport: (_, _, _) async => reply,
      );
      expect(
        (await sync.run(active: () => true)).status,
        WebSyncStatus.unavailable,
      );
      expect(await store.cursor(), 0);
    }
  });

  test('missing and unauthorized credentials do not write', () async {
    var calls = 0;
    String? key;
    final sync = WebInquirySync(
      readToken: () async => key,
      openStore: () async => store,
      transport: (_, _, _) async {
        calls++;
        return (status: 401, body: '');
      },
    );
    expect(
      (await sync.run(active: () => true)).status,
      WebSyncStatus.notConfigured,
    );
    expect(calls, 0);
    key = token;
    expect(
      (await sync.run(active: () => true)).status,
      WebSyncStatus.unauthorized,
    );
    expect(calls, 1);
    expect(await store.cursor(), 0);
  });

  test(
    'pause or changed credential during network request discards pending page',
    () async {
      var active = true;
      final paused = WebInquirySync(
        readToken: () async => token,
        openStore: () async => store,
        transport: (_, _, _) async {
          active = false;
          return page([inquiry(1)], 1);
        },
      );
      expect(
        (await paused.run(active: () => active)).status,
        WebSyncStatus.paused,
      );
      expect(await store.cursor(), 0);
      String? key = token;
      final changed = WebInquirySync(
        readToken: () async => key,
        openStore: () async => store,
        transport: (_, _, _) async {
          key = null;
          return page([inquiry(1)], 1);
        },
      );
      expect(
        (await changed.run(active: () => true)).status,
        WebSyncStatus.paused,
      );
      expect(await store.cursor(), 0);
    },
  );
}

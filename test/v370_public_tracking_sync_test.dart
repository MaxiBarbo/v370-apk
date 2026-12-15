import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;
import 'package:v370_apk/v370_public_tracking.dart';
import 'package:v370_apk/v370_public_tracking_outbox.dart';
import 'package:v370_apk/v370_public_tracking_sync.dart';
import 'package:v370_apk/workshop_sample.dart';

void main() {
  late Directory dir;
  late String path;
  late Database db;
  late V370TrackingOutbox outbox;
  late String code;
  final token = List.filled(64, 'a').join();
  setUpAll(() {
    ffi.sqfliteFfiInit();
    databaseFactory = ffi.databaseFactoryFfi;
  });
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('v370_outbox_');
    path = '${dir.path}${Platform.pathSeparator}test.db';
    db = await openWorkshopForTesting(databasePath: path);
    await db.insert('customers', {'id': 1, 'name': 'Prueba'});
    await db.insert('devices', {'id': 1, 'customer_id': 1, 'model': 'Prueba'});
    await db.insert('work_orders', {
      'id': 1,
      'device_id': 1,
      'code': 'A-001',
      'issue': 'Prueba',
      'status': 'Pendiente',
    });
    code = await db.transaction(
      (txn) => V370PublicTracking.ensureForOrder(txn, 1),
    );
    outbox = V370TrackingOutbox(db);
  });
  tearDown(() async {
    if (db.isOpen) {
      await db.close();
    }
    await dir.delete(recursive: true);
  });
  Future<void> state(String value) async {
    await db.update(
      'work_orders',
      {'status': value},
      where: 'id = ?',
      whereArgs: [1],
    );
  }

  TrackingPublisher publisher(
    TrackingTransport transport, {
    bool enabled = true,
    String? credential,
  }) => TrackingPublisher(
    openOutbox: () async => outbox,
    readToken: () async => credential ?? token,
    enabled: () => enabled,
    transport: transport,
  );
  Future<({int status, String body})> success(
    String _,
    TrackingPublication item,
  ) async =>
      (status: 200, body: jsonEncode({'ok': true, 'revision': item.revision}));

  test(
    'v37 upgrade retains existing code and prepares current status',
    () async {
      await db.execute('DROP TABLE order_public_profile_outbox');
      await db.execute('DROP TABLE order_public_outbox');
      await db.setVersion(37);
      await db.close();
      db = await openWorkshopForTesting(databasePath: path);
      outbox = V370TrackingOutbox(db);
      expect(await db.getVersion(), 40);
      final item = (await outbox.pending()).single;
      expect(item.code, code);
      expect(item.state, 'Pendiente');
      expect(item.revision, 1);
      expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    },
  );

  test('capture latest state, unchanged status does not increment; persisted on reopen', () async {
    await outbox.captureLatest();
    final first = (await outbox.pending()).single;
    await outbox.captureLatest();
    expect((await outbox.pending()).single.revision, first.revision);
    await state('Entregar');
    await outbox.captureLatest();
    await db.close();
    db = await openWorkshopForTesting(databasePath: path);
    outbox = V370TrackingOutbox(db);
    final next = (await outbox.pending()).single;
    expect(next.toJson(), {
      'codigo': code,
      'estado': 'Listo para retirar',
      'revision': 2,
    });
    await outbox.acknowledge(first);
    expect((await outbox.pending()).single.revision, 2);
  });

  test(
    'disabled gate captures without reading credentials or making requests',
    () async {
      final p = TrackingPublisher(
        openOutbox: () async => outbox,
        readToken: () async => throw StateError('not allowed'),
        enabled: () => false,
        transport: (_, _) async => throw StateError('not allowed'),
      );
      expect(V370PublicTrackingSync.publicationEnabled, isTrue);
      expect(await p.run(active: () => true), TrackingSyncResult.disabled);
      expect((await outbox.pending()).single.state, 'Pendiente');
    },
  );

  test('offline or incorrect acknowledgement preserves pending revision; valid retry clears it', () async {
    final offline = publisher(
      (_, _) async => throw const SocketException('offline'),
    );
    expect(
      await offline.run(active: () => true),
      TrackingSyncResult.unavailable,
    );
    final initial = (await outbox.pending()).single.toJson();
    final wrong = publisher(
      (_, _) async => (status: 200, body: '{"ok":true,"revision":99}'),
    );
    expect(await wrong.run(active: () => true), TrackingSyncResult.unavailable);
    expect((await outbox.pending()).single.toJson(), initial);
    final received = <Map<String, Object?>>[];
    final p = publisher((t, item) async {
      expect(t, token);
      received.add(item.toJson());
      return success(t, item);
    });
    expect(await p.run(active: () => true), TrackingSyncResult.ready);
    expect(received.single, initial);
    expect(await outbox.pending(), isEmpty);
    expect(await p.run(active: () => true), TrackingSyncResult.idle);
  });

  test(
    'server conflict blocks this code rather than guessing revision',
    () async {
      final p = publisher((_, _) async => (status: 409, body: ''));
      expect(await p.run(active: () => true), TrackingSyncResult.conflict);
      expect(await outbox.pending(), isEmpty);
      await state('Reparación');
      await outbox.captureLatest();
      expect(await outbox.pending(), isEmpty);
      expect((await db.query(V370TrackingOutbox.table)).single['conflict'], 1);
    },
  );

  test(
    'deleted order creates durable revocation; old code cannot reactivate',
    () async {
      await outbox.captureLatest();
      await outbox.acknowledge((await outbox.pending()).single);
      await db.delete('work_orders', where: 'id = ?', whereArgs: [1]);
      await outbox.captureLatest();
      final item = (await outbox.pending()).single;
      expect(item.toJson(), {'codigo': code, 'estado': null, 'revision': 2});
      await outbox.acknowledge(item);
      await db.insert('work_orders', {
        'id': 1,
        'device_id': 1,
        'code': 'A-001',
        'issue': 'Prueba',
        'status': 'Pendiente',
      });
      await db.insert(V370PublicTracking.table, {
        'order_id': 1,
        'public_code': code,
      });
      await outbox.captureLatest();
      expect(await outbox.pending(), isEmpty);
      expect((await db.query(V370TrackingOutbox.table)).single['revoked'], 1);
    },
  );

  test(
    'unknown status is not transmitted; recovery to valid state is queued',
    () async {
      await outbox.captureLatest();
      await state('Desconocido');
      await outbox.captureLatest();
      expect(await outbox.pending(), isEmpty);
      await state('Diagnóstico');
      await outbox.captureLatest();
      expect((await outbox.pending()).single.state, 'Diagnóstico');
      expect((await outbox.pending()).single.revision, 3);
    },
  );

  test('invalid credential and 401 leave queue intact', () async {
    final invalid = publisher(
      (_, _) async => throw StateError('not allowed'),
      credential: 'bad',
    );
    expect(
      await invalid.run(active: () => true),
      TrackingSyncResult.notConfigured,
    );
    final p = publisher((_, _) async => (status: 401, body: ''));
    expect(await p.run(active: () => true), TrackingSyncResult.unauthorized);
    expect((await outbox.pending()).single.revision, 1);
  });
  test('live gate without publication credential cannot transmit', () async {
    var sent = 0;
    final p = TrackingPublisher(
      openOutbox: () async => outbox,
      readToken: () async => null,
      enabled: () => V370PublicTrackingSync.publicationEnabled,
      transport: (_, _) async {
        sent++;
        throw StateError('Unexpected publication');
      },
    );
    expect(await p.run(active: () => true), TrackingSyncResult.notConfigured);
    expect(sent, 0);
    expect((await outbox.pending()).single.state, 'Pendiente');
  });
}

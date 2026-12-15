import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;
import 'package:v370_apk/v370_public_tracking.dart';
import 'package:v370_apk/v370_public_tracking_backup.dart';
import 'package:v370_apk/v370_public_tracking_sync.dart';
import 'package:v370_apk/v370_public_tracking_outbox.dart';
import 'package:v370_apk/v370_tracking_profile.dart';
import 'package:v370_apk/workshop_sample.dart';

void main() {
  late Directory dir;
  late Database db;
  late V370ProfileOutbox profiles;
  late V370TrackingOutbox states;
  late String code;
  final token = List.filled(64, 'a').join();
  setUpAll(() {
    ffi.sqfliteFfiInit();
    databaseFactory = ffi.databaseFactoryFfi;
  });
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('v370_profile_');
    db = await openWorkshopForTesting(
      databasePath: '${dir.path}${Platform.pathSeparator}test.db',
    );
    await db.insert('customers', {'id': 1, 'name': 'Isabela Torres'});
    await db.insert('devices', {
      'id': 1,
      'customer_id': 1,
      'brand': 'Apple',
      'model': 'iPhone 15',
    });
    await db.insert('work_orders', {
      'id': 1,
      'device_id': 1,
      'code': 'A-002',
      'issue': 'Privado',
      'status': 'Pendiente',
    });
    code = await db.transaction(
      (txn) => V370PublicTracking.ensureForOrder(txn, 1),
    );
    states = V370TrackingOutbox(db);
    await states.captureLatest();
    await db.transaction(V370ProfileOutbox.migrate);
    profiles = V370ProfileOutbox(db);
  });
  tearDown(() async {
    if (db.isOpen) {
      await db.close();
    }
    await dir.delete(recursive: true);
  });
  Future<void> acknowledgeState() async {
    await states.acknowledge((await states.pending()).single);
  }

  V370ProfilePublisher publisher(
    ProfileTransport send, {
    bool enabled = true,
    String? credential,
  }) => V370ProfilePublisher(
    outbox: profiles,
    enabled: () => enabled,
    readToken: () async => credential ?? token,
    transport: send,
  );
  Future<({int status, String body})> ok(
    String _,
    V370ProfilePublication item,
  ) async =>
      (status: 200, body: jsonEncode({'ok': true, 'revision': item.revision}));

  test(
    'minimal real schema projection; first name only and exact API keys',
    () async {
      await profiles.captureLatest();
      expect(await profiles.pending(), isEmpty);
      await acknowledgeState();
      final p = (await profiles.pending()).single;
      expect(p.toJson(), {
        'codigo': code,
        'revision': 1,
        'ficha': {
          'nombre': 'Isabela',
          'orden': 'A-002',
          'marca': 'Apple',
          'modelo': 'iPhone 15',
        },
      });
      expect(jsonEncode(p.toJson()), isNot(contains('Torres')));
      expect(jsonEncode(p.toJson()), isNot(contains('Privado')));
      expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    },
  );
  test(
    'rejects unsupported private or malformed values rather than fabricating',
    () {
      final row = {
        'customer_name': 'Ángela Pérez',
        'order_code': 'A-002',
        'brand': 'Samsung',
        'model': 'Galaxy S22+',
      };
      expect(V370TrackingProfile.project(row)?['nombre'], 'Ángela');
      expect(
        V370TrackingProfile.project({...row, 'model': '123456789012345'}),
        isNull,
      );
      expect(
        V370TrackingProfile.project({...row, 'model': 'https://example.org'}),
        isNull,
      );
      expect(V370TrackingProfile.project({...row, 'brand': null}), isNull);
      expect(
        V370TrackingProfile.project({...row, 'order_code': '123'}),
        isNull,
      );
    },
  );
  test('short numeric model is sent from the existing order without changing state', () async {
    await acknowledgeState();
    await db.update('devices', {'model': '18'}, where: 'id=1');
    await profiles.captureLatest();
    final first = (await profiles.pending()).single;
    expect(first.profile, {
      'nombre': 'Isabela',
      'orden': 'A-002',
      'marca': 'Apple',
      'modelo': '18',
    });
    final sent = <V370ProfilePublication>[];
    expect(
      await publisher((credential, item) async {
        sent.add(item);
        return ok(credential, item);
      }).run(active: () => true),
      ProfileSyncResult.ready,
    );
    expect(sent.single.profile?['modelo'], '18');
    expect(await profiles.pending(), isEmpty);
    expect(await states.pending(), isEmpty);
    await db.update('devices', {'model': '19+'}, where: 'id=1');
    await profiles.captureLatest();
    expect((await profiles.pending()).single.profile?['modelo'], '19+');
    final row = {
      'customer_name': 'Isabela Prueba',
      'order_code': 'A-002',
      'brand': 'Nokia',
      'model': '3310',
    };
    expect(V370TrackingProfile.project(row)?['modelo'], '3310');
    for (final model in [
      '123456789012345',
      'https://example.org',
      '1234567',
      '+',
    ]) {
      expect(V370TrackingProfile.project({...row, 'model': model}), isNull);
    }
    expect(V370TrackingProfile.project({...row, 'brand': '123'}), isNull);
  });
  test('independent revision; unchanged does not increment; older acknowledgement is safe', () async {
    await acknowledgeState();
    await profiles.captureLatest();
    final first = (await profiles.pending()).single;
    await profiles.captureLatest();
    expect((await profiles.pending()).single.revision, 1);
    await db.update('devices', {'model': 'iPhone 16'}, where: 'id=1');
    await profiles.captureLatest();
    await profiles.acknowledge(first);
    final next = (await profiles.pending()).single;
    expect(next.revision, 2);
    expect(next.profile?['modelo'], 'iPhone 16');
    expect(await states.pending(), isEmpty);
    await db.close();
    db = await openWorkshopForTesting(
      databasePath: '${dir.path}${Platform.pathSeparator}test.db',
    );
    profiles = V370ProfileOutbox(db);
    expect((await profiles.pending()).single.revision, 2);
  });
  test('invalidated profile produces explicit null clear; restore conflicts block it', () async {
    await acknowledgeState();
    await profiles.captureLatest();
    await profiles.acknowledge((await profiles.pending()).single);
    await db.update('devices', {'brand': null}, where: 'id=1');
    await profiles.captureLatest();
    final clear = (await profiles.pending()).single;
    expect(clear.revision, 2);
    expect(clear.profile, isNull);
    await db.update(V370TrackingOutbox.table, {'conflict': 1});
    expect(await profiles.pending(), isEmpty);
  });
  test(
    'status revocation removes profile cache and never sends it again',
    () async {
      await acknowledgeState();
      await profiles.captureLatest();
      await db.delete('work_orders', where: 'id=1');
      await states.captureLatest();
      await profiles.captureLatest();
      expect(await db.query(V370ProfileOutbox.table), isEmpty);
      expect(await profiles.pending(), isEmpty);
      expect((await states.pending()).single.state, isNull);
    },
  );
  test('gate prevents transport; offline or wrong ack keeps pending; retry confirms', () async {
    await acknowledgeState();
    final disabled = publisher(
      (_, _) async => throw StateError('not allowed'),
      enabled: false,
    );
    expect(await disabled.run(active: () => true), ProfileSyncResult.disabled);
    final offline = publisher(
      (_, _) async => throw const SocketException('offline'),
    );
    expect(
      await offline.run(active: () => true),
      ProfileSyncResult.unavailable,
    );
    expect((await profiles.pending()).single.revision, 1);
    final wrong = publisher(
      (_, _) async => (status: 200, body: '{"ok":true,"revision":99}'),
    );
    expect(await wrong.run(active: () => true), ProfileSyncResult.unavailable);
    expect(
      await publisher(ok).run(active: () => true),
      ProfileSyncResult.ready,
    );
    expect(await profiles.pending(), isEmpty);
  });
  test('401 preserves pending; 409 blocks without guessing revision', () async {
    await acknowledgeState();
    final denied = publisher((_, _) async => (status: 401, body: ''));
    expect(
      await denied.run(active: () => true),
      ProfileSyncResult.unauthorized,
    );
    expect((await profiles.pending()).single.revision, 1);
    final conflict = publisher((_, _) async => (status: 409, body: ''));
    expect(await conflict.run(active: () => true), ProfileSyncResult.conflict);
    expect(await profiles.pending(), isEmpty);
    await db.update('devices', {'model': 'iPhone 16'}, where: 'id=1');
    await profiles.captureLatest();
    expect(await profiles.pending(), isEmpty);
  });
  test(
    'v38 to v39 preserves tracking code and state; profile table is migrated',
    () async {
      await db.execute('DROP TABLE order_public_profile_outbox');
      await db.setVersion(38);
      await db.close();
      db = await openWorkshopForTesting(
        databasePath: '${dir.path}${Platform.pathSeparator}test.db',
      );
      expect(await db.getVersion(), 40);
      expect(
        (await db.query(V370PublicTracking.table)).single['public_code'],
        code,
      );
      expect(
        (await V370TrackingOutbox(db).pending()).single.state,
        'Pendiente',
      );
      await V370ProfileOutbox(db).captureLatest();
      expect((await db.query(V370ProfileOutbox.table)).single['revision'], 1);
      expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    },
  );
  test('full backup preserves independent pending revision and blocks restored profile', () async {
    await acknowledgeState();
    await profiles.captureLatest();
    await profiles.acknowledge((await profiles.pending()).single);
    await db.update('devices', {'model': 'iPhone 16'}, where: 'id=1');
    await profiles.captureLatest();
    final bytes = await exportWorkshopBackupForTesting(db);
    final target = await openWorkshopForTesting(
      databasePath: '${dir.path}${Platform.pathSeparator}restored.db',
    );
    try {
      await importWorkshopBackupForTesting(target, bytes);
      final row = (await target.query(V370ProfileOutbox.table)).single;
      expect(row['public_code'], code);
      expect(row['revision'], 2);
      expect(row['ack_revision'], 1);
      expect(row['conflict'], 1);
      expect(row['ficha_json'], contains('iPhone 16'));
      expect(await V370ProfileOutbox(target).pending(), isEmpty);
      expect(await target.rawQuery('PRAGMA foreign_key_check'), isEmpty);
    } finally {
      await target.close();
    }
  });
  test('invalid profile backup rolls back full import; old backup remains readable', () async {
    await acknowledgeState();
    await profiles.captureLatest();
    final payload = jsonDecode(
      utf8.decode(await exportWorkshopBackupForTesting(db)),
    ) as Map;
    final tracking = payload[V370TrackingBackup.key] as Map;
    final rows = tracking['profiles'] as List;
    (rows.single as Map)['ficha_json'] =
        '{"nombre":"Isabela","telefono":"123"}';
    Uint8List encode() => Uint8List.fromList(utf8.encode(jsonEncode(payload)));
    final target = await openWorkshopForTesting(
      databasePath: '${dir.path}${Platform.pathSeparator}legacy.db',
    );
    try {
      await expectLater(
        importWorkshopBackupForTesting(target, encode()),
        throwsFormatException,
      );
      expect(await target.query('work_orders'), isEmpty);
      tracking.remove('profiles');
      await importWorkshopBackupForTesting(target, encode());
      expect(
        (await target.query(V370PublicTracking.table)).single['public_code'],
        code,
      );
      expect(await V370ProfileOutbox(target).pending(), isEmpty);
    } finally {
      await target.close();
    }
  });
  test(
    'pilot sends only selected order and leaves other profiles pending',
    () async {
      await db.insert('work_orders', {
        'id': 2,
        'device_id': 1,
        'code': 'A-003',
        'issue': 'Test',
        'status': 'Pendiente',
      });
      final other = await db.transaction(
        (txn) => V370PublicTracking.ensureForOrder(txn, 2),
      );
      await states.captureLatest();
      for (final item in await states.pending()) {
        await states.acknowledge(item);
      }
      await profiles.captureLatest();
      expect((await profiles.pending()).length, 2);
      final sent = <String>[];
      final pilot = V370ProfilePublisher(
        outbox: profiles,
        readToken: () async => token,
        enabled: () => true,
        onlyCode: code,
        transport: (credential, item) async {
          sent.add(item.code);
          return ok(credential, item);
        },
      );
      expect(await pilot.run(active: () => true), ProfileSyncResult.ready);
      expect(sent, [code]);
      expect((await profiles.pending()).single.code, other);
      expect(await pilot.run(active: () => true), ProfileSyncResult.idle);
      expect(sent, [code]);
    },
  );
  test(
    'invalid or absent pilot selection never falls back to all orders',
    () async {
      await acknowledgeState();
      await profiles.captureLatest();
      for (final selection in ['', 'INVALID', '2222-2222-2222-2222-2222']) {
        final pilot = V370ProfilePublisher(
          outbox: profiles,
          readToken: () async => token,
          enabled: () => true,
          onlyCode: selection,
          transport: (_, _) async =>
              throw StateError('unexpected transmission'),
        );
        expect(await pilot.run(active: () => true), ProfileSyncResult.idle);
      }
      expect((await profiles.pending()).single.code, code);
    },
  );
  test('order data shares existing publication gate', () {
    expect(
      V370PublicTrackingSync.profilePublicationEnabled,
      V370PublicTrackingSync.publicationEnabled,
    );
  });
  test(
    'automatic publication sends existing order data in the same cycle',
    () async {
      await db.insert('work_orders', {
        'id': 2,
        'device_id': 1,
        'code': 'A-003',
        'issue': 'Test',
        'status': 'Pendiente',
      });
      await db.transaction((txn) => V370PublicTracking.ensureForOrder(txn, 2));
      await states.captureLatest();
      final statusPublisher = TrackingPublisher(
        openOutbox: () async => states,
        readToken: () async => token,
        enabled: () => V370PublicTrackingSync.publicationEnabled,
        transport: (_, item) async => (
          status: 200,
          body: jsonEncode({'ok': true, 'revision': item.revision}),
        ),
      );
      final sent = <V370ProfilePublication>[];
      final profilePublisher = V370ProfilePublisher(
        outbox: profiles,
        readToken: () async => token,
        enabled: () => V370PublicTrackingSync.profilePublicationEnabled,
        transport: (credential, item) async {
          sent.add(item);
          return ok(credential, item);
        },
      );
      expect(
        await statusPublisher.run(active: () => true),
        TrackingSyncResult.ready,
      );
      expect(
        await profilePublisher.run(active: () => true),
        ProfileSyncResult.ready,
      );
      expect(sent.map((x) => x.profile?['orden']).toSet(), {'A-002', 'A-003'});
      expect(
        sent.every(
          (x) =>
              x.profile?['nombre'] == 'Isabela' &&
              x.profile?['marca'] == 'Apple' &&
              x.profile?['modelo'] == 'iPhone 15',
        ),
        isTrue,
      );
      expect((await profiles.summary()).confirmed, 2);
      await db.update('devices', {'model': 'iPhone 16'}, where: 'id=1');
      await db.update('customers', {'name': 'Ana Prueba'}, where: 'id=1');
      expect(
        await statusPublisher.run(active: () => true),
        TrackingSyncResult.idle,
      );
      expect(
        await profilePublisher.run(active: () => true),
        ProfileSyncResult.ready,
      );
      expect(sent.length, 4);
      expect(
        sent
            .skip(2)
            .every(
              (x) =>
                  x.profile?['nombre'] == 'Ana' &&
                  x.profile?['modelo'] == 'iPhone 16',
            ),
        isTrue,
      );
      expect((await profiles.summary()).confirmed, 2);
      expect(
        await profilePublisher.run(active: () => true),
        ProfileSyncResult.idle,
      );
    },
  );
}

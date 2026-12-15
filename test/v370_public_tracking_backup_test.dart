import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;
import 'package:v370_apk/v370_public_tracking.dart';
import 'package:v370_apk/v370_public_tracking_backup.dart';
import 'package:v370_apk/v370_public_tracking_outbox.dart';
import 'package:v370_apk/workshop_sample.dart';

void main() {
  late Directory dir;
  late Database source;
  late Database target;
  late String code;
  setUpAll(() {
    ffi.sqfliteFfiInit();
    databaseFactory = ffi.databaseFactoryFfi;
  });
  Future<void> addOrder(
    Database db, {
    int id = 1,
    String status = 'Pendiente',
  }) async {
    await db.insert('customers', {'id': id, 'name': 'Prueba $id'});
    await db.insert('devices', {
      'id': id,
      'customer_id': id,
      'model': 'Prueba',
    });
    await db.insert('work_orders', {
      'id': id,
      'device_id': id,
      'code': 'A-${id.toString().padLeft(3, '0')}',
      'issue': 'Prueba',
      'status': status,
    });
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('v370_tracking_backup_');
    source = await openWorkshopForTesting(
      databasePath: '${dir.path}${Platform.pathSeparator}source.db',
    );
    target = await openWorkshopForTesting(
      databasePath: '${dir.path}${Platform.pathSeparator}target.db',
    );
    await addOrder(source);
    code = await source.transaction(
      (txn) => V370PublicTracking.ensureForOrder(txn, 1),
    );
    await V370TrackingOutbox(source).captureLatest();
  });
  tearDown(() async {
    if (source.isOpen) await source.close();
    if (target.isOpen) await target.close();
    await dir.delete(recursive: true);
  });
  Future<Map<String, Object?>> snapshot() =>
      source.transaction(V370TrackingBackup.snapshot);
  Future<void> restore(Object? data, Map<int, int> ids) =>
      target.transaction((txn) => V370TrackingBackup.restore(txn, data, ids));
  Future<Map<String, Object?>> outbox(Database db) async => (await db.query(
    V370TrackingOutbox.table,
    where: 'public_code = ?',
    whereArgs: [code],
  )).single;

  test('full backup restores original public code and revisions into another database', () async {
    final first = (await V370TrackingOutbox(source).pending()).single;
    await V370TrackingOutbox(source).acknowledge(first);
    await source.update('work_orders', {
      'status': 'Reparación',
    }, where: 'id = 1');
    final bytes = await exportWorkshopBackupForTesting(source);
    final payload = jsonDecode(utf8.decode(bytes)) as Map;
    expect(payload.containsKey(V370TrackingBackup.key), isTrue);
    expect(payload.containsKey('token'), isFalse);
    await addOrder(target, id: 1);
    await importWorkshopBackupForTesting(target, bytes);
    final row = (await target.query(
      V370PublicTracking.table,
      where: 'public_code = ?',
      whereArgs: [code],
    )).single;
    expect(row['order_id'], isNot(1));
    expect((await outbox(target))['revision'], 2);
    expect((await outbox(target))['ack_revision'], 1);
    expect((await outbox(target))['conflict'], 1);
    expect(
      (await V370TrackingOutbox(target).pending()).any((x) => x.code == code),
      isFalse,
    );
    expect(await target.rawQuery('PRAGMA foreign_key_check'), isEmpty);
  });

  test('legacy backup keeps existing code; newly restored orders get a blocked local code', () async {
    final payload = jsonDecode(
      utf8.decode(await exportWorkshopBackupForTesting(source)),
    ) as Map;
    payload.remove(V370TrackingBackup.key);
    final bytes = Uint8List.fromList(utf8.encode(jsonEncode(payload)));
    await importWorkshopBackupForTesting(source, bytes);
    expect(
      (await source.query(V370PublicTracking.table)).single['public_code'],
      code,
    );
    expect((await outbox(source))['conflict'], 1);
    await importWorkshopBackupForTesting(target, bytes);
    final local =
        (await target.query(V370PublicTracking.table)).single['public_code']
            as String;
    expect(V370PublicTracking.validCode(local), isTrue);
    expect(local, isNot(code));
    expect(await V370TrackingOutbox(target).pending(), isEmpty);
  });

  test(
    'detached revocation is restored and cannot publish or reactivate',
    () async {
      await source.delete('work_orders', where: 'id = 1');
      final data = await snapshot();
      await restore(data, {});
      final row = await outbox(target);
      expect(row['revoked'], 1);
      expect(row['revision'], 2);
      expect(row['conflict'], 1);
      expect(await V370TrackingOutbox(target).pending(), isEmpty);
      await addOrder(target);
      final revived = {
        'identifiers': [
          {'order_id': 1, 'public_code': code},
        ],
        'outbox': [
          {
            'public_code': code,
            'estado': 'Pendiente',
            'revoked': 0,
            'revision': 1,
            'ack_revision': 0,
            'conflict': 0,
          },
        ],
      };
      await expectLater(restore(revived, {1: 1}), throwsFormatException);
      expect((await outbox(target))['revoked'], 1);
    },
  );

  test('collision rolls back entire full import instead of assigning another order code', () async {
    final bytes = await exportWorkshopBackupForTesting(source);
    await addOrder(target);
    await target.insert(V370PublicTracking.table, {
      'order_id': 1,
      'public_code': code,
    });
    final count = (await target.query('work_orders')).length;
    await expectLater(
      importWorkshopBackupForTesting(target, bytes),
      throwsFormatException,
    );
    expect((await target.query('work_orders')).length, count);
    expect((await target.query('customers')).length, 1);
  });

  test('older snapshot preserves highest revision and acknowledgement and blocks publication', () async {
    final older = await snapshot();
    await addOrder(target);
    await restore(older, {1: 1});
    await target.update('work_orders', {
      'status': 'Reparación',
    }, where: 'id = 1');
    await V370TrackingOutbox(target).captureLatest();
    await target.update(
      V370TrackingOutbox.table,
      {'ack_revision': 2},
      where: 'public_code = ?',
      whereArgs: [code],
    );
    await restore(older, {1: 1});
    final row = await outbox(target);
    expect(row['revision'], 2);
    expect(row['ack_revision'], 2);
    expect(row['estado'], 'Reparación');
    expect(row['conflict'], 1);
  });

  test(
    'incomplete or invalid extension rejects without modifying target',
    () async {
      await addOrder(target);
      final bad = await snapshot();
      bad['outbox'] = [];
      await expectLater(restore(bad, {1: 1}), throwsFormatException);
      expect(await target.query(V370PublicTracking.table), isEmpty);
      expect(await target.query(V370TrackingOutbox.table), isEmpty);
    },
  );
}

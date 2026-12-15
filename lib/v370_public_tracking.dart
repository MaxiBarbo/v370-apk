import 'dart:math';

import 'package:sqflite/sqflite.dart';

/// Local identity only. No order data is published by this module.
class V370PublicTracking {
  static const table = 'order_public_tracking';
  static const alphabet = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';

  /// 20 independent base32 symbols (100 bits), formatted for copying.
  static String generateCode() {
    final random = Random.secure();
    final groups = List.generate(
      5,
      (_) => List.generate(
        4,
        (_) => alphabet[random.nextInt(alphabet.length)],
      ).join(),
    );
    return groups.join('-');
  }

  static bool validCode(String code) => RegExp(
    r'^[23456789ABCDEFGHJKLMNPQRSTUVWXYZ]{4}(-[23456789ABCDEFGHJKLMNPQRSTUVWXYZ]{4}){4}$',
  ).hasMatch(code);

  // Translate actual stored values, not just display labels. Unknown values
  // fail closed instead of displaying an invented state.
  static String? publicStatus(String status) => switch (status) {
    'Pendiente' => 'Pendiente',
    'Diagnóstico' || 'DiagnÃ³stico' => 'Diagnóstico',
    'Presupuestado' => 'Presupuestado',
    'Reparación' || 'ReparaciÃ³n' => 'Reparación',
    'Entregar' => 'Listo para retirar',
    'Retirado' => 'Entregado',
    'Cancelado' => 'Cancelado',
    _ => null,
  };

  /// Call in the database's existing create/upgrade transaction.
  static Future<void> migrate(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS order_public_tracking (
        order_id INTEGER PRIMARY KEY REFERENCES work_orders(id) ON DELETE CASCADE,
        public_code TEXT NOT NULL UNIQUE
      )
    ''');
    final missing = await db.rawQuery('''
      SELECT o.id FROM work_orders o
      LEFT JOIN order_public_tracking t ON t.order_id = o.id
      WHERE t.order_id IS NULL
    ''');
    for (final order in missing) {
      await ensureForOrder(db, order['id'] as int);
    }
  }

  /// Call with a transaction (including onCreate/onUpgrade). Stable on retry.
  static Future<String> ensureForOrder(DatabaseExecutor db, int orderId) async {
    final current = await db.query(
      table,
      columns: ['public_code'],
      where: 'order_id = ?',
      whereArgs: [orderId],
    );
    if (current.isNotEmpty) {
      return current.single['public_code'] as String;
    }
    final order = await db.query(
      'work_orders',
      columns: ['id'],
      where: 'id = ?',
      whereArgs: [orderId],
    );
    if (order.isEmpty) {
      throw StateError('Order unavailable');
    }
    for (var attempt = 0; attempt < 5; attempt++) {
      final code = generateCode();
      final collision = await db.query(
        table,
        columns: ['order_id'],
        where: 'public_code = ?',
        whereArgs: [code],
        limit: 1,
      );
      if (collision.isNotEmpty) {
        continue;
      }
      await db.insert(table, {'order_id': orderId, 'public_code': code});
      return code;
    }
    throw StateError('Could not allocate tracking code');
  }
}

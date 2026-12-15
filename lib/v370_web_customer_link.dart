import 'package:sqflite/sqflite.dart';

/// A manually registered customer, linked to the original local inquiry.
/// The source inquiry is never overwritten or deleted by this operation.
class WebInquiryCustomerLink {
  const WebInquiryCustomerLink(this.db);
  final Database db;

  static Future<void> migrate(DatabaseExecutor db) async {
    await db.execute(
      'ALTER TABLE web_inquiries ADD COLUMN cliente_id INTEGER REFERENCES customers(id) ON DELETE SET NULL',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_web_inquiries_customer ON web_inquiries(cliente_id)',
    );
  }

  Future<int> createCustomer(
    int inquiryId,
    Map<String, Object?> customer,
  ) async {
    return db.transaction((txn) async {
      final inquiry = await txn.query(
        'web_inquiries',
        columns: ['cliente_id'],
        where: 'server_id = ?',
        whereArgs: [inquiryId],
      );
      if (inquiry.length != 1 ||
          (await txn.query(
            'web_inquiry_local',
            where: 'server_id = ? AND deleted = 1',
            whereArgs: [inquiryId],
          )).isNotEmpty) {
        throw StateError('Inquiry unavailable');
      }
      if (inquiry.single['cliente_id'] != null) {
        throw StateError('Inquiry already linked');
      }
      String phone(Object? value) =>
          (value ?? '').toString().replaceAll(RegExp(r'[^0-9]'), '');
      String email(Object? value) =>
          (value ?? '').toString().trim().toLowerCase();
      final newPhone = phone(customer['phone']);
      final newEmail = email(customer['email']);
      final existing = await txn.query(
        'customers',
        columns: ['phone', 'email'],
      );
      if (existing.any(
        (r) =>
            (newPhone.isNotEmpty && phone(r['phone']) == newPhone) ||
            (newEmail.isNotEmpty && email(r['email']) == newEmail),
      )) {
        throw StateError('Duplicate customer');
      }
      final id = await txn.insert('customers', customer);
      final changed = await txn.update(
        'web_inquiries',
        {'cliente_id': id},
        where: 'server_id = ? AND cliente_id IS NULL',
        whereArgs: [inquiryId],
      );
      if (changed != 1) throw StateError('Inquiry link failed');
      return id;
    });
  }
}

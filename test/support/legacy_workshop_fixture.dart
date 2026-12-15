import 'package:sqflite/sqflite.dart';

// Reconstructed v23/v24 fixture based on the historical migration definitions.
// Deliberately independent of the current v39 onCreate callback.
Future<Database> openLegacyWorkshopFixture(String path, int version) {
  if (version != 23 && version != 24) {
    throw ArgumentError.value(version, 'version');
  }
  return openDatabase(
    path,
    version: version,
    onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
    onCreate: (db, _) async {
      for (final sql in _schema) {
        await db.execute(sql);
      }
      for (final table in _backupTables) {
        await db.execute('ALTER TABLE $table ADD COLUMN backup_id TEXT');
        await db.execute(
          'CREATE UNIQUE INDEX ${table}_backup_idx ON $table(backup_id)',
        );
        await db.execute('''
          CREATE TRIGGER ${table}_backup_insert AFTER INSERT ON $table
          WHEN NEW.backup_id IS NULL BEGIN
            UPDATE $table SET backup_id = lower(hex(randomblob(16))) WHERE id = NEW.id;
          END
        ''');
      }
      if (version == 24) {
        await db.execute('ALTER TABLE customers ADD COLUMN sync_uid TEXT');
        await db.execute(
          'CREATE UNIQUE INDEX idx_customers_sync_uid ON customers(sync_uid)',
        );
      }
    },
  );
}

const _backupTables = [
  'customers',
  'devices',
  'work_orders',
  'order_status_history',
  'suppliers',
  'stock_items',
  'budget_items',
  'stock_movements',
  'order_photos',
  'order_payments',
  'frp_pending_devices',
];

const _schema = <String>[
  '''CREATE TABLE customers (id INTEGER PRIMARY KEY, name TEXT NOT NULL,
    phone TEXT, email TEXT, address TEXT)''',
  '''CREATE TABLE devices (id INTEGER PRIMARY KEY,
    customer_id INTEGER NOT NULL REFERENCES customers(id), model TEXT NOT NULL,
    brand TEXT, color TEXT, device_identifier TEXT)''',
  '''CREATE TABLE work_orders (id INTEGER PRIMARY KEY,
    device_id INTEGER NOT NULL REFERENCES devices(id), code TEXT NOT NULL UNIQUE,
    issue TEXT NOT NULL, status TEXT NOT NULL, customer_notified_at INTEGER,
    pickup_date TEXT, received_at INTEGER, received_accessories TEXT,
    intake_notes TEXT, agreed_cents INTEGER, follow_up_notes TEXT,
    frp_method TEXT, work_performed TEXT)''',
  '''CREATE TABLE order_status_history (id INTEGER PRIMARY KEY,
    order_id INTEGER NOT NULL REFERENCES work_orders(id) ON DELETE CASCADE,
    previous_status TEXT NOT NULL, new_status TEXT NOT NULL, changed_at INTEGER NOT NULL)''',
  'CREATE INDEX order_status_history_order_idx ON order_status_history(order_id, id)',
  'CREATE TABLE order_sequence (id INTEGER PRIMARY KEY CHECK (id = 1), last_number INTEGER NOT NULL)',
  'INSERT INTO order_sequence VALUES (1, 0)',
  '''CREATE TABLE budgets (id INTEGER PRIMARY KEY,
    order_id INTEGER NOT NULL UNIQUE REFERENCES work_orders(id) ON DELETE CASCADE,
    validity_days INTEGER, warranty TEXT, notes TEXT)''',
  '''CREATE TABLE budget_items (id INTEGER PRIMARY KEY,
    budget_id INTEGER NOT NULL REFERENCES budgets(id) ON DELETE CASCADE,
    description TEXT NOT NULL, amount_cents INTEGER NOT NULL CHECK (amount_cents >= 0),
    quantity INTEGER NOT NULL DEFAULT 1)''',
  '''CREATE TABLE suppliers (id INTEGER PRIMARY KEY, name TEXT NOT NULL, contact TEXT,
    active INTEGER NOT NULL DEFAULT 1, warranty_days INTEGER, contact_person TEXT,
    phone TEXT, address TEXT, city TEXT, hours TEXT, website TEXT, email TEXT,
    tax_id TEXT, category TEXT, payment_terms TEXT, notes TEXT)''',
  '''CREATE TABLE stock_items (id INTEGER PRIMARY KEY, name TEXT NOT NULL,
    model TEXT NOT NULL, quantity INTEGER NOT NULL CHECK (quantity >= 0),
    supplier_id INTEGER REFERENCES suppliers(id) ON DELETE SET NULL)''',
  '''CREATE TABLE stock_movements (id INTEGER PRIMARY KEY,
    stock_item_id INTEGER NOT NULL REFERENCES stock_items(id),
    delta INTEGER NOT NULL CHECK (delta <> 0), reason TEXT NOT NULL, recorded_at INTEGER NOT NULL)''',
  'CREATE INDEX stock_movements_item_idx ON stock_movements(stock_item_id, id)',
  '''CREATE TABLE order_photos (id INTEGER PRIMARY KEY,
    order_id INTEGER NOT NULL REFERENCES work_orders(id) ON DELETE CASCADE,
    image BLOB NOT NULL, attached_at INTEGER)''',
  'CREATE INDEX order_photos_order_idx ON order_photos(order_id, id)',
  '''CREATE TABLE order_payments (id INTEGER PRIMARY KEY,
    order_id INTEGER NOT NULL REFERENCES work_orders(id) ON DELETE RESTRICT,
    amount_cents INTEGER NOT NULL CHECK (amount_cents > 0),
    is_deposit INTEGER NOT NULL CHECK (is_deposit IN (0, 1)), received_at INTEGER NOT NULL)''',
  'CREATE INDEX order_payments_order_idx ON order_payments(order_id)',
  '''CREATE TABLE paid_orders (order_id INTEGER PRIMARY KEY REFERENCES work_orders(id) ON DELETE CASCADE,
    payment_id INTEGER UNIQUE REFERENCES order_payments(id), confirmed_at INTEGER NOT NULL)''',
  '''CREATE TABLE device_frp (device_id INTEGER PRIMARY KEY REFERENCES devices(id) ON DELETE CASCADE,
    build_number TEXT NOT NULL, brand TEXT, model TEXT, android_version TEXT,
    processor_soc TEXT, binary TEXT, method TEXT)''',
  '''CREATE TABLE frp_pending_devices (id INTEGER PRIMARY KEY,
    device_brand TEXT NOT NULL, device_model TEXT NOT NULL,
    device_color TEXT, device_identifier TEXT, build_number TEXT NOT NULL,
    brand TEXT, model TEXT, android_version TEXT, processor_soc TEXT, binary TEXT, method TEXT)''',
];

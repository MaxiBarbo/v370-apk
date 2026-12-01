part of 'workshop_sample.dart';

// Each consumption or physical return is a stock movement. No second balance.
const _orderPartColumns = <String, String>{
  'order_id': 'INTEGER REFERENCES work_orders(id) ON DELETE SET NULL',
  'order_code': 'TEXT',
  'unit_cost_cents': 'INTEGER CHECK (unit_cost_cents IS NULL OR unit_cost_cents >= 0)',
};

Future<void> _addOrderParts(Database db) async {
  for (final column in _orderPartColumns.entries) {
    await db.execute('ALTER TABLE stock_movements ADD COLUMN ${column.key} ${column.value}');
  }
  await db.execute('CREATE INDEX stock_movements_order_idx ON stock_movements(order_id, stock_item_id)');
}

// The commercial link is optional. Stock movements never edit a quote.
Future<void> _addBudgetPartLink(Database db) async {
  await db.execute('ALTER TABLE budget_items ADD COLUMN stock_item_id INTEGER REFERENCES stock_items(id)');
  await db.execute('CREATE UNIQUE INDEX budget_items_stock_idx ON budget_items(budget_id, stock_item_id) WHERE stock_item_id IS NOT NULL');
}

// Old v30 generated these zero-valued rows automatically. Keep any nonzero
// commercial amount and any ordinary concept, even if its amount is zero.
Future<void> _removeLegacyZeroPartConcepts(DatabaseExecutor db) async {
  await db.rawDelete("""
    DELETE FROM budget_items
    WHERE stock_item_id IS NOT NULL AND amount_cents = 0
      AND description = (SELECT 'Repuesto: ' || name FROM stock_items
                         WHERE id = budget_items.stock_item_id)
  """);
}

Future<List<Map<String, Object?>>> _readUsedParts(String code) async {
  final db = await _openWorkshop();
  return db.rawQuery('''
    SELECT i.id, i.name, i.brand, i.model, i.sku, i.quantity,
      m.unit_cost_cents, -SUM(m.delta) AS used
    FROM stock_movements m JOIN work_orders o ON o.id = m.order_id
    JOIN stock_items i ON i.id = m.stock_item_id
    WHERE o.code = ?
    GROUP BY i.id, m.unit_cost_cents HAVING SUM(m.delta) < 0
    ORDER BY i.name COLLATE NOCASE, m.unit_cost_cents
  ''', [code]);
}

Future<void> _recordOrderPart(String code, Map<String, Object?> part,
    int units, {required bool returning}) async {
  if (units <= 0) throw const FormatException('Cantidad inválida.');
  final db = await _openWorkshop();
  await db.transaction((txn) async {
    final orders = await txn.query('work_orders', columns: ['id'],
      where: 'code = ?', whereArgs: [code]);
    if (orders.isEmpty) throw const FormatException('La orden ya no está disponible.');
    final orderId = orders.single['id'] as int;
    final itemId = part['id'] as int;
    final items = await txn.query('stock_items', where: 'id = ?', whereArgs: [itemId]);
    if (items.isEmpty) throw const FormatException('El repuesto ya no está disponible.');
    final item = items.single;
    final cost = part[returning ? 'unit_cost_cents' : 'price_cents'] as int?;
    if (returning) {
      final used = Sqflite.firstIntValue(await txn.rawQuery('''
        SELECT COALESCE(-SUM(delta), 0) FROM stock_movements
        WHERE order_id = ? AND stock_item_id = ? AND unit_cost_cents IS ?
      ''', [orderId, itemId, cost])) ?? 0;
      if (units > used) throw const FormatException('No podés devolver más unidades que las registradas.');
    } else if (item['price_cents'] != cost) {
      throw const FormatException('El coste cambió. Volvé a seleccionar el repuesto.');
    }
    final delta = returning ? units : -units;
    final updated = await txn.rawUpdate('''
      UPDATE stock_items SET quantity = quantity + ?
      WHERE id = ? AND quantity + ? >= 0
    ''', [delta, itemId, delta]);
    if (updated != 1) throw const FormatException('Stock insuficiente.');
    await txn.insert('stock_movements', {
      'stock_item_id': itemId, 'delta': delta,
      'reason': returning ? 'Devolución de orden' : 'Utilización en orden',
      'recorded_at': DateTime.now().millisecondsSinceEpoch,
      'order_id': orderId, 'order_code': code, 'unit_cost_cents': cost,
    });
  });
}

String _orderPartCost(int? cents) => cents == null ? 'Sin coste registrado' : _money(cents);

class _OrderPartsPanel extends StatefulWidget {
  const _OrderPartsPanel({required this.code, required this.onChanged});
  final String code;
  final VoidCallback onChanged;
  @override
  State<_OrderPartsPanel> createState() => _OrderPartsPanelState();
}

class _OrderPartsPanelState extends State<_OrderPartsPanel> {
  late var _data = _readUsedParts(widget.code);
  bool _busy = false;

  Future<void> _change({Map<String, Object?>? returnedPart}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final returning = returnedPart != null;
      final part = returnedPart ?? await Navigator.of(context).push<Map<String, Object?>>(
        MaterialPageRoute(builder: (_) => const _OrderPartPicker()),
      );
      if (!mounted || part == null) return;
      final quantity = await showDialog<int>(context: context,
        builder: (_) => _OrderPartQuantity(part: part, returning: returning, code: widget.code));
      if (!mounted || quantity == null) return;
      await _recordOrderPart(widget.code, part, quantity, returning: returning);
      if (!mounted) return;
      widget.onChanged();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: V370Text(
        returning ? 'Devolución registrada.' : 'Repuesto utilizado. Stock actualizado.')));
    } on FormatException catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: V370Text(error.message)));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: V370Text('No se pudo registrar el movimiento.')));
    } finally {
      if (mounted) setState(() { _busy = false; _data = _readUsedParts(widget.code); });
    }
  }

  @override
  Widget build(BuildContext context) {
    v370WatchLanguage(context);
    return Padding(padding: const EdgeInsets.fromLTRB(12, 8, 12, 12), child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Divider(),
        const Row(children: [V370Icon(Icons.inventory_2_outlined), SizedBox(width: 8),
          Expanded(child: V370Text('Repuestos utilizados', style: TextStyle(fontWeight: FontWeight.w700)))]),
        const SizedBox(height: 8),
        FutureBuilder<List<Map<String, Object?>>>(future: _data, builder: (context, snapshot) {
          if (snapshot.hasError) return TextButton(onPressed: () => setState(() => _data = _readUsedParts(widget.code)), child: const V370Text('No se pudieron cargar. Reintentar'));
          if (!snapshot.hasData) return const LinearProgressIndicator();
          final rows = snapshot.data!;
          if (rows.isEmpty) return const Padding(padding: EdgeInsets.all(8), child: V370Text('No hay repuestos registrados.'));
          final total = rows.fold<int>(0, (sum, row) => sum + (row['used'] as int) * (row['unit_cost_cents'] as int? ?? 0));
          final incomplete = rows.any((row) => row['unit_cost_cents'] == null);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final row in rows) Card(color: v370UiColor(context, const Color(0xff29323c)), child: ListTile(
              leading: const V370Icon(Icons.memory),
              title: Text(row['name'] as String),
              subtitle: V370Text('${row['used']} u. · ${_orderPartCost(row['unit_cost_cents'] as int?)} / u.\nSalida registrada', style: const TextStyle(fontSize: 12)),
              trailing: PopupMenuButton<String>(enabled: !_busy, onSelected: (_) async {
                await _change(returnedPart: row);
              }, itemBuilder: (_) => const [
                PopupMenuItem(value: 'return', child: V370Text('Devolver unidades')),
              ]),
            )),
            Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: V370Text(
              '${incomplete ? 'Coste conocido (parcial)' : 'Coste total de repuestos'}: ${_money(total)}',
              style: TextStyle(color: v370UiColor(context, _inventoryGreen), fontWeight: FontWeight.w700))),
            if (incomplete) V370Text('Hay repuestos sin coste registrado.', style: TextStyle(color: v370UiColor(context, _inventoryAmber), fontSize: 12)),
          ]);
        }),
        OutlinedButton.icon(onPressed: _busy ? null : () => _change(),
          style: OutlinedButton.styleFrom(foregroundColor: v370UiColor(context, const Color(0xffe8dfcd)), side: BorderSide(color: v370UiColor(context, const Color(0xffe8dfcd)))),
          icon: const Icon(Icons.add), label: const V370Text('Agregar repuesto')),
      ],
    ));
  }
}

class _OrderPartPicker extends StatefulWidget {
  const _OrderPartPicker();
  @override
  State<_OrderPartPicker> createState() => _OrderPartPickerState();
}

class _OrderPartPickerState extends State<_OrderPartPicker> {
  late final _parts = _load();
  String _query = '';
  Future<List<Map<String, Object?>>> _load() async {
    final db = await _openWorkshop();
    return db.query('stock_items', orderBy: 'name COLLATE NOCASE');
  }
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: v370UiColor(context, const Color(0xff11151d)),
    appBar: OrdenSocHeader(title: const V370Text('Seleccionar repuesto'), showSectionMenu: false),
    body: SafeArea(child: Column(children: [
      const Padding(padding: EdgeInsets.fromLTRB(12, 12, 12, 0), child: Align(alignment: Alignment.centerLeft, child: V370Text('Seleccionar repuesto', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)))),
      Padding(padding: const EdgeInsets.all(12), child: TextField(
        decoration:  InputDecoration(prefixIcon: V370Icon(Icons.search), hintText: v370UiNullable('Buscar repuesto, modelo o código'), border: OutlineInputBorder()),
        onChanged: (value) => setState(() => _query = value.trim().toLowerCase()),
      )),
      Expanded(child: FutureBuilder<List<Map<String, Object?>>>(future: _parts, builder: (context, snapshot) {
        if (snapshot.hasError) return const Center(child: V370Text('No se pudo cargar el inventario.'));
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        final rows = snapshot.data!.where((row) {
          final haystack = ['name','brand','model','sku','category'].map((k) => row[k] ?? '').join(' ').toLowerCase();
          return _query.split(RegExp(r'\s+')).every(haystack.contains);
        }).toList();
        if (rows.isEmpty) return const Center(child: V370Text('No hay repuestos coincidentes.'));
        return ListView.builder(padding: const EdgeInsets.symmetric(horizontal: 12), itemCount: rows.length, itemBuilder: (context, index) {
          final row = rows[index];
          final quantity = row['quantity'] as int;
          return Card(child: ListTile(
            enabled: quantity > 0,
            leading: const V370Icon(Icons.memory),
            title: Text(row['name'] as String),
            subtitle: V370Text('${row['brand']} ${row['model']} · ${row['sku']}\n${_orderPartCost(row['price_cents'] as int?)} · $quantity u. disponibles'),
            trailing: const V370Icon(Icons.chevron_right),
            onTap: quantity == 0 ? null : () => Navigator.of(context).pop(row),
          ));
        });
      })),
    ])),
  );
}

class _OrderPartQuantity extends StatefulWidget {
  const _OrderPartQuantity({required this.part, required this.returning, required this.code});
  final Map<String, Object?> part;
  final bool returning;
  final String code;
  @override
  State<_OrderPartQuantity> createState() => _OrderPartQuantityState();
}

class _OrderPartQuantityState extends State<_OrderPartQuantity> {
  final _quantity = TextEditingController(text: '1');
  int get _max => widget.part[widget.returning ? 'used' : 'quantity'] as int;
  int? get _units => int.tryParse(_quantity.text.trim());
  bool get _valid => (_units ?? 0) >= 1 && (_units ?? 0) <= _max;
  @override
  void dispose() { _quantity.dispose(); super.dispose(); }
  void _step(int delta) => setState(() => _quantity.text = ((_units ?? 1) + delta).clamp(1, _max).toString());
  @override
  Widget build(BuildContext context) {
    v370WatchLanguage(context);
    final cost = widget.part[widget.returning ? 'unit_cost_cents' : 'price_cents'] as int?;
    final stock = widget.part['quantity'] as int;
    return AlertDialog(scrollable: true, title: V370Text(widget.returning ? 'Devolver al inventario' : 'Confirmar utilización'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(widget.part['name'] as String, style: const TextStyle(fontWeight: FontWeight.w700)),
        V370Text(widget.returning ? 'Unidades registradas: $_max' : 'Disponible: $_max unidades'),
        const SizedBox(height: 12),
        Row(children: [
          IconButton.outlined(onPressed: (_units ?? 1) <= 1 ? null : () => _step(-1), icon: const Icon(Icons.remove)),
          Expanded(child: TextField(controller: _quantity, textAlign: TextAlign.center, keyboardType: TextInputType.number,
            decoration: const InputDecoration(border: OutlineInputBorder(), isDense: true), onChanged: (_) => setState(() {}))),
          IconButton.outlined(onPressed: (_units ?? 1) >= _max ? null : () => _step(1), icon: const Icon(Icons.add)),
        ]),
        const SizedBox(height: 12),
        if (_valid) ...[
          V370Text('Coste: ${_orderPartCost(cost == null ? null : cost * _units!)}'),
          V370Text('Stock resultante: ${stock + (widget.returning ? _units! : -_units!)} u.', style: TextStyle(color: v370UiColor(context, _inventoryGreen), fontWeight: FontWeight.bold)),
        ] else V370Text('Ingresá una cantidad válida.', style: TextStyle(color: v370UiColor(context, _inventoryAmber))),
        const SizedBox(height: 12),
        V370Text(widget.returning ? 'Confirmá solo si las unidades vuelven físicamente al inventario. El presupuesto no cambia.' : 'Se registrará una salida asociada a ${widget.code}. Solo actualiza el inventario y el coste interno; no modifica el presupuesto ni los pagos.'),
      ]), actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const V370Text('Cancelar')),
        FilledButton(onPressed: _valid ? () => Navigator.of(context).pop(_units!) : null,
          child: V370Text(widget.returning ? 'Devolver' : 'Confirmar utilización')),
      ]);
  }
}

Future<List<Map<String, Object?>>> _readOrderPartHistory(String code) async {
  final db = await _openWorkshop();
  return db.rawQuery('''
    SELECT m.delta, m.recorded_at, m.unit_cost_cents, i.name
    FROM stock_movements m JOIN work_orders o ON o.id = m.order_id
    JOIN stock_items i ON i.id = m.stock_item_id
    WHERE o.code = ? ORDER BY m.id DESC
  ''', [code]);
}

class _OrderPartHistory extends StatefulWidget {
  const _OrderPartHistory({required this.code});
  final String code;
  @override
  State<_OrderPartHistory> createState() => _OrderPartHistoryState();
}

class _OrderPartHistoryState extends State<_OrderPartHistory> {
  late final _data = _readOrderPartHistory(widget.code);
  @override
  Widget build(BuildContext context) => FutureBuilder<List<Map<String, Object?>>>(
    future: _data, builder: (context, snapshot) {
      if (snapshot.hasError) return const V370Text('No se pudieron cargar los movimientos de repuestos.');
      if (!snapshot.hasData) return const LinearProgressIndicator();
      final rows = snapshot.data!;
      if (rows.isEmpty) return const SizedBox.shrink();
      return Card(child: ExpansionTile(
        leading: const V370Icon(Icons.inventory_2_outlined),
        title: const V370Text('Movimientos de repuestos'),
        subtitle: Text('${rows.length} registros'),
        children: [for (final row in rows) ListTile(
          title: V370Text('${(row['delta'] as int) < 0 ? 'Salida' : 'Devolución'} · ${row['name']}'),
          subtitle: V370Text('${_displayDate(DateTime.fromMillisecondsSinceEpoch(row['recorded_at'] as int))} · ${_orderPartCost(row['unit_cost_cents'] as int?)} / u.'),
          trailing: V370Text('${(row['delta'] as int) > 0 ? '+' : ''}${row['delta']} u.'),
        )],
      ));
    },
  );
}

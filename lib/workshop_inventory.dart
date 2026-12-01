part of 'workshop_sample.dart';

// Additive migration: existing references, quantities and movements stay intact.
const _inventoryColumns = <String, String>{
  'brand': "TEXT NOT NULL DEFAULT ''",
  'category': "TEXT NOT NULL DEFAULT ''",
  'sku': "TEXT NOT NULL DEFAULT ''",
  'price_cents': 'INTEGER CHECK (price_cents IS NULL OR price_cents >= 0)',
  'min_quantity': 'INTEGER NOT NULL DEFAULT 2 CHECK (min_quantity >= 0)',
};

Future<void> _addInventoryFields(Database db) async {
  for (final column in _inventoryColumns.entries) {
    await db.execute('ALTER TABLE stock_items ADD COLUMN ${column.key} ${column.value}');
  }
}

enum _InventoryFilter { all, available, low, empty, replenishment }
enum _InventorySort { name, quantity, price, priority }

const _inventoryViolet = Color(0xffaf83f2);
const _inventoryGreen = Color(0xff6be6a0);
const _inventoryAmber = Color(0xffffd166);
const _inventoryRed = Color(0xffff6675);
const _inventoryMuted = Color(0xffaab6c3);
const _inventoryBorder = Color(0xff3d4652);

_InventoryFilter _inventoryStatus(Map<String, Object?> row) {
  final units = row['quantity'] as int;
  final minimum = row['min_quantity'] as int;
  if (units == 0) return _InventoryFilter.empty;
  return units <= minimum ? _InventoryFilter.low : _InventoryFilter.available;
}

String _inventoryLabel(_InventoryFilter value) => switch (value) {
  _InventoryFilter.all => 'Todo',
  _InventoryFilter.available => 'En stock',
  _InventoryFilter.low => 'Stock bajo',
  _InventoryFilter.empty => 'Agotado',
  _InventoryFilter.replenishment => 'Reposición',
};

Color _inventoryColor(_InventoryFilter value) => switch (value) {
  _InventoryFilter.available => _inventoryGreen,
  _InventoryFilter.low => _inventoryAmber,
  _InventoryFilter.empty => _inventoryRed,
  _ => _inventoryViolet,
};

IconData _inventoryIcon(_InventoryFilter value) => switch (value) {
  _InventoryFilter.available => Icons.check_circle_outline,
  _InventoryFilter.low => Icons.warning_amber_rounded,
  _InventoryFilter.empty => Icons.error_outline,
  _InventoryFilter.all => Icons.inventory_2_outlined,
  _InventoryFilter.replenishment => Icons.assignment_outlined,
};

class _InventoryContent extends StatefulWidget {
  const _InventoryContent({required this.rows, required this.onEdit,
    required this.onAdjust, required this.onSupplier, required this.onProviders,
    required this.onAdd});

  final List<Map<String, Object?>> rows;
  final Future<void> Function(Map<String, Object?>) onEdit;
  final Future<void> Function(Map<String, Object?>) onAdjust;
  final Future<void> Function(int) onSupplier;
  final Future<void> Function() onProviders;
  final Future<void> Function() onAdd;

  @override
  State<_InventoryContent> createState() => _InventoryContentState();
}

class _InventoryContentState extends State<_InventoryContent> {
  _InventoryFilter _filter = _InventoryFilter.all;
  _InventorySort _sort = _InventorySort.name;
  final _query = TextEditingController();
  static const _filters = [ _InventoryFilter.all, _InventoryFilter.available,
    _InventoryFilter.low, _InventoryFilter.empty ];

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _select(_InventoryFilter filter) => setState(() => _filter = filter);

  bool _matches(Map<String, Object?> row) {
    final status = _inventoryStatus(row);
    if (_filter == _InventoryFilter.replenishment) {
      if (status == _InventoryFilter.available) return false;
    } else if (_filter != _InventoryFilter.all && _filter != status) {
      return false;
    }
    final haystack = ['name', 'brand', 'model', 'category', 'sku', 'supplier']
        .map((key) => row[key] ?? '').join(' ').toLowerCase();
    return _query.text.trim().toLowerCase().split(RegExp(r'\s+'))
        .every(haystack.contains);
  }

  int _compare(Map<String, Object?> a, Map<String, Object?> b) {
    final name = (a['name'] as String).toLowerCase()
        .compareTo((b['name'] as String).toLowerCase());
    final aq = a['quantity'] as int;
    final bq = b['quantity'] as int;
    final ap = a['price_cents'] as int?;
    final bp = b['price_cents'] as int?;
    final order = switch (_sort) {
      _InventorySort.name => name,
      _InventorySort.quantity => aq.compareTo(bq),
      _InventorySort.price => ap == null ? (bp == null ? 0 : 1)
          : bp == null ? -1 : ap.compareTo(bp),
      _InventorySort.priority => _inventoryStatus(b).index.compareTo(_inventoryStatus(a).index),
    };
    return order != 0 ? order : name != 0 ? name
        : (a['id'] as int).compareTo(b['id'] as int);
  }

  Widget _panel(Widget child, {EdgeInsets padding = const EdgeInsets.all(10)}) =>
    Container(
      padding: padding,
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
          colors: [v370UiColor(context, const Color(0xff232934)), v370UiColor(context, const Color(0xff191e27))]),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: v370UiColor(context, _inventoryBorder)),
      ),
      child: child,
    );

  Widget _shortcut({required IconData icon, required Color color,
    required String title, required String subtitle, required VoidCallback onTap}) =>
    Expanded(child: Material(color: Colors.transparent,
      child: InkWell(borderRadius: BorderRadius.circular(13), onTap: onTap,
        child: _panel(Row(children: [
          Icon(icon, color: color, size: 24), const SizedBox(width: 7),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            V370Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
            const SizedBox(height: 3),
            V370Text(subtitle, maxLines: 2, style: TextStyle(color: v370UiColor(context, _inventoryMuted), fontSize: 10)),
          ])),
          const V370Icon(Icons.chevron_right, size: 15),
        ])),
      ),
    ));

  Widget _kpi(_InventoryFilter value, int count) => Expanded(
    child: InkWell(borderRadius: BorderRadius.circular(8), onTap: () { _query.clear(); _select(value); },
      child: Padding(padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 1),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(_inventoryIcon(value), color: v370UiColor(context, _inventoryColor(value)), size: 24),
          const SizedBox(height: 3),
          Text('$count', style: TextStyle(color: v370UiColor(context, _inventoryColor(value)),
            fontSize: 23, fontWeight: FontWeight.w700)),
          V370Text(value == _InventoryFilter.all ? 'Total' : _inventoryLabel(value),
            textAlign: TextAlign.center, maxLines: 2,
            style: TextStyle(fontSize: 11, color: v370UiColor(context, _inventoryMuted))),
        ]),
      ),
    ));

  IconData _partIcon(Map<String, Object?> row) {
    final name = '${row['category']} ${row['name']}'.toLowerCase();
    if (name.contains('bater')) return Icons.battery_charging_full;
    if (name.contains('pantalla') || name.contains('display')) return Icons.smartphone;
    if (name.contains('carga') || name.contains('usb')) return Icons.usb;
    if (name.contains('cámara') || name.contains('camara')) return Icons.camera_alt_outlined;
    return Icons.memory;
  }

  Widget _partCard(Map<String, Object?> row) {
    final status = _inventoryStatus(row);
    final color = v370UiColor(context, _inventoryColor(status));
    final category = (row['category'] as String).trim();
    final sku = (row['sku'] as String).trim();
    final brand = (row['brand'] as String).trim();
    final model = row['model'] as String;
    final price = row['price_cents'] as int?;
    final supplier = row['supplier'] as String?;
    return Padding(padding: const EdgeInsets.only(bottom: 9), child: _panel(
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(width: 52, height: 76,
          decoration: BoxDecoration(color: v370UiColor(context, const Color(0xff141922)),
            border: Border.all(color: v370UiColor(context, _inventoryBorder)), borderRadius: BorderRadius.circular(10)),
          child: Icon(_partIcon(row), color: v370UiColor(context, const Color(0xff9ac4ff)), size: 30)),
        const SizedBox(width: 9),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Text(row['name'] as String, maxLines: 2, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14))),
            const SizedBox(width: 5),
            V370Text(price == null ? 'Sin coste' : _money(price).replaceFirst('ARS ', '\$ '),
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700,
                color: price == null ? v370UiColor(context, _inventoryMuted) : null)),
          ]),
          if (brand.isNotEmpty || model.isNotEmpty)
            Text([if (brand.isNotEmpty) brand, if (model.isNotEmpty) model].join(' · '),
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: v370UiColor(context, _inventoryMuted))),
          const SizedBox(height: 5),
          Row(children: [
            Expanded(child: Wrap(spacing: 5, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: BoxDecoration(color: v370UiColor(context, _inventoryViolet).withValues(alpha: .19),
                  borderRadius: BorderRadius.circular(12)),
                child: Text(category.isEmpty ? v370UiLabel('Sin categoría') : category,
                  style: TextStyle(color: v370UiColor(context, const Color(0xffd6b8ff)), fontSize: 10))),
              if (sku.isNotEmpty) Text(sku, style: TextStyle(fontSize: 10, color: v370UiColor(context, _inventoryMuted))),
            ])),
            const SizedBox(width: 4),
            Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              decoration: BoxDecoration(color: color.withValues(alpha: .15), borderRadius: BorderRadius.circular(8)),
              child: V370Text('${row['quantity']} u.', style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12))),
          ]),
          const SizedBox(height: 4),
          InkWell(onTap: row['supplier_id'] is int ? () => widget.onSupplier(row['supplier_id'] as int) : null,
            child: Row(children: [
              const V370Icon(Icons.storefront_outlined, size: 14), const SizedBox(width: 4),
              Expanded(child: Text(supplier ?? v370UiLabel('Sin proveedor'), maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, color: v370UiColor(context, _inventoryMuted)))),
              V370Text('Mín. ${row['min_quantity']}', style: TextStyle(fontSize: 10, color: v370UiColor(context, _inventoryMuted))),
            ])),
          Divider(color: v370UiColor(context, _inventoryBorder), height: 12),
          Wrap(spacing: 6, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween, children: [
              Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(_inventoryIcon(status), color: color, size: 16), const SizedBox(width: 4),
                V370Text(_inventoryLabel(status), style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600)),
              ]),
              Row(mainAxisSize: MainAxisSize.min, children: [
                OutlinedButton.icon(onPressed: () => widget.onAdjust(row),
                  style: OutlinedButton.styleFrom(foregroundColor: v370UiColor(context, _inventoryViolet),
                    side: BorderSide(color: v370UiColor(context, _inventoryViolet)),
                    padding: const EdgeInsets.symmetric(horizontal: 8), minimumSize: const Size(0, 32),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                  icon: const Icon(Icons.tune, size: 15), label: const V370Text('Ajustar', style: TextStyle(fontSize: 11))),
                IconButton(tooltip: v370UiNullable('Editar repuesto'), onPressed: () => widget.onEdit(row),
                  icon: const V370Icon(Icons.edit_outlined, size: 20),
                  constraints: const BoxConstraints(minWidth: 36, minHeight: 36), padding: EdgeInsets.zero),
              ]),
            ]),
        ])),
      ]),
    ));
  }

  @override
  Widget build(BuildContext context) {
    v370WatchLanguage(context);
    final counts = <_InventoryFilter, int>{for (final f in _filters) f: 0};
    counts[_InventoryFilter.all] = widget.rows.length;
    for (final row in widget.rows) {
      final status = _inventoryStatus(row);
      counts[status] = counts[status]! + 1;
    }
    final matches = widget.rows.where(_matches).toList()..sort(_compare);
    return CustomScrollView(slivers: [
      SliverPadding(padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        sliver: SliverToBoxAdapter(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          TextField(controller: _query, onChanged: (_) => setState(() {}),
            decoration: InputDecoration(isDense: true,
              filled: true, fillColor: v370UiColor(context, const Color(0xff1e242e)),
              prefixIcon: const V370Icon(Icons.search, size: 21),
              hintText: v370UiNullable('Buscar repuesto, marca, modelo o código'), hintStyle: const TextStyle(fontSize: 12),
              suffixIcon: _query.text.isEmpty ? null : IconButton(tooltip: v370UiNullable('Limpiar búsqueda'),
                onPressed: () { _query.clear(); setState(() {}); }, icon: const V370Icon(Icons.close, size: 18)),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: v370UiColor(context, _inventoryBorder))))),
          const SizedBox(height: 8),
          Row(children: [for (var i = 0; i < _filters.length; i++) ...[
            if (i > 0) const SizedBox(width: 5),
            Expanded(child: InkWell(borderRadius: BorderRadius.circular(22), onTap: () => _select(_filters[i]),
              child: Container(padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 2),
                decoration: BoxDecoration(color: _filter == _filters[i] ? (Theme.of(context).brightness == Brightness.light ? const Color(0xffe9ddf8) : _inventoryViolet) : Colors.transparent,
                  borderRadius: BorderRadius.circular(22), border: Border.all(color: _filter == _filters[i] ? v370UiColor(context, _inventoryViolet) : v370UiColor(context, _inventoryBorder))),
                child: V370Text(_inventoryLabel(_filters[i]), textAlign: TextAlign.center, maxLines: 1,
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600,
                    color: _filter == _filters[i] ? const Color(0xff11151d) : null))),
            )),
          ]]),
          const SizedBox(height: 10),
          Row(children: [
            _shortcut(icon: Icons.storefront_outlined, color: v370UiColor(context, const Color(0xffc8a68d)), title: 'Proveedores',
              subtitle: 'Gestionar contactos', onTap: () => widget.onProviders()),
            const SizedBox(width: 8),
            _shortcut(icon: Icons.assignment_outlined, color: v370UiColor(context, const Color(0xff57d7f5)), title: 'Reposición',
              subtitle: 'Repuestos por comprar', onTap: () { _query.clear(); _select(_InventoryFilter.replenishment); }),
          ]),
          const SizedBox(height: 10),
          _panel(Row(children: [for (var i = 0; i < _filters.length; i++) ...[
            if (i > 0) Container(width: 1, height: 55, color: v370UiColor(context, _inventoryBorder)),
            _kpi(_filters[i], counts[_filters[i]]!),
          ]]), padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 4)),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: V370Text('${_filter == _InventoryFilter.replenishment ? 'Reposición' : 'Repuestos registrados'} (${matches.length})',
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13))),
            PopupMenuButton<_InventorySort>(tooltip: v370UiNullable('Ordenar repuestos'), initialValue: _sort,
              onSelected: (value) => setState(() => _sort = value),
              itemBuilder: (_) => const [
                PopupMenuItem(value: _InventorySort.name, child: V370Text('Nombre A–Z')),
                PopupMenuItem(value: _InventorySort.quantity, child: V370Text('Menor cantidad')),
                PopupMenuItem(value: _InventorySort.price, child: V370Text('Menor precio')),
                PopupMenuItem(value: _InventorySort.priority, child: V370Text('Prioridad de reposición')),
              ],
              child: Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
                decoration: BoxDecoration(border: Border.all(color: v370UiColor(context, _inventoryBorder)), borderRadius: BorderRadius.circular(20)),
                child: const Row(mainAxisSize: MainAxisSize.min, children: [V370Text('Ordenar por', style: TextStyle(fontSize: 11)),
                  SizedBox(width: 4), V370Icon(Icons.swap_vert, size: 17)]))),
          ]),
          if (_filter == _InventoryFilter.replenishment)
            Padding(padding: EdgeInsets.only(top: 5), child: V370Text('Agotados y repuestos en stock bajo.', style: TextStyle(color: v370UiColor(context, _inventoryMuted), fontSize: 11))),
          const SizedBox(height: 8),
          if (widget.rows.isEmpty)
            _panel(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const V370Text('Todavía no hay repuestos registrados.', textAlign: TextAlign.center),
              TextButton.icon(onPressed: () => widget.onAdd(), icon: const V370Icon(Icons.add), label: const V370Text('Nuevo repuesto')),
            ]))
          else if (matches.isEmpty)
            _panel(const Center(child: V370Text('No hay repuestos para este filtro.'))),
        ]))),
      SliverPadding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
        sliver: SliverList(delegate: SliverChildBuilderDelegate(
          (context, index) => _partCard(matches[index]), childCount: matches.length))),
    ]);
  }
}

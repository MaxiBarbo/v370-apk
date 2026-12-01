part of 'workshop_sample.dart';

// Campos opcionales: no se inventan fechas para órdenes anteriores.
const _orderTrackingColumns = <String, String>{
  'cancellation_reason': 'TEXT',
  'cancelled_at': 'INTEGER',
  'returned_at': 'INTEGER',
};

Future<void> _addOrderTracking(Database db) async {
  for (final field in _orderTrackingColumns.entries) {
    await db.execute('ALTER TABLE work_orders ADD COLUMN ${field.key} ${field.value}');
  }
}

Future<String?> _askCancellationReason(BuildContext context) async {
  String reason = '';
  return showDialog<String>(
    context: context,
    builder: (dialog) => StatefulBuilder(
      builder: (context, refresh) => AlertDialog(
        title: const V370Text('Cancelar orden'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const V370Text('La orden y sus pagos se conservan. Esto no registra la devolución del equipo.'),
            const SizedBox(height: 12),
            TextField(
              autofocus: true,
              maxLines: 3,
              decoration:  InputDecoration(labelText: v370UiNullable('Motivo obligatorio')),
              onChanged: (value) => refresh(() => reason = value.trim()),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog), child: const V370Text('Volver')),
          FilledButton(
            onPressed: reason.isEmpty ? null : () => Navigator.pop(dialog, reason),
            child: const V370Text('Confirmar cancelación'),
          ),
        ],
      ),
    ),
  );
}


// La devolución física es independiente del estado y del retiro pactado.
class _PhysicalReturnTile extends StatefulWidget {
  const _PhysicalReturnTile({required this.code});
  final String code;

  @override
  State<_PhysicalReturnTile> createState() => _PhysicalReturnTileState();
}

class _PhysicalReturnTileState extends State<_PhysicalReturnTile> {
  late Future<int?> _returned = _load();
  bool _busy = false;

  Future<int?> _load() async {
    final db = await _openWorkshop();
    final rows = await db.query('work_orders', columns: ['returned_at'],
        where: 'code = ?', whereArgs: [widget.code]);
    return rows.single['returned_at'] as int?;
  }

  Future<void> _change(int? previous) async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: V370Text(previous == null ? 'Registrar devolución' : 'Quitar devolución registrada'),
        content: V370Text(previous == null
            ? 'Se registrará la devolución física del equipo ahora. El estado de la orden no cambiará.'
            : 'Podés corregir una devolución errónea o indicar que el equipo volvió al taller. El estado no cambiará.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: const V370Text('Volver')),
          TextButton(onPressed: () => Navigator.pop(dialog, true), child: const V370Text('Confirmar')),
        ],
      ),
    );
    if (!mounted || confirmed != true || _busy) return;
    setState(() => _busy = true);
    try {
      final db = await _openWorkshop();
      final updated = await db.update('work_orders', {
        'returned_at': previous == null ? DateTime.now().millisecondsSinceEpoch : null,
      }, where: 'code = ?', whereArgs: [widget.code]);
      if (updated != 1) throw StateError('Orden no encontrada.');
      if (mounted) setState(() => _returned = _load());
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: V370Text('No se pudo guardar la devolución.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<int?>(
    future: _returned,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return ListTile(
          title: const V370Text('No se pudo consultar la devolución'),
          onTap: () => setState(() => _returned = _load()),
        );
      }
      if (snapshot.connectionState != ConnectionState.done) {
        return const ListTile(title: V370Text('Consultando devolución…'));
      }
      final value = snapshot.data;
      final date = value == null ? null : DateTime.fromMillisecondsSinceEpoch(value);
      return ListTile(
        title: const V370Text('Devolución física'),
        subtitle: V370Text(date == null ? 'Sin devolución registrada' :
            'Devuelto · ${MaterialLocalizations.of(context).formatShortDate(date)}'),
        trailing: V370Icon(date == null ? Icons.assignment_return_outlined : Icons.undo,
            color: const Color(0xff00d7e9)),
        onTap: _busy ? null : () => _change(value),
      );
    },
  );
}

// Migration preserves the latest known reason only when its timestamp matches.
Future<void> _addCancellationHistory(Database db) async {
  await db.execute('ALTER TABLE order_status_history ADD COLUMN cancellation_log TEXT');
  final rows = await db.rawQuery("SELECT h.id, o.cancellation_reason, o.cancelled_at FROM order_status_history h JOIN work_orders o ON o.id = h.order_id WHERE h.new_status = 'Cancelado' AND h.changed_at = o.cancelled_at AND o.cancellation_reason IS NOT NULL");
  for (final row in rows) {
    await db.update('order_status_history', {'cancellation_log': jsonEncode([
      {'reason': row['cancellation_reason'], 'at': row['cancelled_at']},
    ])}, where: 'id = ?', whereArgs: [row['id']]);
  }
}

List<Map<String, dynamic>> _cancellationEntries(Object? raw) {
  if (raw is! String) return [];
  try {
    return (jsonDecode(raw) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
  } catch (_) { return []; }
}

String _cancellationHistoryLabel(Map<String, Object?> row) {
  if (row['new_status'] != 'Cancelado') return '';
  final entries = _cancellationEntries(row['cancellation_log']);
  if (entries.isEmpty) return '\nMotivo histórico no registrado';
  return entries.asMap().entries.map((e) {
    final at = e.value['at'];
    final date = at is int ? _planningDisplayDate(at) : '';
    return '\n${e.key == 0 ? 'Motivo' : 'Motivo editado · $date'}: ${e.value['reason']}';
  }).join();
}

class _CancellationInfoCard extends StatefulWidget {
  const _CancellationInfoCard({required this.code, required this.onChanged});
  final String code;
  final VoidCallback onChanged;
  @override
  State<_CancellationInfoCard> createState() => _CancellationInfoCardState();
}

class _CancellationInfoCardState extends State<_CancellationInfoCard> {
  late Future<Map<String, Object?>> _data = _load();
  bool _busy = false;
  Future<Map<String, Object?>> _load() async {
    final db = await _openWorkshop();
    return (await db.query('work_orders', columns: ['cancellation_reason', 'cancelled_at'], where: 'code = ?', whereArgs: [widget.code])).single;
  }
  Future<void> _edit(Map<String, Object?> data) async {
    if (_busy) return;
    var reason = (data['cancellation_reason'] as String? ?? '').trim();
    final result = await showDialog<String>(context: context, builder: (dialog) => StatefulBuilder(builder: (context, refresh) => AlertDialog(
      title: const V370Text('Editar motivo de cancelación'),
      content: TextFormField(initialValue: reason, maxLines: 3, autofocus: true,
        decoration:  InputDecoration(labelText: v370UiNullable('Motivo obligatorio')),
        onChanged: (value) => refresh(() => reason = value.trim())),
      actions: [TextButton(onPressed: () => Navigator.pop(dialog), child: const V370Text('Volver')),
        FilledButton(onPressed: reason.isEmpty ? null : () => Navigator.pop(dialog, reason), child: const V370Text('Guardar'))],
    )));
    if (!mounted || result == null || result == data['cancellation_reason']) return;
    setState(() => _busy = true);
    try {
      final db = await _openWorkshop();
      await db.transaction((txn) async {
        final order = (await txn.query('work_orders', where: 'code = ? AND status = ?', whereArgs: [widget.code, 'Cancelado'])).single;
        final events = await txn.query('order_status_history', where: 'order_id = ? AND new_status = ? AND changed_at = ?', whereArgs: [order['id'], 'Cancelado', order['cancelled_at']], orderBy: 'id DESC', limit: 1);
        if (events.isEmpty) throw StateError('No hay evento de cancelación asociado.');
        final event = events.single;
        final entries = _cancellationEntries(event['cancellation_log']);
        if (entries.isEmpty && order['cancellation_reason'] != null) {
          entries.add({'reason': order['cancellation_reason'], 'at': order['cancelled_at']});
        }
        entries.add({'reason': result, 'at': DateTime.now().millisecondsSinceEpoch});
        await txn.update('order_status_history', {'cancellation_log': jsonEncode(entries)}, where: 'id = ?', whereArgs: [event['id']]);
        await txn.update('work_orders', {'cancellation_reason': result}, where: 'id = ?', whereArgs: [order['id']]);
      });
      if (mounted) { setState(() => _data = _load()); widget.onChanged(); }
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: V370Text('No se pudo editar el motivo. Revisá el historial de cancelación.')));
    } finally { if (mounted) setState(() => _busy = false); }
  }
  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, Object?>>(
    future: _data, builder: (context, snapshot) {
      final data = snapshot.data;
      final reason = data?['cancellation_reason'] as String?;
      final at = data?['cancelled_at'];
      return Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 5), child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: v370UiColor(context, const Color(0xff242831)), borderRadius: BorderRadius.circular(12), border: Border.all(color: v370UiColor(context, const Color(0xff59616f)))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Row(children: [const V370Icon(Icons.cancel_outlined, color: Color(0xffc1cbd8)), const SizedBox(width: 8),
            const Expanded(child: V370Text('Información de cancelación', style: TextStyle(fontWeight: FontWeight.bold))),
            IconButton(tooltip: v370UiNullable('Editar motivo'), onPressed: _busy || data == null || at == null ? null : () => _edit(data), icon: const V370Icon(Icons.edit_outlined, color: Color(0xffaf83f2)), visualDensity: VisualDensity.compact)]),
          V370Text('Motivo de cancelación', style: TextStyle(fontSize: 11, color: v370UiColor(context, const Color(0xffb9c5d2)))),
          V370Text(snapshot.hasError ? 'No se pudo consultar el motivo' : data == null ? 'Consultando…' : (reason?.isNotEmpty == true ? reason! : 'Sin motivo registrado'), maxLines: 3, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 6),
          Row(children: [const V370Icon(Icons.calendar_today_outlined, size: 14, color: Color(0xffe8dfcd)), const SizedBox(width: 6), V370Text(at is int ? _planningDisplayDate(at) : 'Fecha sin registrar', style: const TextStyle(fontSize: 12))]),
        ]),
      ));
    });
}

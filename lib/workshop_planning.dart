part of 'workshop_sample.dart';

Future<void> _addPlanning(Database db) async {
  await db.execute('ALTER TABLE work_orders ADD COLUMN planning_json TEXT');
}

class _CompactTimeCard extends StatelessWidget {
  const _CompactTimeCard({required this.status, required this.duration, required this.fraction});
  final String status, duration;
  final double fraction;
  @override
  Widget build(BuildContext context) {
    v370WatchLanguage(context);
    final color = v370UiColor(context, _v370OrderStatusColor(status));
    final top = switch (status) {
      'Pendiente' => v370UiColor(context, const Color(0xff85414d)),
      'Diagnóstico' => v370UiColor(context, const Color(0xff704e94)),
      'Presupuestado' => v370UiColor(context, const Color(0xff88703d)),
      'Reparación' => v370UiColor(context, const Color(0xff326f85)),
      _ => v370UiColor(context, const Color(0xff387b53)),
    };
    return Container(
      padding: const EdgeInsets.all(7),
      decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [top, v370UiColor(context, const Color(0xff20272f))]), borderRadius: BorderRadius.circular(10), border: Border.all(color: color.withAlpha(190))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(_v370TimeStatusIcon(status), color: color, size: 26),
          const SizedBox(width: 5),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            V370Text((status == 'Entregar' ? 'Listo para entregar' : status == 'Retirado' ? 'Entregado' : status), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: v370UiColor(context, Colors.white))),
            Row(children: [Expanded(child: V370Text(duration, style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: v370UiColor(context, Colors.white)))),
              Container(padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1), decoration: BoxDecoration(border: Border.all(color: color), borderRadius: BorderRadius.circular(12)), child: Text('${(fraction*100).toStringAsFixed(1)}%', style: TextStyle(fontSize: 9, color: v370UiColor(context, Colors.white))))])
          ])),
        ]),
        const SizedBox(height: 7),
        ClipRRect(borderRadius: BorderRadius.circular(5), child: LinearProgressIndicator(minHeight: 7, value: fraction, color: color, backgroundColor: v370UiColor(context, Colors.white24))),
      ]),
    );
  }
}

class _PlanningPanel extends StatefulWidget {
  const _PlanningPanel({required this.code, required this.status});
  final String code, status;
  @override
  State<_PlanningPanel> createState() => _PlanningPanelState();
}
class _PlanningPanelState extends State<_PlanningPanel> {
  late Future<Map<String,dynamic>> _future = _load();
  bool _busy = false;
  Future<Map<String,dynamic>> _load() async {
    final db = await _openWorkshop();
    final row = (await db.query('work_orders', columns: ['planning_json','received_at'], where: 'code = ?', whereArgs: [widget.code])).single;
    final raw = row['planning_json'] as String?;
    return {...(raw == null ? <String,dynamic>{} : Map<String,dynamic>.from(jsonDecode(raw) as Map)), 'received': row['received_at']};
  }
  Future<void> _save(Map<String,dynamic> data) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final db = await _openWorkshop();
      final copy = Map<String,dynamic>.of(data)..remove('received');
      final count = await db.update('work_orders', {'planning_json':jsonEncode(copy)}, where: 'code = ?', whereArgs: [widget.code]);
      if (count != 1) throw StateError('Orden no encontrada');
      v370SyncWorkshopReminders();
      if (mounted) setState(() => _future = _load());
    } catch (error, stack) {
      debugPrint('v370 planificación: $error\n$stack');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: V370Text('No se pudo guardar la planificación.')));
    } finally { if (mounted) setState(() => _busy = false); }
  }
  String _date(int? ms) { if (ms == null) return 'Sin definir'; final d = DateTime.fromMillisecondsSinceEpoch(ms); return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}'; }
  Future<void> _editPlan(Map<String,dynamic> data) async {
    String days = '${data['days'] ?? ''}';

    final result = await showDialog<bool>(context: context, builder: (dialog) => StatefulBuilder(builder: (ctx, refresh) => AlertDialog(title: const V370Text('Planificación'), content: Column(mainAxisSize: MainAxisSize.min, children: [
      TextFormField(initialValue: days, keyboardType: TextInputType.number, decoration:  InputDecoration(labelText: v370UiNullable('Días restantes estimados')), onChanged: (v) => refresh(() => days=v)),
      const V370Text('Ingresá los días naturales de reparación que faltan, sin incluir la espera de repuestos.'),
    ]), actions: [TextButton(onPressed: ()=>Navigator.pop(dialog,false), child: const V370Text('Volver')), TextButton(onPressed: (int.tryParse(days) ?? -1)<0 ? null : ()=>Navigator.pop(dialog,true), child: const V370Text('Guardar'))])));
    if (result==true && mounted) await _save({...data,'days':int.parse(days),'base':_day(DateTime.now()).millisecondsSinceEpoch});
  }
  Future<void> _editWait(Map<String,dynamic> data, List<Map<String,dynamic>> waits, [int? index]) async {
    final old = index==null ? <String,dynamic>{} : waits[index];
    String reason = old['reason'] as String? ?? '';
    String note = old['note'] as String? ?? '';
    bool blocking = old['blocking'] as bool? ?? true;
    DateTime? expected = old['expected']==null ? null : DateTime.fromMillisecondsSinceEpoch(old['expected'] as int);
    String mode = expected == null ? 'days' : 'date';
    String waitInput = '';
    final result=await showDialog<bool>(context: context,builder:(dialog)=>StatefulBuilder(builder:(ctx,refresh)=>AlertDialog(title: V370Text(index==null?'Registrar impedimento':'Editar impedimento'),content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min,children:[
      TextFormField(initialValue:reason,decoration: InputDecoration(labelText:v370UiNullable('Motivo')),onChanged:(v)=>refresh(()=>reason=v)),
      TextFormField(initialValue:note,decoration: InputDecoration(labelText:v370UiNullable('Observación')),onChanged:(v)=>note=v),
      SwitchListTile(title:const V370Text('Bloquea toda la reparación'),value:blocking,onChanged:(v)=>refresh(()=>blocking=v)),
      const SizedBox(height: 12),
      const V370Text('¿Cuándo se resolverá?', style: TextStyle(fontWeight: FontWeight.bold)),
      DropdownButtonFormField<String>(initialValue: mode, items: const [DropdownMenuItem(value: 'days', child: V370Text('En una cantidad de días')), DropdownMenuItem(value: 'date', child: V370Text('En una fecha concreta')), DropdownMenuItem(value: 'unknown', child: V370Text('Todavía no lo sé'))], onChanged: (v) => refresh(() => mode = v ?? 'days')),
      if (mode == 'days') TextFormField(initialValue: waitInput, keyboardType: TextInputType.number, decoration:  InputDecoration(labelText: v370UiNullable('Días de espera desde hoy'), helperText: v370UiNullable('Sin incluir los días de reparación')), onChanged: (v) => refresh(() => waitInput = v)),
      if (mode == 'date') OutlinedButton.icon(icon: const V370Icon(Icons.calendar_today), label: V370Text(expected == null ? 'Elegir fecha' : _date(expected!.millisecondsSinceEpoch)), onPressed: () async { final picked = await showDatePicker(context: ctx, initialDate: expected ?? DateTime.now(), firstDate: DateTime(2000), lastDate: DateTime(2100)); if (picked != null && ctx.mounted) refresh(() => expected = picked); }),

    ])),actions:[TextButton(onPressed:()=>Navigator.pop(dialog,false),child:const V370Text('Volver')),TextButton(onPressed:reason.trim().isEmpty || (mode == 'days' && ((int.tryParse(waitInput) ?? -1) < 0 || (int.tryParse(waitInput) ?? 0) > 3650)) || (mode == 'date' && expected == null) ? null:()=>Navigator.pop(dialog,true),child:const V370Text('Guardar'))])));
    if(result!=true||!mounted)return;
    if (mode == 'unknown') expected = null;
    if (mode == 'days') { final now = DateTime.now(); expected = DateTime(now.year, now.month, now.day + int.parse(waitInput)); }
    final entry=<String,dynamic>{...old,'reason':reason.trim(),'note':note,'blocking':blocking,'expected':expected?.millisecondsSinceEpoch,'start':old['start']??DateTime.now().millisecondsSinceEpoch,'changes':[...((old['changes'] as List?)??[]),if(index!=null) (Map<String,dynamic>.of(old)..remove('changes'))]};
    if(index==null){waits.add(entry);}else{waits[index]=entry;}
    await _save({...data,'waits':waits});
  }
  @override
  Widget build(BuildContext context)=>FutureBuilder<Map<String,dynamic>>(future:_future,builder:(context,snapshot){
    if(snapshot.hasError)return TextButton(onPressed:()=>setState(()=>_future=_load()),child:const V370Text('No se pudo cargar. Reintentar'));
    if(!snapshot.hasData)return const LinearProgressIndicator();
    final data=snapshot.data!;
    final waits=((data['waits'] as List?)??[]).map((e)=>Map<String,dynamic>.from(e as Map)).toList();
    final active=waits.where((w)=>w['end']==null).toList();
    final closed=['Cancelado','Retirado','Entregar'].contains(widget.status);
    final days = data['days'] as int?;
    final today = _day(DateTime.now());
    final base = _day(DateTime.fromMillisecondsSinceEpoch(data['base'] as int? ?? today.millisecondsSinceEpoch));
    final blocking = active.where((w) => w['blocking'] == true).toList();
    final unknown = active.any((w) => w['expected'] == null);
    final expired = active.any((w) => w['expected'] != null && _day(DateTime.fromMillisecondsSinceEpoch(w['expected'] as int)).isBefore(today));
    DateTime latest = base;
    DateTime partial = base;
    for (final w in active) {
      if (w['expected'] == null) continue;
      final date = _day(DateTime.fromMillisecondsSinceEpoch(w['expected'] as int));
      if (w['blocking'] == true && date.isAfter(latest)) latest = date;
      if (date.isAfter(partial)) partial = date;
    }
    for (final w in waits.where((w) => w['end'] != null && w['blocking'] == true)) {
      final end = _day(DateTime.fromMillisecondsSinceEpoch(w['end'] as int));
      if (end.isAfter(latest)) latest = end;
    }
    DateTime? forecast = days == null || unknown ? null : DateTime(latest.year, latest.month, latest.day + days);
    if (forecast != null && partial.isAfter(forecast)) forecast = partial;
    final waitDays = math.max(0, _calendarDays(today, latest));
    final remaining = forecast == null ? null : math.max(0, _calendarDays(today, forecast));
    final situation = closed ? 'No activa' : blocking.isNotEmpty ? 'En espera' : active.isNotEmpty ? 'Activa · parcial' : 'Activa';
    final cyan = v370UiColor(context, const Color(0xff57d7f5)), amber = v370UiColor(context, const Color(0xffffd166)), violet = v370UiColor(context, const Color(0xffc69aff));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [Expanded(child: _metric(Icons.hourglass_top, 'Situación actual', situation, blocking.isNotEmpty ? amber : v370UiColor(context, const Color(0xff6be6a0)))), const SizedBox(width: 6), Expanded(child: _metric(Icons.calendar_today_outlined, 'Finalización prevista', closed ? 'No activa' : _date(forecast?.millisecondsSinceEpoch), cyan))]),
      const SizedBox(height: 6),
      Row(children: [Expanded(child: _metric(Icons.schedule, 'Espera restante', closed ? '—' : blocking.any((w) => w['expected'] == null) ? 'Sin definir' : '$waitDays días', amber)), const SizedBox(width: 6), Expanded(child: _metric(Icons.build_outlined, 'Reparación restante', days == null ? 'Sin definir' : '$days días', cyan, onTap: _busy ? null : () => _editPlan(data)))]),
      const SizedBox(height: 6),
      if (!closed && remaining != null && !expired) ...[
        Row(children: [
          if (waitDays > 0) Expanded(child: _segment('Espera', '$waitDays días', amber, Icons.hourglass_top)),
          if (waitDays > 0) const SizedBox(width: 6),
          Expanded(child: _segment('Reparación', '$days días', cyan, Icons.build_outlined)),
        ]),
        const SizedBox(height: 6),
      ],
      if (!closed) Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: v370UiColor(context, const Color(0xff292635)), borderRadius: BorderRadius.circular(9), border: Border.all(color: v370UiColor(context, const Color(0xff786194)))),
        child: Row(children: [
          V370Icon(Icons.event_available_outlined, color: violet, size: 26),
          const SizedBox(width: 8),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            V370Text('Tiempo total previsto', style: TextStyle(color: violet, fontSize: 13, fontWeight: FontWeight.w600)),
            V370Text(waitDays > 0 ? 'Espera + reparación' : 'Reparación restante', style: TextStyle(color: v370UiColor(context, const Color(0xffc5cbd4)), fontSize: 11)),
          ])),
          const SizedBox(width: 6),
          V370Text(remaining == null || expired ? 'Sin definir' : '$remaining días', style: TextStyle(color: v370UiColor(context, Colors.white), fontSize: remaining == null || expired ? 13 : 23, fontWeight: FontWeight.bold)),
        ]),
      ),
      if (!closed && (unknown || expired || days == null)) Padding(padding: const EdgeInsets.all(6), child: V370Text(expired ? 'Previsión de impedimento vencida. Revisar; no se amplía automáticamente.' : unknown ? 'Agregá los días de espera desde el menú del impedimento (Editar).' : 'Definí los días restantes de reparación.', style: TextStyle(fontSize: 11, color: amber))),
      Align(alignment: Alignment.centerRight, child: TextButton.icon(onPressed: _busy ? null : () => _editPlan(data), icon: V370Icon(Icons.edit_calendar, size: 18, color: violet), label: V370Text('Editar planificación', style: TextStyle(fontSize: 12, color: v370UiColor(context, const Color(0xffe8dfcd)))))),
      Container(padding: const EdgeInsets.all(6), decoration: BoxDecoration(border: Border.all(color: v370UiColor(context, const Color(0xff35424d))), borderRadius: BorderRadius.circular(10)), child: Column(children: [
        Row(children: [V370Icon(Icons.inventory_2_outlined, color: violet, size: 17), const SizedBox(width: 5), Expanded(child: Text('Impedimentos (${active.length})', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold))), OutlinedButton(onPressed: _busy ? null : () => _editWait(data, waits), style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 6), minimumSize: const Size(0, 30), foregroundColor: cyan, side: BorderSide(color: cyan)), child: const V370Text('+ Agregar impedimento', style: TextStyle(fontSize: 10)))]),
        for (var i=0; i<waits.length; i++) Padding(padding: const EdgeInsets.only(top: 5), child: Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4), decoration: BoxDecoration(color: v370UiColor(context, const Color(0xff202932)), borderRadius: BorderRadius.circular(8), border: Border.all(color: v370UiColor(context, const Color(0xff35424d)))), child: Row(children: [
          V370Icon(waits[i]['end'] == null ? Icons.inventory_2_outlined : Icons.check_circle_outline, color: i.isEven ? violet : cyan, size: 20), const SizedBox(width: 5),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(waits[i]['reason'] as String, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: v370UiColor(context, Colors.white))), V370Text(waits[i]['blocking'] == true ? 'Bloqueante' : 'Parcial', style: TextStyle(fontSize: 11, color: v370UiColor(context, const Color(0xffc5cbd4))))])),
          const SizedBox(width: 4), Column(crossAxisAlignment: CrossAxisAlignment.start, children: [V370Text(waits[i]['end'] == null ? 'Previsión' : 'Resuelto', style: TextStyle(fontSize: 11, color: v370UiColor(context, const Color(0xffc5cbd4)))), Text(_date((waits[i]['end'] ?? waits[i]['expected']) as int?), style: TextStyle(fontSize: 12, color: v370UiColor(context, Colors.white)))]),
          const SizedBox(width: 5), Container(padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3), decoration: BoxDecoration(border: Border.all(color: waits[i]['end'] == null ? amber : cyan), borderRadius: BorderRadius.circular(12)), child: V370Text(waits[i]['end'] == null ? 'En espera' : 'Resuelto', style: TextStyle(fontSize: 9, color: waits[i]['end'] == null ? amber : cyan))),
          PopupMenuButton<String>(enabled: !_busy, padding: EdgeInsets.zero, iconSize: 17, constraints: const BoxConstraints(minWidth: 120), onSelected: (action) async { if (action == 'edit') { await _editWait(data, waits, i); return; } if (action == 'delete') {
            final confirmed = await showDialog<bool>(context: context, builder: (dialog) => AlertDialog(
              title: const V370Text('Eliminar impedimento'),
              content: const V370Text('¿Querés eliminar este impedimento? Se actualizará la planificación de la orden.'),
              actions: [TextButton(onPressed: () => Navigator.pop(dialog, false), child: const V370Text('Volver')), TextButton(onPressed: () => Navigator.pop(dialog, true), child: V370Text('Eliminar', style: TextStyle(color: v370UiColor(context, const Color(0xffFF6675)))))],
            ));
            if (confirmed != true || !mounted) return;
            final updated = List<Map<String,dynamic>>.of(waits)..removeAt(i);
            await _save({...data, 'waits': updated});
            return;
          } final w = waits[i]; waits[i] = {...w, 'end': w['end'] == null ? DateTime.now().millisecondsSinceEpoch : null, 'changes': [...((w['changes'] as List?) ?? []), (Map<String,dynamic>.of(w)..remove('changes'))]}; await _save({...data, 'waits': waits}); }, itemBuilder: (_) => [const PopupMenuItem(value: 'edit', child: V370Text('Editar impedimento')), PopupMenuItem(value: 'resolve', child: V370Text(waits[i]['end'] == null ? 'Marcar como resuelto' : 'Reabrir')), PopupMenuItem(value: 'delete', child: Row(children: [V370Icon(Icons.delete_outline, color: Color(0xffFF6675)), SizedBox(width: 8), V370Text('Eliminar impedimento', style: TextStyle(color: v370UiColor(context, const Color(0xffFF6675))))]))]),
        ]))),
      ])),
    ]);
  });
  DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);
  int _calendarDays(DateTime a, DateTime b) => DateTime.utc(b.year,b.month,b.day).difference(DateTime.utc(a.year,a.month,a.day)).inDays;
  Widget _metric(IconData icon, String label, String value, Color color, {VoidCallback? onTap}) => InkWell(
    onTap: onTap, borderRadius: BorderRadius.circular(8),
    child: Container(height: 70, padding: const EdgeInsets.all(7),
      decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color.alphaBlend(color.withAlpha(20), v370UiColor(context, const Color(0xff242d36))), v370UiColor(context, const Color(0xff20272f))]), borderRadius: BorderRadius.circular(8), border: Border.all(color: v370UiColor(context, const Color(0xff3b4854)))),
      child: Row(children: [V370Icon(icon, size: 24, color: color), const SizedBox(width: 6), Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [V370Text(label, style: TextStyle(fontSize: 11, color: v370UiColor(context, const Color(0xffc5cbd4)))), const SizedBox(height: 3), V370Text(value, maxLines: 2, style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: v370UiColor(context, Colors.white)))]))]),
    ),
  );
  Widget _segment(String label, String value, Color color, IconData icon) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9),
    decoration: BoxDecoration(color: Color.alphaBlend(color.withAlpha(18), v370UiColor(context, const Color(0xff242d36))), border: Border.all(color: color.withAlpha(125)), borderRadius: BorderRadius.circular(8)),
    child: Column(children: [Row(mainAxisAlignment: MainAxisAlignment.center, children: [V370Icon(icon, size: 16, color: color), const SizedBox(width: 5), Flexible(child: V370Text(label, style: TextStyle(fontSize: 12, color: color)))]), const SizedBox(height: 4), V370Text(value, style: TextStyle(fontSize: 20, color: v370UiColor(context, Colors.white), fontWeight: FontWeight.bold))]),
  );
}

String _planningDisplayDate(int ms) { final d = DateTime.fromMillisecondsSinceEpoch(ms); return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}'; }

// Indicador derivado: no modifica estados ni fechas guardadas.
({String kind, String label, Color color})? _planningAttention(Map<String, Object?> row) {
  final status = _normalizarEstadoOrden(row['status'] as String);
  if (const ['Entregar', 'Retirado', 'Cancelado'].contains(status)) return null;
  DateTime day(DateTime d) => DateTime(d.year, d.month, d.day);
  DateTime fromMs(int ms) => day(DateTime.fromMillisecondsSinceEpoch(ms));
  final today = day(DateTime.now());
  try {
    final raw = row['planning_json'] as String?;
    final data = raw == null ? <String, dynamic>{} : Map<String, dynamic>.from(jsonDecode(raw) as Map);
    final waits = ((data['waits'] as List?) ?? []).map((w) => Map<String, dynamic>.from(w as Map));
    final active = waits.where((w) => w['end'] == null);
    final base = fromMs(data['base'] as int? ?? today.millisecondsSinceEpoch);
    var latest = base;
    var partial = base;
    for (final w in waits) {
      final ms = (w['end'] ?? w['expected']) as int?;
      if (ms == null) continue;
      final date = fromMs(ms);
      if (w['blocking'] == true && date.isAfter(latest)) latest = date;
      if (w['end'] == null && date.isAfter(partial)) partial = date;
    }
    final days = data['days'] as int?;
    final unknown = active.any((w) => w['expected'] == null);
    DateTime? forecast = days == null || unknown ? null : DateTime(latest.year, latest.month, latest.day + days);
    if (forecast != null && partial.isAfter(forecast)) forecast = partial;
    if (forecast != null && forecast.isBefore(today)) {
      final late = DateTime.utc(today.year, today.month, today.day).difference(DateTime.utc(forecast.year, forecast.month, forecast.day)).inDays;
      return (kind: 'overdue', label: 'Demorada · $late ${late == 1 ? 'día' : 'días'}', color: const Color(0xffFF6675));
    }
    if (active.any((w) => w['expected'] != null && fromMs(w['expected'] as int).isBefore(today))) {
      return (kind: 'wait', label: 'Impedimento vencido', color: const Color(0xffFFD166));
    }
    if (forecast == null) return (kind: 'unplanned', label: unknown ? 'Espera sin previsión' : 'Sin planificación', color: const Color(0xffC69AFF));
    if (forecast == today) return (kind: 'today', label: 'Vence hoy', color: const Color(0xffFFD166));
    return (kind: 'ontrack', label: 'Dentro del plazo', color: const Color(0xff6BE6A0));
  } catch (error) {
    debugPrint('v370 indicador de planificación: $error');
    return (kind: 'unplanned', label: 'Revisar planificación', color: const Color(0xffC69AFF));
  }
}

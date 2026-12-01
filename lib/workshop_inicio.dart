part of 'workshop_sample.dart';

class WorkshopInicio extends StatefulWidget {
  const WorkshopInicio({super.key, this.agendaOnly = false});

  final bool agendaOnly;

  @override
  State<WorkshopInicio> createState() => _WorkshopInicioState();
}

class _WorkshopInicioState extends State<WorkshopInicio>
    with WidgetsBindingObserver {
  Color get _cyan => v370UiColor(context, const Color(0xff00cbe7));
  Color get _purple => v370UiColor(context, const Color(0xffc9a6f2));
  Color get _red => v370UiColor(context, const Color(0xffff676f));
  Color get _whatsapp => v370UiColor(context, const Color(0xff66bd88));
  Color get _ink => v370UiColor(context, const Color(0xffedf1f6));
  Color get _surface => v370UiColor(context, const Color(0xff1c232d));
  Color get _outline => v370UiColor(context, const Color(0xff303b49));
  DateTime? _day;
  Timer? _midnight;
  Timer? _planningRefresh;
  bool _saving = false;
  late Future<List<Map<String, Object?>>> _orders = _readOrders();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _scheduleDayChange();
    _planningRefresh = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _midnight?.cancel();
    _planningRefresh?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _scheduleDayChange();
      _reload();
    }
  }

  void _scheduleDayChange() {
    _midnight?.cancel();
    final now = DateTime.now();
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    _midnight = Timer(tomorrow.difference(now), () {
      if (!mounted) return;
      _reload();
      _scheduleDayChange();
    });
  }

  void _reload() {
    setState(() {
      _orders = _readOrders();
    });
  }

  Future<void> _refresh() async {
    _reload();
    try {
      await _orders;
    } catch (_) {
      // FutureBuilder muestra el error y permite reintentar.
    }
  }

  Future<void> _chooseDay() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final day = await showDatePicker(
      context: context,
      initialDate: _day ?? today,
      firstDate: DateTime(today.year - 5),
      lastDate: DateTime(today.year + 5),
      helpText: v370Tr(context, 'Elegir día de agenda'),
    );
    if (!mounted || day == null) return;
    setState(() => _day = DateUtils.isSameDay(day, today) ? null : day);
    _reload();
  }

  bool _tracksPickup(Map<String, Object?> order) =>
      order['status'] != 'Retirado' &&
      (order['status'] != 'Cancelado' || _pendingCancelledReturn(order));

  String? _attentionDestination(Map<String, Object?> order) {
    if (!_tracksPickup(order)) return null;
    final pickup = (order['pickup_date'] as String?)?.trim() ?? '';
    final date = DateTime.tryParse(pickup);
    final today = _pickupDayKey(DateTime.now());
    if (date != null && _pickupDayKey(date).compareTo(today) < 0) {
      return 'overdue';
    }
    if (order['status'] == 'Entregar' && pickup.isEmpty) return 'pickup';
    if (_needsContact(order)) return 'contact';
    return null;
  }

  Future<void> _openOrder(Map<String, Object?> order, {bool fromAttention = false}) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => _OrderDetails(
        order: order,
        attentionTarget: fromAttention ? _attentionDestination(order) : null,
      )),
    );
    if (mounted) _reload();
  }

  Future<void> _openAttentionGroup(String group) async {
    await Navigator.of(context).push<void>(MaterialPageRoute<void>(
      builder: (_) => _WorkshopRecords(
        title: 'Órdenes', section: 'Órdenes', initialGroup: group,
      ),
    ));
    if (mounted) _reload();
  }

  Widget _attentionSummary(List<Map<String, Object?>> orders) {
    const groups = [
      ('Demoradas', 'Órdenes demoradas', Icons.access_time, Color(0xffFF6675)),
      ('Impedimentos vencidos', 'Impedimentos vencidos', Icons.warning_amber_rounded, Color(0xffFFD166)),
      ('Sin planificación', 'Sin planificación', Icons.edit_calendar, Color(0xffC69AFF)),
      ('Pendientes de devolución', 'Pendientes de devolución', Icons.assignment_return_outlined, Color(0xffE7C6A5)),
    ];
    return _panel(child: Column(
      children: [
        for (var i = 0; i < groups.length; i++) ...[
          if (i > 0) Divider(height: 1, color: _outline),
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(groups[i].$3, color: v370UiColor(context, groups[i].$4), size: 22),
            title: V370Text(groups[i].$2, style: const TextStyle(fontSize: 13)),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              Text('${orders.where((row) => _matchesAttentionGroup(row, groups[i].$1)).length}',
                style: TextStyle(color: v370UiColor(context, groups[i].$4), fontSize: 19, fontWeight: FontWeight.w700)),
              const SizedBox(width: 8),
              const V370Icon(Icons.chevron_right, size: 18),
            ]),
            onTap: () => _openAttentionGroup(groups[i].$1),
          ),
        ],
      ],
    ));
  }

  Future<void> _notify(Map<String, Object?> order) async {
    setState(() => _saving = true);
    try {
      await _saveCustomerNotice(order['code'] as String);
      if (mounted) _reload();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: V370Text('No se pudo registrar el aviso.')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  bool _needsContact(Map<String, Object?> order) =>
      order['status'] == 'Entregar' && order['customer_notified_at'] == null;

  Widget _panel({required Widget child, Color? accent}) {
    final panel = Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: accent == null ? _outline : accent.withValues(alpha: 0.48)),
      ),
      child: Material(type: MaterialType.transparency, child: child),
    );
    if (accent == null) return panel;
    return ClipRRect(
      borderRadius: BorderRadius.circular(15),
      child: Stack(
        children: [
          panel,
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: 4,
            child: IgnorePointer(child: ColoredBox(color: accent)),
          ),
        ],
      ),
    );
  }

  Future<void> _openWhatsApp(String phone) async {
    final number = phone.replaceAll(RegExp(r'[\s().-]'), '');
    if (!RegExp(r'^\+[1-9][0-9]{5,14}$').hasMatch(number)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: V370Text('Incluí + y el código de país en el teléfono.'),
        ),
      );
      return;
    }
    await _SupplierContactDetails._open(
      context,
      Uri.https('wa.me', '/${number.substring(1)}'),
    );
  }

  Widget _agendaCard(
    Map<String, Object?> order, {
    required String today,
    required bool contact,
    required DateTime? pickup,
  }) {
    final overdue =
        pickup != null && _pickupDayKey(pickup).compareTo(today) < 0;
    final pickupToday = pickup != null && _pickupDayKey(pickup) == today;
    final dateLabel = pickup == null
        ? ''
        : '${pickup.day}/${pickup.month}/${pickup.year}';
    final title = overdue
        ? '${v370Tr(context, 'Entrega vencida · pactada para el')} $dateLabel'
        : pickupToday
        ? 'Retiro pactado para hoy'
        : pickup != null
        ? '${v370Tr(context, 'Retiro pactado')} · $dateLabel'
        : 'Listo para entregar';
    // Seguimiento hasta el retiro.
    final notified =
        order['status'] == 'Entregar' && order['customer_notified_at'] != null;
    final accent = overdue
        ? _red
        : pickupToday
        ? _purple
        : contact
        ? v370UiColor(context, const Color(0xffeeb85d))
        : v370UiColor(context, const Color(0xff707b8b));

    final phone = (order['customer_phone'] as String?)?.trim() ?? '';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: _panel(
        accent: accent,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                V370Icon(Icons.inventory_2_outlined, color: accent, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: V370Text(
                    title,
                    style: TextStyle(
                      color: overdue ? _red : _ink,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Icon(Icons.circle, size: 7, color: accent),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 3,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${order['customer']}'),
                      if (phone.isNotEmpty)
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(phone),
                            IconButton(
                              tooltip: v370Tr(context, 'Abrir WhatsApp'),
                              onPressed: _saving
                                  ? null
                                  : () => _openWhatsApp(phone),
                              icon: FaIcon(
                                FontAwesomeIcons.whatsapp,
                                color: _whatsapp,
                                size: 18,
                              ),
                            ),
                          ],
                        )
                      else
                        const V370Text('Sin teléfono registrado'),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: Text(
                    '${order['model']}',
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      color: _ink,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            if (contact)
              V370Text(
                'Contacto pendiente',
                style: TextStyle(color: v370UiColor(context, const Color(0xffeeb85d))),
              ),
            if (notified)
              V370Text(
                '✓ Cliente avisado',
                style: TextStyle(color: v370UiColor(context, const Color(0xff81dba6))),
              ),
            if (notified && pickup == null) const V370Text('Sin fecha de retiro'),

            Wrap(
              spacing: 6,
              children: [
                OutlinedButton.icon(
                  onPressed: _saving ? null : () => _openOrder(order),
                  icon: const V370Icon(Icons.receipt_long_outlined, size: 16),
                  label: const V370Text('Ver orden'),
                ),
                if (phone.isNotEmpty)
                  TextButton(
                    onPressed: _saving
                        ? null
                        : () => _openDialer(context, phone),
                    child: const V370Text('Llamar'),
                  ),
                if (contact)
                  TextButton(
                    onPressed: _saving ? null : () => _notify(order),
                    child: const V370Text('Cliente avisado'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _metric(int count, String label, IconData icon, Color accent) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 15),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: _outline),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(11),
            ),
            child: V370Icon(icon, color: accent, size: 21),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$count', style: TextStyle(
                  color: _ink, fontSize: 24, fontWeight: FontWeight.w800,
                  height: 1.05,
                )),
                const SizedBox(height: 4),
                V370Text(label, maxLines: 2, style: TextStyle(
                  color: v370UiColor(context, const Color(0xffa5b2c3)), fontSize: 11.5,
                )),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionHeading(IconData icon, String title, Color accent,
      {String? count}) {
    return Row(
      children: [
        Container(
          width: 31,
          height: 31,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.13),
            borderRadius: BorderRadius.circular(9),
          ),
          child: V370Icon(icon, color: accent, size: 18),
        ),
        const SizedBox(width: 10),
        Expanded(child: V370Text(title, style: TextStyle(
          color: _ink, fontSize: 17, fontWeight: FontWeight.w700,
        ))),
        if (count != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Text(count, style: TextStyle(
              color: accent, fontSize: 12, fontWeight: FontWeight.w700,
            )),
          ),
      ],
    );
  }

  String _displayStatus(Object? status) {
    switch (status) {
      case 'Retirado': return 'Entregado';
      case 'Entregar': return 'Listo para entregar';
      default: return '${status ?? ''}';
    }
  }

  @override
  Widget build(BuildContext context) {
    v370WatchLanguage(context);
    return FutureBuilder<List<Map<String, Object?>>>(
      future: _orders,
      builder: (context, snapshot) {
        final all = snapshot.data ?? const <Map<String, Object?>>[];
        final today = _pickupDayKey(DateTime.now());
        final date = _pickupDayKey(_day ?? DateTime.now());
        final isToday = date == today;
        final overdue =
            all.where((row) {
              final pickup = row['pickup_date'] as String?;
              return _tracksPickup(row) &&
                  pickup != null &&
                  DateTime.tryParse(pickup) != null &&
                  pickup.compareTo(today) < 0;
            }).toList()..sort(
              (a, b) => (a['pickup_date'] as String).compareTo(
                b['pickup_date'] as String,
              ),
            );
        final pickups = all.where(
          (row) => row['pickup_date'] == date && _tracksPickup(row),
        );
        // Una alerta se deriva siempre de los datos actuales, nunca se guarda
        // como estado independiente. Al resolver una causa desaparece en _reload.
        String? attentionReason(Map<String, Object?> row) {
          if (!_tracksPickup(row)) return null;
          final pickup = (row['pickup_date'] as String?)?.trim() ?? '';
          final isOverdue = pickup.isNotEmpty &&
              DateTime.tryParse(pickup) != null &&
              pickup.compareTo(today) < 0;
          if (isOverdue) return 'Entrega vencida';
          if (_needsContact(row)) return 'Contacto pendiente';
          if (row['status'] == 'Entregar' && pickup.isEmpty) {
            return 'Listo para entregar sin retiro programado';
          }
          return null;
        }

        Color attentionColor(String reason) {
          if (reason == 'Entrega vencida') return _red;
          return v370UiColor(context, const Color(0xffeeb85d));
        }

        final attention = all.where((row) => attentionReason(row) != null)
            .toList()
          ..sort((a, b) {
            int priority(Map<String, Object?> row) =>
                attentionReason(row) == 'Entrega vencida' ? 0 :
                attentionReason(row) == 'Contacto pendiente' ? 1 : 2;
            return priority(a).compareTo(priority(b));
          });
        final overdueCodes =
            overdue.map((row) => row['code']).toSet();
        final attentionCodes =
            attention.map((row) => row['code']).toSet();

        final contacts = isToday
            ? all.where(
                (row) =>
                    row['status'] == 'Entregar' &&
                    row['pickup_date'] != today &&
                    !overdueCodes.contains(row['code']) &&
                    !attentionCodes.contains(row['code']),
              )
            : const <Map<String, Object?>>[];
        // Una sola tarjeta por codigo de orden.
        final agendaCodes = <Object?>{};
        final agenda = <Map<String, Object?>>[
          if (isToday) ...overdue,
          ...pickups,
          ...contacts,
        ].where((row) => agendaCodes.add(row['code'])).toList();

        // Evitar repetir en Atencion requerida una orden
        // que ya aparece en la agenda.
        attention.removeWhere(
          (row) => agendaCodes.contains(row['code']),
        );
        final todayPickups = all
            .where(
              (row) =>
                  row['pickup_date'] == today && _tracksPickup(row),
            )
            .length;
        final active = all.where((row) => !const {'Retirado', 'Cancelado', 'Entregar'}.contains(row['status'])).length;
        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                         child: CustomPaint(
                           painter: _AgendaShoulder(
                             v370UiColor(context, const Color(0xff1c2028)),
                             v370UiColor(context, const Color(0xff303641)),
                           ),
                           child: Padding(
                             padding: const EdgeInsets.fromLTRB(12, 12, 16, 12),
                             child: _sectionHeading(
                               Icons.calendar_month_outlined,
                               isToday ? 'Agenda de hoy' : 'Agenda', _cyan,
                             ),
                           ),
                         ),
                       ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: _chooseDay,
                        icon: const V370Icon(Icons.expand_more, size: 17),
                        label: V370Text(_day == null
                            ? 'Hoy' : '${_day!.day}/${_day!.month}'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _ink,
                          side: BorderSide(color: _outline),
                          backgroundColor: _surface,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 10),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (snapshot.hasError)
                    OutlinedButton(
                      onPressed: _reload,
                      child: const V370Text('No se pudo leer Agenda. Reintentar'),
                    )
                  else if (!snapshot.hasData)
                    const Center(child: CircularProgressIndicator())
                  else if (agenda.isEmpty)
                    Card(
                      child: ListTile(
                        leading: const V370Icon(Icons.event_available_outlined),
                        title: V370Text(
                          isToday
                              ? 'No hay pendientes para hoy.'
                              : 'No hay retiros pactados para ese día.',
                        ),
                      ),
                    )
                  else
                    for (final order in agenda)
                      _agendaCard(
                        order,
                        today: today,
                        contact: _needsContact(order),
                        pickup: DateTime.tryParse(
                          order['pickup_date'] as String? ?? '',
                        ),
                      ),
                ],
              ),
              if (!widget.agendaOnly &&
                  !snapshot.hasError &&
                  snapshot.hasData) ...[
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _metric(
                        active,
                        'Órdenes activas',
                        Icons.build_outlined,
                        _cyan,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _metric(
                        todayPickups,
                        'Retiros de hoy',
                        Icons.inventory_2_outlined,
                        _purple,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                _sectionHeading(Icons.priority_high,
                    'Atención requerida', v370UiColor(context, const Color(0xffFFAD62))),
                const SizedBox(height: 8),
                _attentionSummary(all),
                const SizedBox(height: 20),
                _sectionHeading(Icons.layers_outlined,
                    'Últimas órdenes', _cyan),
                const SizedBox(height: 8),
                for (final order in all.take(3)) ...[
                  _panel(
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: V370Icon(Icons.phone_android_outlined,
                        color: _cyan),
                      title: Text("${order['code']} · ${order['model']}",
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: V370Text(_displayStatus(order['status']),
                        style: TextStyle(color: v370UiColor(context, const Color(0xffa5b2c3)))),
                      trailing: const V370Icon(Icons.chevron_right),
                      onTap: () => _openOrder(order),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                if (attention.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  _sectionHeading(Icons.inventory_2_outlined, 'Seguimiento de retiros', _purple, count: '${attention.length}'),
                  const SizedBox(height: 8),
                  for (final order in attention) ...[
                    _panel(
                      accent: attentionColor(attentionReason(order)!),
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: V370Icon(Icons.notification_important_outlined,
                            color: attentionColor(attentionReason(order)!)),
                        title: Text("${order['code']} · ${order['customer']}"),
                        subtitle: V370Text(attentionReason(order)!),
                        trailing: const V370Icon(Icons.chevron_right),
                        onTap: () => _openOrder(order, fromAttention: true),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                ],
              ],
            ],
          ),
        );
      },
    );
  }
}

class _AgendaShoulder extends CustomPainter {
  const _AgendaShoulder(this.fill, this.stroke);
  final Color fill;
  final Color stroke;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width < 2 || size.height < 4) return;
    final outline = Path()
      ..moveTo(0.5, 0.5)
      ..lineTo(size.width * 0.70, 0.5)
      ..lineTo(size.width - 0.5, size.height * 0.68)
      ..lineTo(size.width - 0.5, size.height - 0.5)
      ..lineTo(0.5, size.height - 0.5)
      ..close();
    canvas.drawPath(outline, Paint()..color = fill);
    canvas.drawPath(
      outline,
      Paint()
        ..color = stroke
        ..strokeWidth = 1
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _AgendaShoulder oldDelegate) => oldDelegate.fill != fill || oldDelegate.stroke != stroke;
}

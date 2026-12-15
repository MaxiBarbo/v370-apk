import 'v370_notification_preferences.dart';
import 'v370_reminder_coordinator.dart';
import 'v370_reminder_sync.dart';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'dart:async' show Timer, unawaited;
import 'dart:typed_data';
import 'dart:convert';
import 'dart:math' as math;

import 'package:archive/archive.dart' show Archive, ArchiveFile, ZipEncoder;
import 'package:flutter/material.dart';

import 'v370_icon_colors.dart';
import 'v370_localization.dart';

import 'package:flutter/services.dart'
    show Clipboard, ClipboardData, MethodChannel;
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:pdf/pdf.dart' show PdfColor;
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:sqflite/sqflite.dart';
import 'package:url_launcher/url_launcher.dart';

import 'v370_customer_uid.dart';
import 'v370_order_code.dart';
import 'v370_order_label.dart';
import 'v370_order_qr.dart';
import 'v370_web_inquiry_store.dart';
import 'v370_public_tracking.dart';
import 'v370_public_tracking_panel.dart';
import 'v370_tracking_short_code.dart';
import 'v370_public_tracking_outbox.dart';
import 'v370_public_tracking_backup.dart';
import 'v370_tracking_profile.dart';
import 'v370_public_tracking_sync.dart';
import 'v370_web_customer_link.dart';
import 'v370_web_intake.dart';
import 'orden_soc.dart';
import 'velo_azul.dart' show v370UiColor;

part 'workshop_finance.dart';
part 'workshop_frp.dart';
part 'workshop_inicio.dart';
part 'workshop_backup.dart';
part 'workshop_export.dart';
part 'workshop_tracking.dart';
part 'workshop_planning.dart';
part 'workshop_inventory.dart';
part 'workshop_order_parts.dart';
part 'workshop_order_label.dart';
part 'workshop_order_qr.dart';

String _normalizarEstadoOrden(String estado) {
  switch (estado) {
    case 'DiagnÃ³stico':
      return 'Diagnóstico';
    case 'ReparaciÃ³n':
      return 'Reparación';
    default:
      return estado;
  }
}

// Paleta unica para los siete estados. Se conserva el valor interno de SQLite.
Color _v370OrderStatusColor(String status) =>
    switch (_normalizarEstadoOrden(status)) {
      'Pendiente' => const Color(0xFFFF6675),
      'Diagnóstico' => const Color(0xFFC69AFF),
      'Presupuestado' => const Color(0xFFFFD166),
      'Reparación' => const Color(0xFF57D7F5),
      'Entregar' => const Color(0xFF6BE6A0),
      'Retirado' => const Color(0xFF729BFF),
      _ => const Color(0xFFC1CBD8),
    };

IconData _v370TimeStatusIcon(String status) =>
    switch (_normalizarEstadoOrden(status)) {
      'Pendiente' => Icons.schedule_outlined,
      'Diagnóstico' => Icons.search,
      'Presupuestado' => Icons.receipt_long_outlined,
      'Reparación' => Icons.build_outlined,
      'Entregar' => Icons.inventory_2_outlined,
      'Retirado' => Icons.check_circle_outline,
      _ => Icons.cancel_outlined,
    };

Future<void> _addFollowUpNotes(Database db) async {
  await db.execute('ALTER TABLE work_orders ADD COLUMN follow_up_notes TEXT');
}

Future<void> _addContactDetails(Database db) async {
  await db.execute('ALTER TABLE customers ADD COLUMN address TEXT');
  await db.execute(
    'ALTER TABLE suppliers ADD COLUMN active INTEGER NOT NULL DEFAULT 1',
  );
  await db.execute('ALTER TABLE suppliers ADD COLUMN warranty_days INTEGER');
  for (final key in _supplierFields.keys) {
    if (key != 'warranty_days') {
      await db.execute('ALTER TABLE suppliers ADD COLUMN $key TEXT');
    }
  }
}

@visibleForTesting
Future<Database> openWorkshopForTesting({required String databasePath}) =>
    _openWorkshop(databasePath: databasePath);

Future<Database> openWorkshopAuditDatabase() async {
  final directory = await getDatabasesPath();
  return _openWorkshop(databasePath: '$directory/v370_aud002_test.db');
}

Future<WebInquiryStore> openWorkshopWebInquiryStore() async =>
    WebInquiryStore(await _openWorkshop());

Future<V370TrackingOutbox> openWorkshopTrackingOutbox() async =>
    V370TrackingOutbox(await _openWorkshop());

Future<Database> _openWorkshop({String? databasePath}) async {
  return openDatabase(
    databasePath ?? '${await getDatabasesPath()}/v370_workshop.db',
    version: 40,
    onUpgrade: (db, oldVersion, newVersion) async {
      if (oldVersion < 19) {
        await _createDeviceFrp(db);
      } else if (oldVersion < 20) {
        await db.execute(
          'ALTER TABLE device_frp ADD COLUMN processor_soc TEXT',
        );
      }
      if (oldVersion < 2) await _createStatusHistory(db);
      if (oldVersion < 3) await _addCustomerNotice(db);
      if (oldVersion < 4) await _addPickupDate(db);
      if (oldVersion < 5) await _addCustomerPhone(db);
      if (oldVersion < 6) await _createOrderSequence(db);
      if (oldVersion < 7) await _createBudgets(db);
      if (oldVersion < 8) await _createCatalog(db);
      if (oldVersion < 9) await _createOrderPhotos(db);
      if (oldVersion < 10) await _addCustomerEmail(db);
      if (oldVersion < 11) await _addBudgetQuantity(db);
      if (oldVersion < 12) await _addDeviceFields(db);
      if (oldVersion < 13) await _addReceptionFields(db);
      if (oldVersion < 14) await _createStockMovements(db);
      if (oldVersion < 15) await _addOrderFinance(db);
      if (oldVersion < 16) await _addPaidOrders(db);
      if (oldVersion < 17) await _addFollowUpNotes(db);
      if (oldVersion < 18) await _addContactDetails(db);
      if (oldVersion < 21) await _addFrpWorkflow(db);
      if (oldVersion < 22) await _addBackupIds(db);
      if (oldVersion < 24) {
        await db.execute('ALTER TABLE customers ADD COLUMN sync_uid TEXT');
        await db.execute(
          'CREATE UNIQUE INDEX IF NOT EXISTS idx_customers_sync_uid ON customers(sync_uid)',
        );
      }
      if (oldVersion < 23) {
        await db.execute(
          'ALTER TABLE work_orders ADD COLUMN work_performed TEXT',
        );
      }
      if (oldVersion < 25) await _addOrderTracking(db);
      if (oldVersion < 26) await _addPlanning(db);
      if (oldVersion < 27) await _addCancellationHistory(db);
      if (oldVersion < 28) await _addInventoryFields(db);
      if (oldVersion < 29) await _addOrderParts(db);
      if (oldVersion < 30) await _addBudgetPartLink(db);
      if (oldVersion < 31) await _removeLegacyZeroPartConcepts(db);
      if (oldVersion < 32) await _addPickupMinutes(db);
      if (oldVersion < 33) await _migrateOrderCodes(db);
      if (oldVersion < 34) await WebInquiryStore.create(db);
      if (oldVersion < 35) await WebInquiryCustomerLink.migrate(db);
      if (oldVersion < 36) await WebInquiryStore.migrateLocalActions(db);
      if (oldVersion < 37) await V370PublicTracking.migrate(db);
      if (oldVersion < 38) await V370TrackingOutbox.migrate(db);
      if (oldVersion < 39) {
        await V370ProfileOutbox.migrate(db);
      }
      if (oldVersion < 40) await WebIntake.migrate(db);
    },
    onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
    onCreate: (db, version) async {
      await _createStatusHistory(db);
      await db.execute('''
        CREATE TABLE customers (
          id INTEGER PRIMARY KEY,
          name TEXT NOT NULL,
          sync_uid TEXT UNIQUE
        )
      ''');
      await db.execute('''
        CREATE TABLE devices (
          id INTEGER PRIMARY KEY,
          customer_id INTEGER NOT NULL REFERENCES customers(id),
          model TEXT NOT NULL
        )
      ''');
      await _createDeviceFrp(db);
      await db.execute('''
        CREATE TABLE work_orders (
          id INTEGER PRIMARY KEY,
          device_id INTEGER NOT NULL REFERENCES devices(id),
          code TEXT NOT NULL UNIQUE,
          issue TEXT NOT NULL,
          status TEXT NOT NULL
        )
      ''');
      await _addFrpWorkflow(db);
      await _addCustomerNotice(db);
      await _addPickupDate(db);
      await _addPickupMinutes(db);
      await _addCustomerPhone(db);
      await _createOrderSequence(db);
      await _createBudgets(db);
      await _addBudgetQuantity(db);
      await _addDeviceFields(db);
      await _addReceptionFields(db);
      await _createCatalog(db);
      await _addInventoryFields(db);
      await _createStockMovements(db);
      await _addOrderParts(db);
      await _createOrderPhotos(db);
      await _addCustomerEmail(db);
      await _addOrderFinance(db);
      await _addBudgetPartLink(db);
      await _addPaidOrders(db);
      await _addContactDetails(db);
      await _addFollowUpNotes(db);
      await _addBackupIds(db);
      await db.execute(
        'ALTER TABLE work_orders ADD COLUMN work_performed TEXT',
      );
      await _addOrderTracking(db);
      await _addCancellationHistory(db);
      await _addPlanning(db);
      await WebInquiryStore.create(db);
      await WebInquiryCustomerLink.migrate(db);
      await V370PublicTracking.migrate(db);
      await V370TrackingOutbox.migrate(db);
      await V370ProfileOutbox.migrate(db);
      await WebIntake.migrate(db);
    },
  );
}

Future<List<Map<String, Object?>>> _readOrders({String? code}) async {
  final db = await _openWorkshop();
  return db.rawQuery(
    '''
    SELECT o.code, o.issue, o.status, TRIM(COALESCE(d.brand || ' ', '') || d.model) AS model, c.name AS customer, o.pickup_date, o.pickup_minutes, o.customer_notified_at, c.id AS customer_id, c.phone AS customer_phone, o.received_at, o.planning_json, o.returned_at,
           o.agreed_cents,
           EXISTS (
             SELECT 1 FROM budgets b
             WHERE b.order_id = o.id
           ) AS has_budget,
           (
             SELECT MAX(h.changed_at)
             FROM order_status_history h
             WHERE h.order_id = o.id
               AND h.new_status = 'Presupuestado'
           ) AS budget_followup_at
    FROM work_orders o
    JOIN devices d ON d.id = o.device_id
    JOIN customers c ON c.id = d.customer_id
    WHERE (? IS NULL OR o.code = ?)
    ORDER BY o.id DESC
  ''',
    [code, code],
  );
}

Future<bool> openWorkshopOrderDetails(BuildContext context, String code) async {
  final orders = await _readOrders(code: V370OrderCode.normalize(code) ?? code);

  if (orders.isEmpty || !context.mounted) {
    return false;
  }

  await Navigator.of(context).push<void>(
    MaterialPageRoute<void>(builder: (_) => _OrderDetails(order: orders.first)),
  );

  return true;
}

class WorkshopSampleLink extends StatelessWidget {
  const WorkshopSampleLink({super.key, required this.section});

  final String section;

  @override
  Widget build(BuildContext context) {
    v370WatchLanguage(context);
    final (title, subtitle, icon) = switch (section) {
      'Clientes' => (
        'Cartera del taller',
        'Consultá el cliente y su equipo',
        Icons.people_outline,
      ),
      'Órdenes' => (
        'Reparaciones registradas',
        'Consultá la orden y su estado',
        Icons.receipt_long_outlined,
      ),
      _ => (
        'Actividad del taller',
        'Consultá las reparaciones recientes',
        Icons.build_outlined,
      ),
    };

    return Card(
      child: ListTile(
        leading: V370Icon(icon, color: Theme.of(context).colorScheme.primary),
        title: V370Text(title),
        subtitle: V370Text(subtitle),
        trailing: const V370Icon(Icons.chevron_right),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => _WorkshopRecords(title: title, section: section),
          ),
        ),
      ),
    );
  }
}

// La devolución física es independiente del estado de cancelación.
bool _pendingCancelledReturn(Map<String, Object?> row) =>
    _normalizarEstadoOrden(row['status'] as String) == 'Cancelado' &&
    row['returned_at'] == null;

// Clasificación compartida entre Inicio y los filtros de órdenes.
bool _matchesAttentionGroup(Map<String, Object?> row, String group) {
  return switch (group) {
    'Demoradas' => _planningAttention(row)?.kind == 'overdue',
    'Impedimentos vencidos' => _planningAttention(row)?.kind == 'wait',
    'Sin planificación' => _planningAttention(row)?.kind == 'unplanned',
    'Pendientes de devolución' => _pendingCancelledReturn(row),
    _ => false,
  };
}

class _WorkshopRecords extends StatefulWidget {
  const _WorkshopRecords({
    required this.title,
    required this.section,
    this.initialGroup = 'Todas',
  });

  final String initialGroup;

  final String title;
  final String section;

  @override
  State<_WorkshopRecords> createState() => _WorkshopRecordsState();
}

class _WorkshopRecordsState extends State<_WorkshopRecords> {
  late Future<List<Map<String, Object?>>> _orders;
  final _searchController = TextEditingController();
  String _searchText = '';
  String? _statusFilter;
  late String _groupFilter = widget.initialGroup;
  Timer? _attentionTimer;
  Future<List<Map<String, Object?>>> _loadRows() =>
      widget.section == 'Clientes' ? _readCustomers() : _readOrders();

  bool _qrOpen = false;

  Future<void> _scanOrder() async {
    if (_qrOpen) return;
    _qrOpen = true;
    FocusScope.of(context).unfocus();
    try {
      final order = await Navigator.of(context).push<Map<String, Object?>>(
        MaterialPageRoute(builder: (_) => const _OrderQrScanner()),
      );
      if (!mounted || order == null) return;
      // Read the current row again: no filters or search text affect QR lookup.
      final code = order['code'] as String;
      final opened = await openWorkshopOrderDetails(context, code);
      if (!mounted) return;
      if (!opened) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: V370Text('No se encontró la orden en este dispositivo.'),
          ),
        );
      }
      setState(() => _orders = _loadRows());
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: V370Text('No se pudo consultar la orden. Reintentá.'),
          ),
        );
      }
    } finally {
      _qrOpen = false;
    }
  }

  Future<void> _startOrderFromList() async {
    final customer = await Navigator.of(context).push<Map<String, Object?>>(
      MaterialPageRoute(builder: (_) => const _OrderCustomerPicker()),
    );
    if (!mounted || customer == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => _CustomerDetails(customer: customer)),
    );
    if (mounted) {
      setState(() {
        _orders = _loadRows();
      });
    }
  }

  Future<void> _addCustomer() async {
    final saved = await showDialog<Map<String, Object?>>(
      context: context,
      builder: (_) => const _NewCustomerDialog(),
    );
    if (mounted && saved != null) {
      setState(() {
        _orders = _loadRows();
      });
    }
  }

  @override
  void initState() {
    super.initState();
    _orders = _loadRows();
    if (widget.section != 'Clientes') {
      _attentionTimer = Timer.periodic(const Duration(seconds: 30), (_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void dispose() {
    _attentionTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    v370WatchLanguage(context);
    final isCustomers = widget.section == 'Clientes';

    // Encabezado SoC del listado de ordenes.
    final page = Scaffold(
      backgroundColor: Colors.transparent,
      appBar: !isCustomers
          ? OrdenSocHeader(
              title: const V370Text('Órdenes'),
              showSectionMenu: false,
              headerActions: const [],
              actions: [
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: IconButton(
                    tooltip: v370UiNullable('Nueva orden'),
                    onPressed: _startOrderFromList,
                    icon: const V370Icon(Icons.add),
                  ),
                ),
              ],
            )
          : OrdenSocHeader(
              // Estilo de Cartera del taller.
              title: V370Text(widget.title),
              showBackButton: true,
              showSectionMenu: false,
              headerActions: [
                IconButton(
                  tooltip: v370UiNullable('Nuevo cliente'),
                  onPressed: _addCustomer,
                  icon: const V370Icon(Icons.person_add_outlined),
                ),
              ],
            ),
      body: FutureBuilder<List<Map<String, Object?>>>(
        future: _orders,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: OutlinedButton(
                onPressed: () => setState(() {
                  _orders = _loadRows();
                }),
                child: const V370Text('Error al leer SQLite. Reintentar'),
              ),
            );
          }

          final orders = snapshot.data;
          if (orders == null) {
            return const Center(child: CircularProgressIndicator());
          }
          final visibleOrders = orders.where((row) {
            if (!isCustomers) {
              final status = _normalizarEstadoOrden(row['status'] as String);
              if (_statusFilter != null && status != _statusFilter) {
                return false;
              }
              // Los grupos son filtros de vista, no estados de SQLite.
              final matchesGroup = switch (_groupFilter) {
                'En proceso' => const {
                  'Pendiente',
                  'Diagnóstico',
                  'Presupuestado',
                  'Reparación',
                }.contains(status),
                'Demoradas' ||
                'Impedimentos vencidos' ||
                'Sin planificación' ||
                'Pendientes de devolución' => _matchesAttentionGroup(
                  row,
                  _groupFilter,
                ),
                'Listas' => status == 'Entregar',
                'Entregadas' => status == 'Retirado',
                'Canceladas' => status == 'Cancelado',
                _ => true,
              };
              if (!matchesGroup) return false;
            }
            final fields = isCustomers
                ? [row['customer'], row['customer_phone']]
                : [row['code'], row['customer'], row['model']];
            final normalizedSearch = V370OrderCode.normalize(_searchText);
            if (!isCustomers &&
                normalizedSearch != null &&
                row['code'] == normalizedSearch) {
              return true;
            }
            return fields.any(
              (value) =>
                  value?.toString().toLowerCase().contains(_searchText) ??
                  false,
            );
          }).toList();
          if (orders.isEmpty && isCustomers) {
            return const Center(child: V370Text('Todavía no hay clientes.'));
          }

          final search = TextField(
            controller: _searchController,
            decoration: InputDecoration(
              prefixIcon: const V370Icon(Icons.search),

              border: const OutlineInputBorder(),
              filled: isCustomers ? true : null,
              fillColor: isCustomers
                  ? v370UiColor(context, const Color(0xff20242b))
                  : null,

              isDense: !isCustomers,
              labelText: v370UiNullable(
                isCustomers ? 'Buscar por nombre o teléfono' : 'Buscar órdenes',
              ),
              hintText: v370UiNullable(
                isCustomers ? null : 'Código, cliente o equipo',
              ),
            ),
            onChanged: (value) =>
                setState(() => _searchText = value.trim().toLowerCase()),
          );

          // Alta fidelidad: solo cambia la presentación del listado de órdenes.
          // Los filtros, las consultas SQLite y la navegación siguen intactos.
          if (!isCustomers) {
            final cyan = v370UiColor(context, const Color(0xFF20D8EF));
            final violet = v370UiColor(context, const Color(0xFFB8A0E8));
            final panel = v370UiColor(context, const Color(0xFF1B222C));
            final border = v370UiColor(context, const Color(0xFF34404B));
            return Stack(
              children: [
                ListView(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 96),
                  children: [
                    V370Text(
                      'Gestión de órdenes de servicio',
                      style: TextStyle(
                        fontSize: 12,
                        color: v370UiColor(context, const Color(0xFF9EAAB8)),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _searchController,
                            decoration: InputDecoration(
                              hintText: v370UiNullable(
                                'Buscar orden, cliente o equipo',
                              ),
                              prefixIcon: V370Icon(Icons.search, color: cyan),
                              filled: true,
                              fillColor: panel,
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                vertical: 12,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onChanged: (value) => setState(
                              () => _searchText = value.trim().toLowerCase(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: panel,
                            border: Border.all(color: border),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: IconButton(
                            tooltip: v370Tr(context, 'Escanear orden'),
                            onPressed: _scanOrder,
                            icon: Icon(Icons.qr_code_scanner, color: violet),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    // Filtros adaptables: todos visibles, sin desplazamiento horizontal.
                    Wrap(
                      spacing: 7,
                      runSpacing: 0,
                      children: [
                        for (final group in const [
                          'Todas',
                          'En proceso',
                          'Listas',
                          'Entregadas',
                          'Canceladas',
                          'Demoradas',
                          'Impedimentos vencidos',
                          'Sin planificación',
                          'Pendientes de devolución',
                        ])
                          ChoiceChip(
                            label: V370Text(
                              group,
                              style: const TextStyle(fontSize: 11),
                            ),
                            selected: _groupFilter == group,
                            selectedColor:
                                Theme.of(context).brightness == Brightness.light
                                ? const Color(0xffd8eef3)
                                : cyan,
                            backgroundColor: panel,
                            labelStyle: TextStyle(
                              color: _groupFilter == group
                                  ? const Color(0xFF07141B)
                                  : v370UiColor(
                                      context,
                                      const Color(0xFFCFD8E1),
                                    ),
                            ),
                            onSelected: (_) =>
                                setState(() => _groupFilter = group),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        V370Icon(Icons.filter_list, color: violet, size: 18),
                        const SizedBox(width: 7),
                        const V370Text(
                          'Estado',
                          style: TextStyle(fontSize: 12),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              isExpanded: true,
                              isDense: true,
                              value: _statusFilter ?? 'Todos',
                              dropdownColor: panel,
                              style: TextStyle(
                                fontSize: 12,
                                color: v370UiColor(
                                  context,
                                  const Color(0xFFE6EDF3),
                                ),
                              ),
                              items: [
                                for (final value in [
                                  'Todos',
                                  ..._OrderDetailsState._statuses,
                                ])
                                  DropdownMenuItem(
                                    value: value,
                                    child: V370Text(
                                      value == 'Retirado'
                                          ? 'Entregado'
                                          : value == 'Entregar'
                                          ? 'Listo para entregar'
                                          : value,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                              onChanged: (value) => setState(
                                () => _statusFilter = value == 'Todos'
                                    ? null
                                    : value,
                              ),
                            ),
                          ),
                        ),
                        Text(
                          '${visibleOrders.length} de ${orders.length}',
                          style: TextStyle(
                            fontSize: 11,
                            color: v370UiColor(
                              context,
                              const Color(0xFF9EAAB8),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (visibleOrders.isEmpty)
                      const Card(
                        child: ListTile(
                          leading: V370Icon(Icons.search_off),
                          title: V370Text('Sin órdenes que coincidan'),
                          subtitle: V370Text(
                            'Probá con otra búsqueda o filtro.',
                          ),
                        ),
                      ),
                    for (final order in visibleOrders)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 9),
                        child: Material(
                          color: panel,
                          borderRadius: BorderRadius.circular(13),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(13),
                            onTap: () async {
                              await Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => _OrderDetails(order: order),
                                ),
                              );
                              if (!mounted) return;
                              setState(() {
                                _orders = _loadRows();
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                border: Border.all(color: border, width: .8),
                                borderRadius: BorderRadius.circular(13),
                              ),
                              child: Row(
                                children: [
                                  V370Icon(
                                    Icons.phone_android,
                                    color: cyan,
                                    size: 23,
                                  ),
                                  const SizedBox(width: 11),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${order['code']}',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 13,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          '${order['model']}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          '${order['customer']}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: v370UiColor(
                                              context,
                                              const Color(0xFFA7B2C0),
                                            ),
                                          ),
                                        ),
                                        if (_planningAttention(order)
                                            case final alert?) ...[
                                          const SizedBox(height: 5),
                                          V370Text(
                                            alert.label,
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                              color: v370UiColor(
                                                context,
                                                alert.color,
                                              ),
                                            ),
                                          ),
                                        ],
                                        if (_pendingCancelledReturn(order)) ...[
                                          const SizedBox(height: 5),
                                          V370Text(
                                            'Pendiente de devolución',
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                              color: v370UiColor(
                                                context,
                                                const Color(0xffE7C6A5),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 5),
                                  _OrderStatusBadge(
                                    status: _normalizarEstadoOrden(
                                      order['status'] as String,
                                    ),
                                  ),
                                  const SizedBox(width: 3),
                                  const V370Icon(
                                    Icons.chevron_right,
                                    color: Color(0xFF8D9BA9),
                                    size: 18,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            );
          }

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Chip(
                    label: V370Text(
                      isCustomers
                          ? 'Clientes registrados: ${orders.length}'
                          : 'Órdenes totales: ${orders.length}',
                    ),
                  ),
                ),
              ),
              if (!isCustomers && visibleOrders.length != orders.length)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    'Mostrando ${visibleOrders.length} de ${orders.length}',
                  ),
                ),
              if (!isCustomers)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final group in const [
                        'Todas',
                        'En proceso',
                        'Listas',
                        'Entregadas',
                        'Canceladas',
                      ])
                        ChoiceChip(
                          label: V370Text(group),
                          selected: _groupFilter == group,
                          onSelected: (_) =>
                              setState(() => _groupFilter = group),
                        ),
                    ],
                  ),
                ),
              if (isCustomers)
                search
              else
                LayoutBuilder(
                  builder: (context, constraints) {
                    final status = DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: _statusFilter ?? 'Todos',
                      decoration: InputDecoration(
                        labelText: v370UiNullable('Estado'),
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: [
                        for (final value in [
                          'Todos',
                          ..._OrderDetailsState._statuses,
                        ])
                          DropdownMenuItem(
                            value: value,
                            child: V370Text(
                              value,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (value) => setState(
                        () => _statusFilter = value == 'Todos' ? null : value,
                      ),
                    );
                    if (constraints.maxWidth < 320 ||
                        MediaQuery.textScalerOf(context).scale(14) > 18) {
                      return Column(
                        children: [search, const SizedBox(height: 8), status],
                      );
                    }
                    return Row(
                      children: [
                        Expanded(flex: 3, child: search),
                        const SizedBox(width: 8),
                        Expanded(flex: 2, child: status),
                      ],
                    );
                  },
                ),
              const SizedBox(height: 12),
              V370Text(
                isCustomers
                    ? '${visibleOrders.length} clientes'
                    : '${visibleOrders.length} órdenes',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              if (visibleOrders.isEmpty)
                Card(
                  child: ListTile(
                    leading: const V370Icon(Icons.search_off),
                    title: V370Text(
                      isCustomers
                          ? 'Sin clientes que coincidan'
                          : 'Sin órdenes que coincidan',
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const V370Text('Probá con otra búsqueda o filtro.'),
                        if (!isCustomers && _searchText.isNotEmpty)
                          TextButton(
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchText = '');
                            },
                            child: const V370Text('Limpiar búsqueda'),
                          ),
                      ],
                    ),
                  ),
                ),

              for (final (index, order) in visibleOrders.indexed)
                Card(
                  color: isCustomers
                      ? v370UiColor(context, const Color(0xff20242b))
                      : null,
                  elevation: isCustomers ? 0 : null,
                  margin: isCustomers ? const EdgeInsets.only(bottom: 8) : null,
                  clipBehavior: isCustomers ? Clip.antiAlias : null,
                  child: Stack(
                    children: [
                      if (isCustomers)
                        Positioned(
                          left: 0,
                          top: 0,
                          bottom: 0,
                          width: 5,
                          // Acento alternado de Cartera.
                          child: ColoredBox(
                            color: index.isEven
                                ? v370UiColor(context, const Color(0xff09ccea))
                                : v370UiColor(context, const Color(0xffdd99f7)),
                          ),
                        ),
                      ListTile(
                        leading: V370Icon(
                          isCustomers
                              ? Icons.person_outline
                              : Icons.phone_android,
                        ),
                        title: Text(
                          (isCustomers ? order['customer'] : order['model'])
                              as String,
                        ),
                        subtitle: V370Text(
                          isCustomers
                              ? (order['customer_phone'] as String? ??
                                    'Sin teléfono registrado')
                              : '${order['code']} · ${order['customer']}',
                        ),
                        trailing: isCustomers
                            ? IconButton(
                                tooltip: v370UiNullable('Eliminar cliente'),
                                icon: const V370Icon(
                                  Icons.delete_outline,
                                  color: Color(0xFFFF6675),
                                ),
                                onPressed: () => _deleteWorkshopRecord(
                                  context,
                                  _DeleteTarget.customer,
                                  order['customer_id']!,
                                  onDeleted: () {
                                    if (mounted) {
                                      setState(() {
                                        _orders = _loadRows();
                                      });
                                    }
                                  },
                                ),
                              )
                            : _OrderStatusBadge(
                                status: _normalizarEstadoOrden(
                                  order['status'] as String,
                                ),
                              ),
                        onTap: () async {
                          await Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => isCustomers
                                  ? _CustomerDetails(customer: order)
                                  : _OrderDetails(order: order),
                            ),
                          );
                          if (!mounted) return;
                          setState(() {
                            _orders = _loadRows();
                          });
                        },
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
    return OrdenSocBackdrop(child: page);
  }
}

class _OrderDetails extends StatefulWidget {
  const _OrderDetails({required this.order, this.attentionTarget});

  final String? attentionTarget;

  final Map<String, Object?> order;

  @override
  State<_OrderDetails> createState() => _OrderDetailsState();
}

class _OrderDetailsState extends State<_OrderDetails> {
  final GlobalKey _attentionSectionKey = GlobalKey();
  bool _attentionHighlight = true;
  bool _attentionScrollScheduled = false;
  Timer? _attentionHighlightTimer;

  @override
  void dispose() {
    _attentionHighlightTimer?.cancel();
    super.dispose();
  }

  void _scrollToAttention() {
    if (_attentionScrollScheduled || widget.attentionTarget == null) return;
    _attentionScrollScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final targetContext = _attentionSectionKey.currentContext;
      if (targetContext == null) return;
      Scrollable.ensureVisible(
        targetContext,
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeInOut,
        alignment: 0.12,
      );
      _attentionHighlightTimer = Timer(const Duration(seconds: 5), () {
        if (mounted) setState(() => _attentionHighlight = false);
      });
    });
  }

  late Future<String?> _workPerformed = _loadOrderText('work_performed');
  late Future<String?> _observation = _loadOrderText('follow_up_notes');

  void _setOrderText(bool work, Future<String?> value) {
    setState(() {
      if (work) {
        _workPerformed = value;
      } else {
        _observation = value;
      }
    });
  }

  Future<String?> _loadOrderText(String column) async {
    final db = await _openWorkshop();
    final rows = await db.query(
      'work_orders',
      columns: [column],
      where: 'code = ?',
      whereArgs: [widget.order['code']],
    );
    return rows.single[column] as String?;
  }

  Future<void> _editObservation(String? previous, bool work) async {
    final form = GlobalKey<FormState>();
    var text = previous ?? '';
    final result = await showDialog<String>(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
        title: V370Text(
          work
              ? 'Trabajo realizado'
              : (previous == null
                    ? 'Agregar observación'
                    : 'Editar observación'),
        ),
        content: Form(
          key: form,
          child: TextFormField(
            initialValue: text,
            autofocus: true,
            minLines: 3,
            maxLines: 8,
            keyboardType: TextInputType.multiline,
            decoration: InputDecoration(
              labelText: v370UiNullable(
                work ? 'Trabajo realizado' : 'Observaciones de seguimiento',
              ),
            ),
            onChanged: (value) => text = value,
            validator: (value) => (value ?? '').trim().isEmpty
                ? work
                      ? v370UiLabel('Ingresá el trabajo realizado.')
                      : v370UiLabel('Ingresá una observación.')
                : null,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(),
            child: const V370Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) {
                Navigator.of(dialog).pop(text.trim());
              }
            },
            child: const V370Text('Guardar'),
          ),
        ],
      ),
    );
    if (!mounted || result == null || result == previous) return;
    await _saveObservation(previous, result, work);
  }

  Future<void> _deleteObservation(String previous, bool work) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: V370Text(
          work ? 'Borrar trabajo realizado' : 'Borrar observación',
        ),
        content: V370Text(
          work
              ? 'Se borrará el trabajo realizado de esta orden.'
              : 'Se borrará el texto de seguimiento de esta orden.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(false),
            child: const V370Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialog).pop(true),
            child: V370Text(
              'Borrar',
              style: TextStyle(
                color: v370UiColor(context, const Color(0xFFFF6675)),
              ),
            ),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    await _saveObservation(previous, null, work);
  }

  Future<void> _saveObservation(
    String? previous,
    String? value,
    bool work,
  ) async {
    final column = work ? 'work_performed' : 'follow_up_notes';
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final db = await _openWorkshop();
      final updated = await db.update(
        'work_orders',
        {column: value},
        where: 'code = ? AND $column IS ?',
        whereArgs: [widget.order['code'], previous],
      );
      if (!mounted) return;
      if (updated != 1) {
        _setOrderText(
          work,
          _loadOrderText(work ? 'work_performed' : 'follow_up_notes'),
        );
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: V370Text('La orden cambió. Revisá el texto y reintentá.'),
          ),
        );
        return;
      }
      _setOrderText(work, Future<String?>.value(value));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: V370Text('No se pudo guardar el texto.')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _observationCard({bool work = false}) => Card(
    child: FutureBuilder<String?>(
      future: work ? _workPerformed : _observation,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const LinearProgressIndicator();
        }
        if (snapshot.hasError) {
          return ListTile(
            title: const V370Text('No se pudo cargar el texto.'),
            subtitle: const V370Text('Tocá para reintentar.'),
            onTap: () => _setOrderText(
              work,
              _loadOrderText(work ? 'work_performed' : 'follow_up_notes'),
            ),
          );
        }
        final text = snapshot.data;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListTile(
              title: V370Text(
                work ? 'Trabajo realizado' : 'Observaciones de seguimiento',
              ),
              subtitle: V370Text(
                text ?? (work ? 'Sin trabajo registrado' : 'Sin observaciones'),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Wrap(
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: _saving
                        ? null
                        : () => _editObservation(text, work),
                    child: V370Text(text == null ? 'Agregar' : 'Editar'),
                  ),
                  if (text != null)
                    TextButton(
                      onPressed: _saving
                          ? null
                          : () => _deleteObservation(text, work),
                      child: V370Text(
                        'Borrar',
                        style: TextStyle(
                          color: v370UiColor(context, const Color(0xFFFF6675)),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    ),
  );

  Future<void> _editReportedIssue() async {
    final form = GlobalKey<FormState>();
    var input = _reportedIssue;

    final issue = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        backgroundColor: v370UiColor(context, const Color(0xff22272f)),
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: v370UiColor(context, const Color(0xff454b55)),
          ),
        ),
        title: const V370Text('Editar problema informado'),
        content: Form(
          key: form,
          child: TextFormField(
            initialValue: _reportedIssue,
            autofocus: true,
            minLines: 2,
            maxLines: 5,
            decoration: InputDecoration(
              labelText: v370UiNullable('Descripción'),
              border: OutlineInputBorder(),
            ),
            onChanged: (value) => input = value,
            validator: (value) => (value ?? '').trim().isEmpty
                ? v370UiLabel('Ingresá una descripción.')
                : null,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const V370Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) {
                Navigator.of(dialogContext).pop(input.trim());
              }
            },
            child: const V370Text('Guardar'),
          ),
        ],
      ),
    );

    if (!mounted || issue == null || issue == _reportedIssue || _saving) {
      return;
    }

    setState(() => _saving = true);
    try {
      final db = await _openWorkshop();
      final updated = await db.update(
        'work_orders',
        {'issue': issue},
        where: 'code = ?',
        whereArgs: [widget.order['code']],
      );

      if (updated != 1) {
        throw StateError('La orden ya no está disponible.');
      }
      if (mounted) setState(() => _reportedIssue = issue);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: V370Text('No se pudo guardar la descripción.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  static const _statuses = [
    'Pendiente',
    'Diagnóstico',
    'Presupuestado',
    'Reparación',
    'Entregar',
    'Retirado',
    'Cancelado',
  ];

  late String _status = _normalizarEstadoOrden(
    widget.order['status'] as String,
  );
  late String _reportedIssue = widget.order['issue'] as String;
  bool _saving = false;
  int _detailTab = 0;
  late Future<List<Map<String, Object?>>> _detailHistory = _readStatusHistory(
    _code,
  );

  late var _finance = _loadFinance();

  String get _code => widget.order['code'] as String;

  Future<String?> _loadPublicTrackingCode() async {
    final db = await _openWorkshop();
    final rows = await db.rawQuery(
      'SELECT t.public_code FROM order_public_tracking t '
      'JOIN work_orders o ON o.id = t.order_id WHERE o.code = ?',
      [_code],
    );
    return rows.isEmpty ? null : rows.single['public_code'] as String;
  }

  Future<_OrderFinance> _loadFinance() async {
    final db = await _openWorkshop();
    return _readOrderFinance(db, _code);
  }

  Future<void> _acceptBudget(_OrderFinance finance) async {
    final total = finance.quoted!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: V370Text(
          finance.agreed == null
              ? 'Aceptar presupuesto'
              : 'Actualizar importe acordado',
        ),
        content: V370Text(
          '${finance.agreed == null ? '' : 'Importe anterior: ${_money(finance.agreed!)}\n'}'
          'Importe nuevo: ${_money(total)}\n'
          '${total < finance.received ? 'Cobrado en exceso' : 'Saldo pendiente'}: ${_money((total - finance.received).abs())}\n\n'
          'Los pagos registrados se conservan. Si cambia el importe, se desmarca Cobrado sin eliminar pagos.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(false),
            child: const V370Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialog).pop(true),
            child: const V370Text('Aceptar'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    await _updateFinance((txn, current) async {
      if (current != finance || current.quoted != total) {
        throw StateError('El presupuesto cambió. Revisá el importe.');
      }
      if (current.agreed != total) await _clearPaidMarker(txn, current.id);
      await txn.update(
        'work_orders',
        {'agreed_cents': total},
        where: 'id = ?',
        whereArgs: [current.id],
      );
    });
  }

  Future<void> _editRecordedPayment(_OrderFinance finance) async {
    if (_saving) return;

    final List<Map<String, Object?>> deposits;
    try {
      final db = await _openWorkshop();
      deposits = await db.query(
        'order_payments',
        columns: ['id', 'amount_cents', 'received_at', 'is_deposit'],
        where: 'order_id = ?',
        whereArgs: [finance.id],
        orderBy: 'received_at DESC, id DESC',
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: V370Text('No se pudieron leer los pagos.')),
        );
      }
      return;
    }
    if (!mounted || deposits.isEmpty || _saving) return;

    final deposit = deposits.length == 1
        ? deposits.single
        : await showDialog<Map<String, Object?>>(
            context: context,
            builder: (dialog) => SimpleDialog(
              title: const V370Text('Elegí el pago o seña que querés editar'),
              children: [
                for (final row in deposits)
                  SimpleDialogOption(
                    onPressed: () => Navigator.of(dialog).pop(row),
                    child: V370Text(
                      '${_displayDate(DateTime.fromMillisecondsSinceEpoch(row['received_at'] as int))}'
                      ' · ${row['is_deposit'] == 1 ? 'Seña' : 'Cobro'} · ${_money(row['amount_cents'] as int)}',
                    ),
                  ),
              ],
            ),
          );
    if (!mounted || deposit == null || _saving) return;

    final previous = deposit['amount_cents'] as int;
    final form = GlobalKey<FormState>();
    var input =
        '${previous ~/ 100},'
        '${(previous % 100).toString().padLeft(2, '0')}';

    final corrected = await showDialog<int>(
      context: context,
      builder: (dialog) => AlertDialog(
        backgroundColor: v370UiColor(context, const Color(0xff22272f)),
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: v370UiColor(context, const Color(0xff454b55)),
          ),
        ),
        title: V370Text(
          deposit['is_deposit'] == 1 ? 'Editar seña' : 'Editar cobro',
        ),
        content: Form(
          key: form,
          child: TextFormField(
            initialValue: input,
            autofocus: true,
            decoration: InputDecoration(
              labelText: v370UiNullable('Importe en pesos'),
              helperText: v370UiNullable('La corrección desmarca Cobrado.'),
              helperMaxLines: 2,
            ),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (value) => input = value,
            validator: (value) {
              final cents = _parseAmount(value ?? '');
              if (cents == null || cents <= 0) {
                return v370UiLabel('Ingresá un importe válido.');
              }
              return null;
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(),
            child: const V370Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) {
                Navigator.of(dialog).pop(_parseAmount(input));
              }
            },
            child: const V370Text('Guardar corrección'),
          ),
        ],
      ),
    );

    if (!mounted || corrected == null || corrected == previous) return;
    await _updateFinance((txn, current) async {
      await _clearPaidMarker(txn, current.id);

      final updated = await txn.update(
        'order_payments',
        {'amount_cents': corrected},
        where:
            'id = ? AND order_id = ? AND amount_cents = ? AND received_at = ?',
        whereArgs: [
          deposit['id'],
          current.id,
          previous,
          deposit['received_at'],
        ],
      );
      if (updated != 1) {
        throw StateError('El pago cambió. Volvé a abrirlo para editarlo.');
      }
    });
  }

  Future<void> _deleteRecordedPayment(_OrderFinance finance) async {
    if (_saving) return;

    final List<Map<String, Object?>> deposits;
    try {
      final db = await _openWorkshop();
      deposits = await db.query(
        'order_payments',
        columns: ['id', 'amount_cents', 'received_at', 'is_deposit'],
        where: 'order_id = ?',
        whereArgs: [finance.id],
        orderBy: 'received_at DESC, id DESC',
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: V370Text('No se pudieron leer los pagos.')),
        );
      }
      return;
    }
    if (!mounted || _saving || deposits.isEmpty) return;

    String label(Map<String, Object?> deposit) {
      final date = DateTime.fromMillisecondsSinceEpoch(
        deposit['received_at'] as int,
      );
      return '${_displayDate(date)} · ${deposit['is_deposit'] == 1 ? 'Seña' : 'Cobro'} · ${_money(deposit['amount_cents'] as int)}';
    }

    final deposit = deposits.length == 1
        ? deposits.single
        : await showDialog<Map<String, Object?>>(
            context: context,
            builder: (dialog) => SimpleDialog(
              title: const V370Text('Elegí el pago o seña que querés eliminar'),
              children: [
                for (final row in deposits)
                  SimpleDialogOption(
                    onPressed: () => Navigator.of(dialog).pop(row),
                    child: Text(label(row)),
                  ),
              ],
            ),
          );
    if (!mounted || _saving || deposit == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: V370Text(
          deposit['is_deposit'] == 1 ? 'Eliminar seña' : 'Eliminar cobro',
        ),
        content: V370Text(
          'Se eliminará el registro del ${label(deposit)}.\n\n'
          'El saldo se recalculará y se desmarcará Cobrado. Los demás pagos se conservan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(false),
            child: const V370Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialog).pop(true),
            child: V370Text(
              'Eliminar registro',
              style: TextStyle(
                color: v370UiColor(context, const Color(0xFFFF6675)),
              ),
            ),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;

    await _updateFinance((txn, current) async {
      await _clearPaidMarker(txn, current.id);
      final deleted = await txn.delete(
        'order_payments',
        where:
            'id = ? AND order_id = ? '
            'AND amount_cents = ? AND received_at = ?',
        whereArgs: [
          deposit['id'],
          current.id,
          deposit['amount_cents'],
          deposit['received_at'],
        ],
      );
      if (deleted != 1) {
        throw StateError('El pago cambió. Revisá el resumen económico.');
      }
    });
  }

  Future<void> _registerPayment(
    _OrderFinance finance, {
    bool forceDeposit = false,
  }) async {
    final form = GlobalKey<FormState>();
    var input = '';
    final deposit = forceDeposit || finance.status != 'Retirado';
    final remaining = finance.agreed == null
        ? null
        : finance.agreed! - finance.received;
    final amount = await showDialog<int>(
      context: context,
      builder: (dialog) => AlertDialog(
        backgroundColor: v370UiColor(context, const Color(0xff22272f)),
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: v370UiColor(context, const Color(0xff454b55)),
          ),
        ),
        title: V370Text(deposit ? 'Registrar seña' : 'Registrar cobro'),
        content: Form(
          key: form,
          child: TextFormField(
            autofocus: true,
            decoration: InputDecoration(
              labelText: v370UiNullable('Importe en pesos'),
            ),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (value) => input = value,
            validator: (value) {
              final amount = _parseAmount(value ?? '');
              if (amount == null || amount <= 0) {
                return v370UiLabel('Ingresá un importe válido.');
              }
              if (remaining != null && amount > remaining) {
                return 'El importe supera el saldo.';
              }
              return null;
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(),
            child: const V370Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) {
                Navigator.of(dialog).pop(_parseAmount(input));
              }
            },
            child: const V370Text('Confirmar cobro'),
          ),
        ],
      ),
    );
    if (!mounted || amount == null) return;
    await _updateFinance((txn, current) async {
      if (current.status != finance.status ||
          current.agreed != finance.agreed ||
          current.received != finance.received) {
        throw StateError('El resumen cambió. Revisá el saldo.');
      }
      await _insertOrderPayment(
        txn,
        current,
        amount,
        deposit: deposit,
        timestamp: DateTime.now().millisecondsSinceEpoch,
      );
    });
  }

  Future<void> _updateFinance(
    Future<void> Function(Transaction, _OrderFinance) update,
  ) async {
    if (_saving) return;
    setState(() => _saving = true);
    _OrderFinance? refreshed;
    try {
      final db = await _openWorkshop();
      refreshed = await db.transaction((txn) async {
        await update(txn, await _readOrderFinance(txn, _code));
        return _readOrderFinance(txn, _code);
      });
      v370SyncWorkshopReminders();
    } on StateError catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: V370Text(error.message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: V370Text('No se pudo guardar el movimiento.'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          final saved = refreshed;
          _finance = saved == null ? _loadFinance() : Future.value(saved);
        });
      }
    }
  }

  Widget _financeCard() => FutureBuilder(
    future: _finance,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return OutlinedButton(
          onPressed: _saving
              ? null
              : () => setState(() {
                  _finance = _loadFinance();
                }),
          child: const V370Text('No se pudo leer el resumen. Reintentar'),
        );
      }
      if (snapshot.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      final finance = snapshot.requireData;
      final agreed = finance.agreed;
      final quoted = finance.quoted;
      final total = agreed ?? quoted;
      final balance = total == null ? null : total - finance.received;
      final canRecord = agreed == null || agreed > finance.received;
      return Card(
        child: Column(
          children: [
            ListTile(
              title: const V370Text('Conceptos sin vínculo a inventario'),
              trailing: Text(_money(finance.otherQuoted)),
            ),
            ListTile(
              leading: const V370Icon(Icons.inventory_2_outlined),
              title: const V370Text('Repuestos vinculados al presupuesto'),
              subtitle: const V370Text('Precio al cliente · no coste interno'),
              trailing: Text(_money(finance.partsQuoted)),
              onTap: _saving
                  ? null
                  : () async {
                      await Navigator.of(context).push<bool>(
                        MaterialPageRoute(
                          builder: (_) => _BudgetEditor(code: _code),
                        ),
                      );
                      if (mounted) {
                        setState(() {
                          _finance = _loadFinance();
                        });
                      }
                    },
            ),
            if (agreed != null && quoted != null && agreed != quoted)
              ListTile(
                title: const V370Text('Nuevo total cotizado'),
                subtitle: const V370Text(
                  'Pendiente de confirmar · saldo acordado sin cambios',
                ),
                trailing: Text(_money(quoted)),
              ),
            ListTile(
              title: V370Text(
                agreed == null ? 'Presupuesto' : 'Importe acordado',
              ),
              trailing: V370Text(
                agreed != null
                    ? _money(agreed)
                    : quoted == null
                    ? 'Sin presupuesto'
                    : '${_money(quoted)} · Pendiente',
              ),
            ),
            ListTile(
              title: const V370Text('Seña recibida'),
              trailing: Text(_money(finance.deposits)),
            ),
            ListTile(
              title: const V370Text('Otros pagos recibidos'),
              trailing: Text(_money(finance.received - finance.deposits)),
            ),
            ListTile(
              title: const V370Text('Total recibido'),
              trailing: Text(_money(finance.received)),
            ),
            ListTile(
              title: V370Text(
                balance != null && balance < 0
                    ? 'Cobrado por encima del presupuesto'
                    : 'Saldo pendiente',
              ),
              trailing: V370Text(
                balance == null ? 'Por calcular' : _money(balance.abs()),
              ),
            ),
            if (quoted != null && agreed != quoted)
              TextButton(
                onPressed: _saving ? null : () => _acceptBudget(finance),
                child: V370Text(
                  agreed == null
                      ? 'Aceptar presupuesto'
                      : 'Confirmar nuevo total',
                ),
              ),
            if (finance.received > 0)
              TextButton(
                onPressed: _saving ? null : () => _editRecordedPayment(finance),
                child: const V370Text('Editar pago o seña'),
              ),
            CheckboxListTile(
              title: const V370Text('Cobrado'),
              subtitle: V370Text(
                agreed == null
                    ? 'Aceptá el presupuesto para confirmar el cobro.'
                    : 'Independiente del estado de entrega.',
              ),
              value: finance.paid,
              onChanged: _saving || agreed == null
                  ? null
                  : (value) => _setPaid(finance, value == true),
            ),
            if (finance.received > 0)
              TextButton(
                onPressed: _saving
                    ? null
                    : () => _deleteRecordedPayment(finance),
                child: V370Text(
                  'Eliminar pago o seña',
                  style: TextStyle(
                    color: v370UiColor(context, const Color(0xFFFF6675)),
                  ),
                ),
              ),
            if (canRecord && !finance.paid && finance.status == 'Retirado')
              TextButton(
                onPressed: _saving
                    ? null
                    : () => _registerPayment(finance, forceDeposit: true),
                child: const V370Text('Registrar seña'),
              ),
            if (canRecord && !finance.paid)
              TextButton(
                onPressed: _saving ? null : () => _registerPayment(finance),
                child: V370Text(
                  finance.status == 'Retirado'
                      ? 'Registrar cobro'
                      : 'Registrar seña',
                ),
              ),
          ],
        ),
      );
    },
  );

  Future<void> _setPaid(_OrderFinance finance, bool paid) async {
    final agreed = finance.agreed;
    if (_saving || agreed == null) return;
    final balance = agreed - finance.received;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        backgroundColor: v370UiColor(context, const Color(0xff22272f)),
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: v370UiColor(context, const Color(0xff454b55)),
          ),
        ),
        title: V370Text(paid ? 'Confirmar cobro' : 'Desmarcar cobrado'),
        content: V370Text(
          paid
              ? 'Total acordado: ${_money(agreed)}\n'
                    'Cobro a registrar: ${_money(math.max(0, balance))}'
                    '${balance < 0 ? '\nCobrado en exceso: ${_money(-balance)}' : ''}'
              : 'Se revierte el pago generado por esta casilla, si lo hubo. '
                    'Las señas y los cobros registrados por separado se conservan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(false),
            child: const V370Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialog).pop(true),
            child: V370Text(paid ? 'Marcar cobrado' : 'Desmarcar'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;

    await _updateFinance((txn, current) async {
      if (current != finance) {
        throw StateError('La orden cambió. Revisá el resumen económico.');
      }
      await _savePaidOrder(txn, current, paid);
    });
  }

  Future<void> _openOrderDevice() async {
    try {
      final db = await _openWorkshop();
      final rows = await db.rawQuery(
        'SELECT d.* FROM devices d JOIN work_orders o ON o.device_id = d.id '
        'WHERE o.code = ?',
        [_code],
      );
      if (!mounted || rows.isEmpty) return;
      await _showWorkshopDevice(context, rows.single);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: V370Text('No se pudo abrir la ficha del equipo.'),
          ),
        );
      }
    }
  }

  Future<void> _changeStatus() async {
    final nextStatus = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const V370Text('Cambiar estado'),
        children: [
          for (final status in _statuses)
            SimpleDialogOption(
              onPressed: () => Navigator.of(context).pop(status),
              child: V370Text(_visibleOrderStatus(status)),
            ),
        ],
      ),
    );

    if (!mounted || _saving || nextStatus == null || nextStatus == _status) {
      return;
    }

    String? reason;
    if (nextStatus == 'Cancelado') {
      reason = await _askCancellationReason(context);
      if (!mounted || reason == null || _saving) return;
    }
    setState(() => _saving = true);
    try {
      final db = await _openWorkshop();
      await _saveOrderStatus(db, _code, nextStatus, cancellationReason: reason);
      if (mounted) {
        setState(() {
          _status = nextStatus;
          _detailHistory = _readStatusHistory(_code);
          _finance = _loadFinance();
        });
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: V370Text('No se pudo guardar el estado.')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // Cada ExpansionTile conserva su propio estado: pueden quedar varias abiertas.
  // Los widgets originales siguen montándose al expandir, sin alterar SQLite.
  // Presentación del acordeón según el mockup 03. Las acciones internas
  // y el comportamiento de expansión independiente permanecen intactos.
  Widget _orderAccordion({
    required String title,
    required IconData icon,
    String? subtitle,
    required List<Widget> children,
    String? attentionTarget,
  }) {
    final isTarget =
        widget.attentionTarget != null &&
        widget.attentionTarget == attentionTarget;
    if (isTarget) _scrollToAttention();
    final attentionColor = widget.attentionTarget == 'overdue'
        ? v370UiColor(context, const Color(0xffff676f))
        : v370UiColor(context, const Color(0xffeeb85d));
    final accent = switch (title) {
      'Cliente' ||
      'Diagnóstico y reparación' ||
      'Fotos y documentos' ||
      'Tiempos registrados' => v370UiColor(context, const Color(0xffc778e9)),
      _ => v370UiColor(context, const Color(0xff00d7e9)),
    };
    return Card(
      key: isTarget ? _attentionSectionKey : null,
      color: v370UiColor(context, const Color(0xff1b222a)),
      margin: const EdgeInsets.only(bottom: 7),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(13),
        side: BorderSide(
          color: isTarget && _attentionHighlight
              ? attentionColor
              : v370UiColor(context, const Color(0xff35424d)),
          width: isTarget && _attentionHighlight ? 2 : 0.8,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: Theme.of(context).copyWith(
          dividerColor: Colors.transparent,
          splashColor: const Color(0x2200d7e9),
        ),
        child: ExpansionTile(
          key: PageStorageKey<String>('order_accordion_${_code}_$title'),
          initiallyExpanded: isTarget,
          tilePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 1),
          childrenPadding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
          leading: V370Icon(icon, color: accent, size: 23),
          iconColor: v370UiColor(context, const Color(0xffe7edf2)),
          collapsedIconColor: v370UiColor(context, const Color(0xffe7edf2)),
          title: V370Text(
            title,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          ),
          subtitle: subtitle == null
              ? null
              : Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: v370UiColor(context, const Color(0xffbac6d1)),
                  ),
                ),
          children: children,
        ),
      ),
    );
  }

  String _visibleOrderStatus(String status) => switch (status) {
    'Entregar' => 'Listo para entregar',
    'Retirado' => 'Entregado',
    _ => status,
  };

  Widget _detailTabButton(int index, String label) {
    final selected = _detailTab == index;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() {
          _detailTab = index;
          if (index != 0) _detailHistory = _readStatusHistory(_code);
        }),
        child: Container(
          height: 43,
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: selected
                    ? v370UiColor(context, const Color(0xff00d7e9))
                    : Colors.transparent,
                width: 3,
              ),
            ),
          ),
          alignment: Alignment.center,
          child: V370Text(
            label,
            style: TextStyle(
              color: selected
                  ? v370UiColor(context, const Color(0xff00e2f0))
                  : v370UiColor(context, const Color(0xffc2ccd4)),
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              fontSize: 13,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    v370WatchLanguage(context);
    final order = widget.order;
    return PopScope(
      canPop: !_saving,
      child: OrdenSocBackdrop(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: OrdenSocHeader(
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            scrolledUnderElevation: 0,
            title: V370Text('Orden ${order['code']}'),
            actions: [
              _OrderLabelButton(code: _code, compact: true, enabled: !_saving),
              IconButton(
                tooltip: v370UiNullable('Eliminar orden'),
                onPressed: _saving
                    ? null
                    : () => _deleteWorkshopRecord(
                        context,
                        _DeleteTarget.order,
                        order['code']!,
                      ),
                icon: const V370Icon(
                  Icons.delete_outline,
                  color: Color(0xFFFF6675),
                ),
              ),
            ],
          ),
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 5),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 13,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: v370UiColor(
                          context,
                          _v370OrderStatusColor(_status),
                        ).withValues(alpha: 0.17),
                        border: Border.all(
                          color: v370UiColor(
                            context,
                            _v370OrderStatusColor(_status),
                          ),
                          width: 1.2,
                        ),
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: V370Text(
                        _visibleOrderStatus(_status),
                        style: TextStyle(
                          color: v370UiColor(
                            context,
                            _v370OrderStatusColor(_status),
                          ),
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _saving ? null : _changeStatus,
                        icon: const V370Icon(
                          Icons.keyboard_arrow_down,
                          size: 18,
                        ),
                        label: V370Text(
                          _saving ? 'Guardando…' : 'Cambiar estado',
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: v370UiColor(
                            context,
                            const Color(0xffe8dfcd),
                          ),
                          backgroundColor: v370UiColor(
                            context,
                            const Color(0xff292825),
                          ),
                          side: BorderSide(
                            color: v370UiColor(
                              context,
                              const Color(0xffe8dfcd),
                            ),
                          ),
                          shape: const StadiumBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (_status == 'Cancelado')
                _CancellationInfoCard(
                  code: _code,
                  onChanged: () {
                    if (mounted) {
                      setState(
                        () => _detailHistory = _readStatusHistory(_code),
                      );
                    }
                  },
                ),
              if (_detailTab == 1)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: v370UiColor(context, const Color(0xff1b222a)),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: v370UiColor(context, const Color(0xff35424d)),
                      ),
                    ),
                    child: Row(
                      children: [
                        const V370Icon(
                          Icons.smartphone_outlined,
                          color: Color(0xff57d7f5),
                          size: 30,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                order['model']?.toString() ??
                                    v370UiLabel('Equipo'),
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: v370UiColor(context, Colors.white),
                                ),
                              ),
                              Text(
                                '${order['customer'] ?? ''}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: v370UiColor(context, Colors.white),
                                ),
                              ),
                              Text(
                                order['customer_phone']?.toString() ??
                                    v370UiLabel('Sin teléfono'),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: v370UiColor(context, Colors.white),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              V370Text(
                                'Ingreso',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: v370UiColor(
                                    context,
                                    const Color(0xffb9c5d2),
                                  ),
                                ),
                              ),
                              Text(
                                order['received_at'] is int ? _planningDisplayDate(order['received_at'] as int) : 'Sin registrar',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: v370UiColor(context, Colors.white),
                                ),
                              ),
                              V370Text(
                                'Servicio',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: v370UiColor(
                                    context,
                                    const Color(0xffb9c5d2),
                                  ),
                                ),
                              ),
                              Text(
                                _reportedIssue,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: v370UiColor(context, Colors.white),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    _detailTabButton(0, 'Resumen'),
                    _detailTabButton(1, 'Tiempos'),
                    _detailTabButton(2, 'Historial'),
                  ],
                ),
              ),
              Expanded(
                child: _detailTab == 0
                    ? ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          _orderAccordion(
                            title: 'Cliente',
                            attentionTarget: 'contact',
                            subtitle: order['customer'] as String,
                            icon: Icons.person_outline,
                            children: [
                              ListTile(
                                title: const V370Text('Ficha del cliente'),
                                subtitle: Text(order['customer'] as String),
                                trailing: const V370Icon(Icons.chevron_right),
                                onTap: _saving || order['customer_id'] is! int
                                    ? null
                                    : () => Navigator.of(context).push<void>(
                                        MaterialPageRoute<void>(
                                          builder: (_) =>
                                              _CustomerDetails(customer: order),
                                        ),
                                      ),
                              ),
                              _CustomerPhoneTile(order: order),
                            ],
                          ),
                          _orderAccordion(
                            title: 'Equipo',
                            subtitle: order['model'] as String,
                            icon: Icons.smartphone_outlined,
                            children: [
                              ListTile(
                                title: const V370Text('Datos del equipo'),
                                subtitle: Text(order['model'] as String),
                                trailing: const V370Icon(Icons.chevron_right),
                                onTap: _saving ? null : _openOrderDevice,
                              ),
                            ],
                          ),
                          _orderAccordion(
                            title: 'Seguimiento web',
                            icon: Icons.language,
                            children: [
                              V370PublicTrackingPanel(
                                key: ValueKey('tracking_$_code'),
                                loadCode: _loadPublicTrackingCode,
                                loadShortCode: V370TrackingShortCode.load,
                              ),
                            ],
                          ),
                          _orderAccordion(
                            title: 'Diagnóstico y reparación',
                            subtitle: _reportedIssue,
                            icon: Icons.build_outlined,
                            children: [
                              ListTile(
                                title: const V370Text('Problema informado'),
                                subtitle: Text(_reportedIssue),
                                trailing: PopupMenuButton<String>(
                                  tooltip: v370UiNullable(
                                    'Acciones del problema informado',
                                  ),
                                  enabled: !_saving,
                                  onSelected: (_) => _editReportedIssue(),
                                  itemBuilder: (_) => const [
                                    PopupMenuItem(
                                      value: 'edit',
                                      child: V370Text('Editar'),
                                    ),
                                  ],
                                ),
                              ),
                              _OrderFrpMethodTile(code: _code),
                              _observationCard(work: true),
                              _OrderPartsPanel(
                                code: _code,
                                onChanged: () => setState(() {
                                  _finance = _loadFinance();
                                }),
                              ),
                              _observationCard(),
                            ],
                          ),
                          _orderAccordion(
                            title: 'Presupuesto y pagos',
                            icon: Icons.receipt_long_outlined,
                            children: [
                              _OrderBudgetLink(
                                code: _code,
                                onReturn: () => setState(() {
                                  _finance = _loadFinance();
                                }),
                              ),
                              _financeCard(),
                            ],
                          ),
                          _orderAccordion(
                            title: 'Entrega',
                            attentionTarget: widget.attentionTarget == 'overdue'
                                ? 'overdue'
                                : 'pickup',
                            icon: Icons.event_available_outlined,
                            children: [
                              _PickupDateTile(order: order),
                              _PhysicalReturnTile(code: _code),
                            ],
                          ),
                          _orderAccordion(
                            title: 'Recepción',
                            icon: Icons.inventory_2_outlined,
                            children: [_OrderReceptionCard(code: _code)],
                          ),
                          _orderAccordion(
                            title: 'Fotos y documentos',
                            icon: Icons.photo_library_outlined,
                            children: [
                              _WorkshopPdfButton(code: _code),
                              _OrderLabelButton(code: _code),
                              _OrderPhotos(code: _code),
                            ],
                          ),
                        ],
                      )
                    : _detailTimeline(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _elapsedLabel(int milliseconds) {
    final duration = Duration(milliseconds: milliseconds);
    final days = duration.inDays;
    final hours = duration.inHours.remainder(24);
    final minutes = duration.inMinutes.remainder(60);
    if (days > 0) return '$days d $hours h';
    if (duration.inHours > 0) return '${duration.inHours} h $minutes min';
    return '${duration.inMinutes} min';
  }

  Widget _detailTimeline() {
    return FutureBuilder<List<Map<String, Object?>>>(
      future: _detailHistory,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: TextButton(
              onPressed: () => setState(() {
                _detailHistory = _readStatusHistory(_code);
              }),
              child: const V370Text('No se pudo cargar. Reintentar'),
            ),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final history = snapshot.data!;
        final chronological = history.reversed.toList();
        if (_detailTab == 2) {
          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: history.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) return _OrderPartHistory(code: _code);
              final entry = history[index - 1];
              final date = DateTime.fromMillisecondsSinceEpoch(
                entry['changed_at'] as int,
              );
              final localizations = MaterialLocalizations.of(context);
              return Card(
                child: ListTile(
                  leading: const V370Icon(
                    Icons.history,
                    color: Color(0xff00cfe6),
                  ),
                  title: Text(
                    '${entry['previous_status']} → ${entry['new_status']}',
                  ),
                  subtitle: Text(
                    '${localizations.formatShortDate(date)} · ${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(date), alwaysUse24HourFormat: true)}${_cancellationHistoryLabel(entry)}',
                  ),
                ),
              );
            },
          );
        }
        final durations = <String, int>{};
        final now = DateTime.now().millisecondsSinceEpoch;
        for (var i = 0; i < chronological.length; i++) {
          final event = chronological[i];
          final start = event['changed_at'] as int;
          final end = i + 1 < chronological.length
              ? chronological[i + 1]['changed_at'] as int
              : now;
          if (end < start) continue;
          final status = _normalizarEstadoOrden(event['new_status'] as String);
          // Retirado es un estado terminal: conserva su evento en Historial,
          // pero no acumula tiempo de trabajo después de la entrega.
          // Si la orden se reabre, el estado siguiente vuelve a contabilizarse.
          if (status == 'Retirado' || status == 'Cancelado') continue;
          durations[status] = (durations[status] ?? 0) + end - start;
        }
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _orderAccordion(
              title: 'Planificación y seguimiento',
              icon: Icons.calendar_month_outlined,
              children: [_PlanningPanel(code: _code, status: _status)],
            ),
            _orderAccordion(
              title: 'Tiempos registrados',
              icon: Icons.schedule_outlined,
              subtitle: durations.isEmpty
                  ? 'Sin registros'
                  : 'Total: ${_elapsedLabel(durations.values.fold<int>(0, (a, b) => a + b))}',
              children: [
                const Padding(
                  padding: EdgeInsets.all(8),
                  child: V370Text(
                    'Tiempos transcurridos por estado desde el primer cambio registrado. Incluyen esperas; no equivalen a trabajo efectivo.',
                  ),
                ),
                if (durations.isEmpty)
                  const ListTile(
                    title: V370Text('Todavía no hay tiempos registrados.'),
                  ),
                if (durations.isNotEmpty)
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final total = durations.values.fold<int>(
                        0,
                        (a, b) => a + b,
                      );
                      final width = constraints.maxWidth >= 260
                          ? (constraints.maxWidth - 8) / 2
                          : constraints.maxWidth;
                      return Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final status in _statuses)
                            if (durations.containsKey(status))
                              SizedBox(
                                width: width,
                                child: _CompactTimeCard(
                                  status: status,
                                  duration: _elapsedLabel(durations[status]!),
                                  fraction: total == 0
                                      ? 0.0
                                      : durations[status]! / total,
                                ),
                              ),
                        ],
                      );
                    },
                  ),
                if (durations.isNotEmpty)
                  ListTile(
                    leading: const V370Icon(
                      Icons.bar_chart,
                      color: Color(0xff00d7e9),
                    ),
                    title: const V370Text('Total acumulado'),
                    trailing: V370Text(
                      _elapsedLabel(
                        durations.values.fold<int>(0, (a, b) => a + b),
                      ),
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                const Padding(
                  padding: EdgeInsets.all(8),
                  child: V370Text(
                    'Los períodos en Cancelado y Entregado no se incluyen en este total.',
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

Future<void> _createStatusHistory(Database db) async {
  await db.execute('''
    CREATE TABLE order_status_history (
      id INTEGER PRIMARY KEY,
      order_id INTEGER NOT NULL REFERENCES work_orders(id) ON DELETE CASCADE,
      previous_status TEXT NOT NULL,
      new_status TEXT NOT NULL,
      changed_at INTEGER NOT NULL
    )
  ''');
  await db.execute('''
    CREATE INDEX order_status_history_order_idx
    ON order_status_history(order_id, id)
  ''');
}

Future<void> _saveOrderStatus(
  Database db,
  String code,
  String nextStatus, {
  String? cancellationReason,
}) async {
  await db.transaction((txn) async {
    final orders = await txn.query(
      'work_orders',
      columns: ['id', 'status'],
      where: 'code = ?',
      whereArgs: [code],
    );
    if (orders.isEmpty) throw StateError('No se encontró la orden.');

    final order = orders.single;
    final previousStatus = order['status'] as String;
    if (_normalizarEstadoOrden(previousStatus) == nextStatus) return;

    final now = DateTime.now().millisecondsSinceEpoch;
    if (nextStatus == 'Cancelado' &&
        (cancellationReason?.trim().isEmpty ?? true)) {
      throw StateError('La cancelación requiere un motivo.');
    }
    await txn.update(
      'work_orders',
      {
        'status': nextStatus,
        'customer_notified_at': null,
        if (nextStatus == 'Cancelado') ...{
          'cancellation_reason': cancellationReason!.trim(),
          'cancelled_at': now,
        },
      },
      where: 'id = ?',
      whereArgs: [order['id']],
    );
    await txn.insert('order_status_history', {
      'order_id': order['id'],
      'previous_status': previousStatus,
      'new_status': nextStatus,
      'changed_at': now,
      if (nextStatus == 'Cancelado')
        'cancellation_log': jsonEncode([
          {'reason': cancellationReason!.trim(), 'at': now},
        ]),
    });
  });
  v370SyncWorkshopReminders();
  unawaited(V370PublicTrackingSync.instance.refresh());
}

Future<List<Map<String, Object?>>> _readStatusHistory(String code) async {
  final db = await _openWorkshop();
  return db.rawQuery(
    '''
    SELECT h.previous_status, h.new_status, h.changed_at, h.cancellation_log
    FROM order_status_history h
    JOIN work_orders o ON o.id = h.order_id
    WHERE o.code = ?
    ORDER BY h.id DESC
  ''',
    [code],
  );
}

class _StatusHistoryPage extends StatefulWidget {
  const _StatusHistoryPage({
    required this.code,
    required this.model,
    required this.status,
  });

  final String code;
  final String model;
  final String status;

  @override
  State<_StatusHistoryPage> createState() => _StatusHistoryPageState();
}

class _StatusHistoryPageState extends State<_StatusHistoryPage> {
  late final _history = _readStatusHistory(widget.code);

  @override
  Widget build(BuildContext context) {
    v370WatchLanguage(context);
    return Scaffold(
      backgroundColor: v370UiColor(context, const Color(0xff11151d)),
      appBar: OrdenSocHeader(
        title: Text('Historial · ${widget.code}'),
        showSectionMenu: false,
      ),
      body: FutureBuilder<List<Map<String, Object?>>>(
        future: _history,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(
              child: V370Text('No se pudo leer el historial.'),
            );
          }
          final entries = snapshot.data;
          if (entries == null) {
            return const Center(child: CircularProgressIndicator());
          }
          final localizations = MaterialLocalizations.of(context);
          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: entries.isEmpty ? 2 : entries.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Card(
                    child: ListTile(
                      leading: const V370Icon(Icons.phone_android),
                      title: Text(widget.model),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: _OrderStatusBadge(status: widget.status),
                        ),
                      ),
                    ),
                  ),
                );
              }
              if (entries.isEmpty) {
                return const ListTile(
                  title: V370Text('Todavía no hay cambios registrados.'),
                );
              }
              final entry = entries[index - 1];
              final date = DateTime.fromMillisecondsSinceEpoch(
                entry['changed_at'] as int,
              );
              final day = localizations.formatShortDate(date);
              final time = localizations.formatTimeOfDay(
                TimeOfDay.fromDateTime(date),
                alwaysUse24HourFormat: true,
              );

              final accent = index == 1
                  ? v370UiColor(context, const Color(0xff10d9ef))
                  : v370UiColor(context, const Color(0xffdba8ed));
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: 28,
                      child: Stack(
                        alignment: Alignment.topCenter,
                        children: [
                          if (entries.length > 1)
                            Positioned(
                              top: index == 1 ? 22 : 0,
                              bottom: index == entries.length ? null : 0,
                              height: index == entries.length ? 22 : null,
                              child: const VerticalDivider(width: 1),
                            ),
                          Positioned(
                            top: 15,
                            child: V370Icon(
                              Icons.radio_button_checked,
                              size: 14,
                              color: accent,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Card(
                          child: ListTile(
                            leading: V370Icon(Icons.swap_horiz, color: accent),
                            title: Text(
                              '${entry['previous_status']} → ${entry['new_status']}',
                            ),
                            subtitle: Text(
                              '$day · $time${_cancellationHistoryLabel(entry)}',
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}

Future<void> _addCustomerNotice(Database db) async {
  await db.execute(
    'ALTER TABLE work_orders ADD COLUMN customer_notified_at INTEGER',
  );
}

Future<void> _saveCustomerNotice(String code) async {
  final db = await _openWorkshop();
  await db.update(
    'work_orders',
    {'customer_notified_at': DateTime.now().millisecondsSinceEpoch},
    where: 'code = ? AND status = ? AND customer_notified_at IS NULL',
    whereArgs: [code, 'Entregar'],
  );
}

class WorkshopAgendaLink extends StatelessWidget {
  const WorkshopAgendaLink({super.key});

  @override
  Widget build(BuildContext context) {
    v370WatchLanguage(context);
    return Card(
      child: ListTile(
        leading: const V370Icon(Icons.calendar_today_outlined),
        title: const V370Text('Agenda'),
        trailing: const V370Icon(Icons.chevron_right),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const _WorkshopAgendaPage()),
        ),
      ),
    );
  }
}

class _WorkshopAgendaPage extends StatelessWidget {
  const _WorkshopAgendaPage();

  @override
  Widget build(BuildContext context) {
    v370WatchLanguage(context);
    return Scaffold(
      backgroundColor: v370UiColor(context, const Color(0xff11151d)),
      appBar: OrdenSocHeader(
        title: const V370Text('Agenda'),
        showSectionMenu: false,
      ),
      body: const WorkshopInicio(agendaOnly: true),
    );
  }
}

Future<void> _addPickupDate(Database db) async {
  await db.execute('ALTER TABLE work_orders ADD COLUMN pickup_date TEXT');
}

String _pickupDayKey(DateTime date) =>
    '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

class _PickupDateTile extends StatefulWidget {
  const _PickupDateTile({required this.order});

  final Map<String, Object?> order;

  @override
  State<_PickupDateTile> createState() => _PickupDateTileState();
}

class _PickupDateTileState extends State<_PickupDateTile> {
  late String? _date = widget.order['pickup_date'] as String?;
  late int? _minutes = widget.order['pickup_minutes'] as int?;
  bool _saving = false;

  Future<void> _choose() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final lastDay = DateTime(today.year + 5, today.month, today.day);
    final current = DateTime.tryParse(_date ?? '');
    final initialDate =
        current != null && !current.isBefore(today) && !current.isAfter(lastDay)
        ? current
        : today;
    final selected = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: today,
      lastDate: lastDay,
    );

    if (mounted && selected != null) {
      final useTime = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: const V370Text('Horario pactado'),
          content: const V370Text(
            '¿Querés establecer una hora para el retiro?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const V370Text('Cancelar'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const V370Text('Sin horario'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const V370Text('Elegir horario'),
            ),
          ],
        ),
      );

      if (!mounted || useTime == null) return;

      int? minutes;

      if (useTime) {
        final previous = _minutes;

        final time = await showTimePicker(
          context: context,
          initialTime: previous == null
              ? TimeOfDay.now()
              : TimeOfDay(hour: previous ~/ 60, minute: previous % 60),
        );

        if (!mounted || time == null) return;

        minutes = time.hour * 60 + time.minute;
      }

      await _save(_pickupDayKey(selected), minutes: minutes);
    }
  }

  Future<void> _save(String? date, {int? minutes}) async {
    if (_saving) return;
    setState(() => _saving = true);

    try {
      final db = await _openWorkshop();
      final updated = await db.update(
        'work_orders',
        {'pickup_date': date, 'pickup_minutes': date == null ? null : minutes},
        where: 'code = ?',
        whereArgs: [widget.order['code']],
      );

      if (updated != 1) throw StateError('Orden no encontrada.');
      if (mounted) {
        setState(() {
          _date = date;
          _minutes = date == null ? null : minutes;
        });
      }
      v370SyncWorkshopReminders();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: V370Text('No se pudo guardar la fecha de retiro.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    v370WatchLanguage(context);
    final date = DateTime.tryParse(_date ?? '');

    return PopScope(
      canPop: !_saving,
      child: ListTile(
        title: const V370Text('Retiro pactado'),
        subtitle: V370Text(
          date == null
              ? 'Sin fecha'
              : '${MaterialLocalizations.of(context).formatShortDate(date)}'
                    '${_minutes == null ? '' : ' · ${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay(hour: _minutes! ~/ 60, minute: _minutes! % 60))}'}',
        ),
        onTap: _saving ? null : _choose,
        trailing: date == null
            ? const V370Icon(Icons.event_outlined)
            : IconButton(
                tooltip: v370UiNullable('Quitar fecha'),
                onPressed: _saving ? null : () => _save(null),
                icon: const V370Icon(Icons.event_busy_outlined),
              ),
      ),
    );
  }
}

Future<void> _addCustomerPhone(Database db) async {
  await db.execute('ALTER TABLE customers ADD COLUMN phone TEXT');
}

Future<void> _openDialer(BuildContext context, String phone) async {
  try {
    final opened = await launchUrl(
      Uri(scheme: 'tel', path: phone),
      mode: LaunchMode.externalApplication,
    );
    if (opened) return;
  } catch (_) {
    // Android puede no tener una aplicación para abrir el marcador.
  }

  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    const SnackBar(content: V370Text('No se pudo abrir el marcador.')),
  );
}

class _CustomerPhoneTile extends StatefulWidget {
  const _CustomerPhoneTile({super.key, required this.order});

  final Map<String, Object?> order;

  @override
  State<_CustomerPhoneTile> createState() => _CustomerPhoneTileState();
}

class _CustomerPhoneTileState extends State<_CustomerPhoneTile> {
  late String? _phone = widget.order['customer_phone'] as String?;
  bool _saving = false;

  Future<void> _edit() async {
    var input = _phone ?? '';
    final value = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const V370Text('Teléfono del cliente'),
        content: TextFormField(
          initialValue: input,
          keyboardType: TextInputType.phone,
          decoration: InputDecoration(
            labelText: v370UiNullable('Número de teléfono'),
          ),
          onChanged: (text) => input = text,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const V370Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(input),
            child: const V370Text('Guardar'),
          ),
        ],
      ),
    );
    if (!mounted || value == null) return;

    final normalized = value.trim().replaceAll(RegExp(r'[\s().-]'), '');
    if (normalized.isNotEmpty &&
        !RegExp(r'^\+?[0-9]{6,15}$').hasMatch(normalized)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: V370Text('Ingresá un número de teléfono válido.'),
        ),
      );
      return;
    }

    final phone = normalized.isEmpty ? null : normalized;
    setState(() => _saving = true);
    try {
      final db = await _openWorkshop();
      if (phone != null) {
        final others = await db.query(
          'customers',
          columns: ['id', 'phone'],
          where: 'id != ?',
          whereArgs: [widget.order['customer_id']],
        );
        final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
        if (others.any(
          (row) =>
              (row['phone'] ?? '').toString().replaceAll(
                RegExp(r'[^0-9]'),
                '',
              ) ==
              digits,
        )) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: V370Text(
                  'Ese teléfono ya pertenece a otro cliente. Revisá la ficha existente.',
                ),
              ),
            );
          }
          return;
        }
      }
      final updated = await db.update(
        'customers',
        {'phone': phone},
        where: 'id = ?',
        whereArgs: [widget.order['customer_id']],
      );
      if (updated != 1) throw StateError('Cliente no encontrado.');
      if (mounted) setState(() => _phone = phone);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: V370Text('No se pudo guardar el teléfono.')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _openWhatsApp(String phone) async {
    try {
      final opened = await launchUrl(
        Uri.https('wa.me', '/${phone.substring(1)}'),
        mode: LaunchMode.externalApplication,
      );
      if (opened) {
        return;
      }
    } catch (_) {
      // Se informa el fallo debajo.
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: V370Text('No se pudo abrir WhatsApp.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    v370WatchLanguage(context);
    final phone = (_phone ?? '').replaceAll(RegExp(r'[\s().-]'), '');
    final canWhatsApp = RegExp(r'^\+[1-9][0-9]{5,14}$').hasMatch(phone);

    return PopScope(
      canPop: !_saving,
      child: ListTile(
        title: const V370Text('Teléfono del cliente'),
        subtitle: Text(_phone ?? v370UiLabel('Sin teléfono registrado')),
        trailing: PopupMenuButton<String>(
          tooltip: v370UiNullable('Acciones del teléfono'),
          enabled: !_saving,
          onSelected: (action) async {
            switch (action) {
              case 'whatsapp':
                await _openWhatsApp(phone);
              case 'call':
                await _openDialer(context, phone);
              case 'edit':
                await _edit();
            }
          },
          itemBuilder: (_) => [
            if (canWhatsApp)
              const PopupMenuItem(value: 'whatsapp', child: Text('WhatsApp')),
            if (phone.isNotEmpty)
              const PopupMenuItem(value: 'call', child: V370Text('Llamar')),
            const PopupMenuItem(
              value: 'edit',
              child: V370Text('Editar número'),
            ),
          ],
        ),
        onTap: _saving
            ? null
            : phone.isEmpty
            ? _edit
            : () async {
                await Clipboard.setData(ClipboardData(text: _phone!.trim()));
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: V370Text('Teléfono copiado.')),
                );
              },
      ),
    );
  }
}

class _CustomerDetails extends StatefulWidget {
  const _CustomerDetails({required this.customer});

  final Map<String, Object?> customer;

  @override
  State<_CustomerDetails> createState() => _CustomerDetailsState();
}

class _CustomerDetailsState extends State<_CustomerDetails> {
  Future<void> _editDevice(Map<String, Object?> device) => _saveDevice(device);

  late String _customerName = widget.customer['customer'] as String;
  bool _savingName = false;

  Future<void> _editCustomerName() async {
    final name = await _askRequiredText(
      title: 'Editar cliente',
      label: 'Nombre',
      initialValue: _customerName,
    );
    if (!mounted || name == null || name == _customerName || _savingName) {
      return;
    }

    setState(() => _savingName = true);
    try {
      final db = await _openWorkshop();
      final updated = await db.update(
        'customers',
        {'name': name},
        where: 'id = ?',
        whereArgs: [widget.customer['customer_id']],
      );
      if (updated != 1) throw StateError('Cliente no encontrado.');
      if (mounted) setState(() => _customerName = name);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: V370Text('No se pudo guardar el nombre.')),
        );
      }
    } finally {
      if (mounted) setState(() => _savingName = false);
    }
  }

  late var _records = _load();
  int _revision = 0;

  Future<
    ({List<Map<String, Object?>> devices, List<Map<String, Object?>> orders})
  >
  _load() async {
    final db = await _openWorkshop();
    final customerId = widget.customer['customer_id'];
    final devices = await db.query(
      'devices',
      where: 'customer_id = ?',
      whereArgs: [customerId],
      orderBy: 'model',
    );
    final orders = await _readOrders();
    return (
      devices: devices,
      orders: orders
          .where((order) => order['customer_id'] == customerId)
          .toList(),
    );
  }

  void _reload() {
    setState(() {
      _revision++;
      _records = _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    v370WatchLanguage(context);
    final heading = Theme.of(context).textTheme.titleLarge;

    return Scaffold(
      backgroundColor: v370UiColor(context, const Color(0xff11151d)),
      appBar: OrdenSocHeader(
        title: Text(_customerName),
        actions: [
          IconButton(
            tooltip: v370UiNullable('Editar nombre'),
            onPressed: _savingName ? null : _editCustomerName,
            icon: const V370Icon(Icons.edit_outlined),
          ),
          IconButton(
            tooltip: v370UiNullable('Eliminar cliente'),
            onPressed: () => _deleteWorkshopRecord(
              context,
              _DeleteTarget.customer,
              widget.customer['customer_id']!,
            ),
            icon: const V370Icon(
              Icons.delete_outline,
              color: Color(0xFFFF6675),
            ),
          ),
        ],
      ),
      body: FutureBuilder(
        future: _records,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: OutlinedButton(
                onPressed: _reload,
                child: const V370Text('No se pudo cargar la ficha. Reintentar'),
              ),
            );
          }

          final records = snapshot.requireData;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: _CustomerPhoneTile(
                  key: ValueKey(_revision),
                  order: records.orders.firstOrNull ?? widget.customer,
                ),
              ),
              const SizedBox(height: 20),
              _CustomerAddressTile(
                customerId: widget.customer['customer_id'] as int,
              ),
              _CustomerEmailTile(
                customerId: widget.customer['customer_id'] as int,
              ),
              const SizedBox(height: 16),
              V370Text('Equipos', style: heading),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _addDevice,
                  icon: const V370Icon(Icons.add),
                  label: const V370Text('Agregar equipo'),
                ),
              ),
              if (records.devices.isEmpty)
                const ListTile(title: V370Text('Sin equipos registrados')),
              for (final device in records.devices)
                Card(
                  child: ListTile(
                    leading: const V370Icon(Icons.phone_android),
                    title: Text(_deviceLabel(device)),
                    onTap: () => _showDevice(device),
                    trailing: PopupMenuButton<String>(
                      tooltip: v370UiNullable('Opciones del equipo'),
                      onSelected: (action) async {
                        if (action == 'orden') {
                          await _addOrder(device);
                        } else if (action == 'editar') {
                          await _editDevice(device);
                        } else {
                          await _deleteWorkshopRecord(
                            context,
                            _DeleteTarget.device,
                            device['id']!,
                            onDeleted: _reload,
                          );
                        }
                      },
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          value: 'editar',
                          child: V370Text('Editar equipo'),
                        ),
                        PopupMenuItem(
                          value: 'orden',
                          child: V370Text('Nueva orden'),
                        ),
                        PopupMenuItem(
                          value: 'eliminar',
                          child: V370Text(
                            'Eliminar equipo',
                            style: TextStyle(
                              color: v370UiColor(
                                context,
                                const Color(0xFFFF6675),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 20),
              V370Text('Órdenes', style: heading),
              if (records.orders.isEmpty)
                const ListTile(title: V370Text('Sin órdenes registradas')),
              for (final order in records.orders)
                Card(
                  child: ListTile(
                    leading: const V370Icon(Icons.receipt_long_outlined),
                    title: Text('${order['code']} · ${order['model']}'),
                    subtitle: V370Text(order['status'] as String),
                    trailing: const V370Icon(Icons.chevron_right),
                    onTap: () async {
                      final currentOrders = await _readOrders().catchError(
                        (Object error) => <Map<String, Object?>>[],
                      );
                      if (!context.mounted) return;
                      final current = currentOrders
                          .where((row) => row['code'] == order['code'])
                          .firstOrNull;
                      if (current == null) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: V370Text('No se pudo abrir la orden.'),
                          ),
                        );
                        return;
                      }
                      await Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => _OrderDetails(order: current),
                        ),
                      );
                      if (mounted) _reload();
                    },
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

Future<List<Map<String, Object?>>> _readCustomers() async {
  final db = await _openWorkshop();
  return db.rawQuery('''
    SELECT id AS customer_id, name AS customer, phone AS customer_phone
    FROM customers
    ORDER BY name COLLATE NOCASE, id
  ''');
}

Future<int?> createWorkshopCustomerFromWeb(
  BuildContext context,
  Map<String, Object?> inquiry,
) async {
  final db = await _openWorkshop();
  final clients = await db.query('customers');
  final devices = await db.query('devices');
  if (!context.mounted) return null;
  final english = Localizations.localeOf(context).languageCode == 'en';
  String tr(String es, String en) => english ? en : es;
  final linked = inquiry['cliente_id'] as int?;
  final matches = linked == null
      ? WebIntake.matching(clients, inquiry)
      : clients.where((c) => c['id'] == linked).toList();
  final ref = inquiry['referencia'];
  final imported = devices
      .where(
        (d) =>
            WebIntake.snapshots(d['web_intake_json'])
                .any((s) => s['referencia'] == ref),
      )
      .toList();
  if (imported.length > 1) throw StateError('Conflicting source reference');
  int? customerId = imported.firstOrNull?['customer_id'] as int? ?? linked;
  int? deviceId = imported.firstOrNull?['id'] as int?;
  bool deviceChoiceMade = imported.isNotEmpty;
  var brand = WebIntake.text(
    imported.firstOrNull?['brand'] ?? inquiry['marca'],
  );
  var model = WebIntake.text(
    imported.firstOrNull?['model'] ?? inquiry['modelo'],
  );
  final form = GlobalKey<FormState>();
  final choice = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, update) {
        final candidates = devices
            .where(
              (d) =>
                  d['customer_id'] == customerId &&
                  WebIntake.text(d['brand']).toLowerCase() ==
                      brand.toLowerCase() &&
                  WebIntake.text(d['model']).toLowerCase() ==
                      model.toLowerCase(),
            )
            .toList();
        final alreadyImported = imported.isNotEmpty;
        final customers = alreadyImported
            ? clients.where((c) => c['id'] == customerId).toList()
            : matches;
        return AlertDialog(
          scrollable: true,
          title: Text(tr('Convertir consulta web', 'Convert web inquiry')),
          content: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  WebIntake.text(inquiry['nombre']),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(WebIntake.text(inquiry['telefono'])),
                Text(WebIntake.text(inquiry['correo'])),
                const SizedBox(height: 12),
                if (customers.isNotEmpty) ...[
                  Text(
                    tr(
                      'Confirmá la ficha existente. Los contactos distintos se conservan en la consulta; no se sobrescriben.',
                      'Confirm the existing record. Different contacts remain in the inquiry; they are not overwritten.',
                    ),
                  ),
                  DropdownButtonFormField<int>(
                    initialValue: customerId,
                    isExpanded: true,
                    items: [
                      for (final c in customers)
                        DropdownMenuItem(
                          value: c['id'] as int,
                          child: Text(
                            '${c['name']} · ${c['phone'] ?? ''}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: linked != null || alreadyImported
                        ? null
                        : (v) => update(() {
                            customerId = v;
                            deviceId = null;
                            deviceChoiceMade = false;
                          }),
                    validator: (v) => v == null
                        ? tr('Elegí el cliente', 'Choose customer')
                        : null,
                  ),
                ] else
                  Text(
                    tr(
                      'Se creará un cliente nuevo.',
                      'A new customer will be registered.',
                    ),
                  ),
                TextFormField(
                  initialValue: brand,
                  enabled: !alreadyImported,
                  decoration: InputDecoration(labelText: tr('Marca', 'Brand')),
                  onChanged: (v) => update(() {
                    brand = v.trim();
                    deviceId = null;
                    deviceChoiceMade = false;
                  }),
                  validator: (v) => WebIntake.text(v).isEmpty
                      ? tr('Completá la marca', 'Enter brand')
                      : null,
                ),
                if (inquiry['modelo_desconocido'] == true && !alreadyImported)
                  Text(
                    tr(
                      'Modelo no informado: completalo o escribí Desconocido.',
                      'Model not provided: enter it or write Unknown.',
                    ),
                  ),
                TextFormField(
                  initialValue: model,
                  enabled: !alreadyImported,
                  decoration: InputDecoration(labelText: tr('Modelo', 'Model')),
                  onChanged: (v) => update(() {
                    model = v.trim();
                    deviceId = null;
                    deviceChoiceMade = false;
                  }),
                  validator: (v) => WebIntake.text(v).isEmpty
                      ? tr('Completá el modelo', 'Enter model')
                      : null,
                ),
                if (candidates.isNotEmpty && !alreadyImported) ...[
                  Text(
                    tr(
                      'Verificá si es el mismo equipo físico.',
                      'Check whether this is the same physical device.',
                    ),
                  ),
                  DropdownButtonFormField<int>(
                    key: ValueKey('$customerId/$brand/$model'),
                    initialValue: deviceChoiceMade ? (deviceId ?? 0) : null,
                    isExpanded: true,
                    items: [
                      DropdownMenuItem(
                        value: 0,
                        child: Text(
                          tr(
                            'Registrar otro equipo',
                            'Register another device',
                          ),
                        ),
                      ),
                      for (final d in candidates)
                        DropdownMenuItem(
                          value: d['id'] as int,
                          child: Text(
                            '${_deviceLabel(d)} · #${d['id']} ${d['device_identifier'] ?? ''}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (v) => update(() {
                      deviceId = v == 0 ? null : v;
                      deviceChoiceMade = v != null;
                    }),
                    validator: (v) => v == null
                        ? tr(
                            'Elegí el equipo o registrá otro',
                            'Choose a device or register another',
                          )
                        : null,
                  ),
                ],
                const SizedBox(height: 12),
                Text(
                  tr('Falla declarada', 'Reported issue'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(WebIntake.issue(inquiry)),
                const SizedBox(height: 8),
                Text(
                  tr(
                    'La orden solo se crea al confirmar el ingreso físico.',
                    'The order is created only when physical intake is confirmed.',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(tr('Cancelar', 'Cancel')),
            ),
            OutlinedButton(
              onPressed: () {
                if (form.currentState!.validate()) {
                  Navigator.pop(dialogContext, false);
                }
              },
              child: Text(
                tr(
                  'Registrar cliente y equipo',
                  'Register customer and device',
                ),
              ),
            ),
            FilledButton(
              onPressed: () {
                if (form.currentState!.validate()) {
                  Navigator.pop(dialogContext, true);
                }
              },
              child: Text(
                tr('Registrar y preparar orden', 'Register and prepare order'),
              ),
            ),
          ],
        );
      },
    ),
  );
  if (choice == null || !context.mounted) return null;
  final device = await WebIntake(db).convert(
    inquiry['server_id'] as int,
    customerId: customerId,
    deviceId: deviceId,
    brand: brand,
    model: model,
  );
  if (choice && context.mounted) {
    try {
      final pending = await WebIntake(db).pending(device);
      final source = pending.where((s) => s['referencia'] == ref).firstOrNull;
      if (!context.mounted) return device['customer_id'] as int;
      if (source == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                'Esta consulta ya tiene una orden.',
                'This inquiry already has an order.',
              ),
            ),
          ),
        );
      } else {
        await _createIntakeOrder(context, device, source: source);
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                'Cliente y equipo guardados. No se pudo crear la orden.',
                'Customer and device saved. Could not create order.',
              ),
            ),
          ),
        );
      }
    }
  }
  return device['customer_id'] as int;
}

Future<String?> _createIntakeOrder(
  BuildContext context,
  Map<String, Object?> device, {
  Map<String, Object?>? source,
}) async {
  final reception = await showDialog<_ReceptionData>(
    context: context,
    builder: (_) => _ReceptionDialog(
      deviceLabel: _deviceLabel(device),
      initialIssue: WebIntake.text(source?['falla']),
    ),
  );
  if (!context.mounted || reception == null) return null;
  final db = await _openWorkshop();
  final code = await _persistIntakeOrder(db, device, reception, source: source);
  unawaited(V370PublicTrackingSync.instance.refresh());
  if (context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: V370Text('Orden $code creada.')));
  }
  return code;
}

Future<String> _persistIntakeOrder(
  Database db,
  Map<String, Object?> device,
  _ReceptionData reception, {
  Map<String, Object?>? source,
}) async {
  if (reception.issue.trim().isEmpty) throw StateError('Missing issue');
  return db.transaction((txn) async {
    final reference = source?['referencia'];
    if (source != null && (reference is! String || reference.isEmpty)) {
      throw StateError('Invalid inquiry reference');
    }
    if (reference != null) {
      final rows = await txn.query(
        'devices',
        where: 'id=?',
        whereArgs: [device['id']],
      );
      if (rows.length != 1 ||
          !WebIntake.snapshots(rows.single['web_intake_json'])
              .any((s) => s['referencia'] == reference)) {
        throw StateError('Missing inquiry reference');
      }
      if ((await txn.query(
        'work_orders',
        where: 'web_inquiry_ref=?',
        whereArgs: [reference],
        limit: 1,
      )).isNotEmpty) {
        throw StateError('Order already created');
      }
    }
    final id = await _reserveOrderNumber(txn);
    final code = V370OrderCode.format(id);
    await txn.insert('work_orders', {
      'id': id,
      'device_id': device['id'],
      'code': code,
      'issue': reception.issue,
      'received_accessories': reception.accessories,
      'intake_notes': reception.notes,
      'received_at': DateTime.now().millisecondsSinceEpoch,
      'status': reception.status,
      'web_inquiry_ref': ?reference,
    });
    await V370PublicTracking.ensureForOrder(txn, id);
    return code;
  });
}

@visibleForTesting
Future<String> createWorkshopOrderFromWebForTesting(
  Database db,
  Map<String, Object?> device,
  Map<String, Object?> source,
  String issue,
) => _persistIntakeOrder(db, device, (
  issue: issue,
  accessories: null,
  notes: null,
  status: 'Pendiente',
), source: source);

Future<bool> openWorkshopWebCustomer(BuildContext context, int id) async {
  final db = await _openWorkshop();
  final rows = await db.query(
    'customers',
    columns: ['id', 'name', 'phone'],
    where: 'id = ?',
    whereArgs: [id],
  );
  if (rows.isEmpty || !context.mounted) return false;
  final row = rows.single;
  await Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (_) => _CustomerDetails(
        customer: {
          'customer_id': row['id'],
          'customer': row['name'],
          'customer_phone': row['phone'],
        },
      ),
    ),
  );
  return true;
}

class _NewCustomerDialog extends StatefulWidget {
  const _NewCustomerDialog();

  @override
  State<_NewCustomerDialog> createState() => _NewCustomerDialogState();
}

class _NewCustomerDialogState extends State<_NewCustomerDialog> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _emailInput = TextEditingController();
  String _address = '';
  bool _saving = false;
  String? _error;

  String get _normalizedPhone =>
      _phone.text.trim().replaceAll(RegExp(r'[\s().-]'), '');

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _emailInput.dispose();
    super.dispose();
  }

  String _duplicatePhone(Object? value) =>
      (value ?? '').toString().replaceAll(RegExp(r'[^0-9]'), '');

  Future<bool> _showExistingCustomers(
    Database db,
    String phone,
    String email,
  ) async {
    final rows = await db.query(
      'customers',
      columns: ['id', 'name', 'phone', 'email'],
      orderBy: 'name COLLATE NOCASE',
    );
    final normalizedPhone = _duplicatePhone(phone);
    final normalizedEmail = email.trim().toLowerCase();
    final matches = <({Map<String, Object?> row, String reason})>[];
    for (final row in rows) {
      final samePhone =
          normalizedPhone.isNotEmpty &&
          _duplicatePhone(row['phone']) == normalizedPhone;
      final sameEmail =
          normalizedEmail.isNotEmpty &&
          (row['email'] ?? '').toString().trim().toLowerCase() ==
              normalizedEmail;
      if (samePhone || sameEmail) {
        matches.add((
          row: row,
          reason: samePhone && sameEmail
              ? 'Coinciden teléfono y correo'
              : samePhone
              ? 'Coincide el teléfono'
              : 'Coincide el correo',
        ));
      }
    }
    if (matches.isEmpty) return false;
    if (!mounted) return true;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: const V370Text('Cliente ya registrado'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const V370Text(
                'El teléfono o correo ya pertenece a otra ficha. '
                'No se creará un duplicado. Abrí la ficha para revisarla o actualizarla.',
              ),
              const SizedBox(height: 12),
              for (final match in matches.take(10))
                ListTile(
                  title: Text((match.row['name'] ?? '').toString()),
                  subtitle: Text(
                    '${match.reason}\n${match.row['phone'] ?? ''}',
                  ),
                  isThreeLine: true,
                  trailing: const V370Icon(Icons.open_in_new),
                  onTap: () async {
                    await Navigator.of(dialogContext).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => _CustomerDetails(
                          customer: {
                            'customer_id': match.row['id'],
                            'customer': match.row['name'],
                            'customer_phone': match.row['phone'],
                          },
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const V370Text('Volver al formulario'),
          ),
        ],
      ),
    );
    return true;
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    final name = _name.text.trim();
    final phone = _normalizedPhone;
    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final db = await _openWorkshop();
      final duplicate = await _showExistingCustomers(
        db,
        phone,
        _emailInput.text,
      );
      if (!mounted) return;
      if (duplicate) {
        setState(() => _saving = false);
        return;
      }
      final customer = <String, Object?>{
        'name': name,
        'phone': phone.isEmpty ? null : phone,
        'email': _emailInput.text.trim().isEmpty
            ? null
            : _emailInput.text.trim().toLowerCase(),
        'address': _address.isEmpty ? null : _address,
        'sync_uid': V370CustomerUid.newUid(),
      };
      final id = await db.insert('customers', customer);
      if (!mounted) return;
      Navigator.of(context).pop(<String, Object?>{
        ...customer,
        'customer_id': id,
        'customer': name,
        'customer_phone': customer['phone'],
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'No se pudo guardar el cliente. Volvé a intentar.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    v370WatchLanguage(context);
    return PopScope(
      canPop: !_saving,
      child: AlertDialog(
        scrollable: true,
        backgroundColor: v370UiColor(context, const Color(0xff22272f)),
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: v370UiColor(context, const Color(0xff454b55)),
          ),
        ),
        title: const V370Text('Nuevo cliente'),
        content: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _name,
                enabled: !_saving,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: v370UiNullable('Nombre'),
                  border: OutlineInputBorder(),
                ),
                validator: (value) => (value ?? '').trim().isEmpty
                    ? v370UiLabel('Ingresá el nombre.')
                    : null,
              ),
              TextFormField(
                controller: _phone,
                enabled: !_saving,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(
                  labelText: v370UiNullable('Teléfono opcional'),
                  border: OutlineInputBorder(),
                ),
                validator: (_) {
                  final phone = _normalizedPhone;
                  if (_phone.text.trim().isEmpty ||
                      RegExp(r'^\+?[0-9]{6,15}$').hasMatch(phone)) {
                    return null;
                  }
                  return v370UiLabel('Ingresá un teléfono válido.');
                },
              ),
              TextFormField(
                controller: _emailInput,
                enabled: !_saving,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                decoration: InputDecoration(
                  labelText: v370UiNullable('Correo electrónico opcional'),
                  border: OutlineInputBorder(),
                ),
                validator: (value) {
                  final email = (value ?? '').trim();
                  if (email.isEmpty ||
                      RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
                    return null;
                  }
                  return v370UiLabel('Ingresá un correo válido.');
                },
              ),
              TextFormField(
                enabled: !_saving,
                keyboardType: TextInputType.streetAddress,
                decoration: InputDecoration(
                  labelText: v370UiNullable('Dirección'),
                  border: OutlineInputBorder(),
                ),
                onChanged: (value) => _address = value.trim(),
              ),
              if (_error != null) V370Text(_error!),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _saving ? null : () => Navigator.of(context).pop(),
            child: const V370Text('Cancelar'),
          ),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: V370Text(_saving ? 'Guardando…' : 'Guardar'),
          ),
        ],
      ),
    );
  }
}

extension on _CustomerDetailsState {
  Future<String?> _askRequiredText({
    required String title,
    required String label,
    int maxLines = 1,
    String initialValue = '',
  }) {
    final form = GlobalKey<FormState>();
    var value = initialValue;

    return showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: V370Text(title),
        content: Form(
          key: form,
          child: TextFormField(
            initialValue: initialValue,
            autofocus: true,
            maxLines: maxLines,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: v370UiNullable(label)),
            onChanged: (text) => value = text.trim(),
            validator: (text) => (text ?? '').trim().isEmpty
                ? v370UiLabel('Completá este campo.')
                : null,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const V370Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) {
                Navigator.of(dialogContext).pop(value);
              }
            },
            child: const V370Text('Guardar'),
          ),
        ],
      ),
    );
  }

  Future<void> _addDevice() => _saveDevice();

  Future<void> _addOrder(Map<String, Object?> device) async {
    try {
      final pending = await WebIntake(await _openWorkshop()).pending(device);
      if (!mounted) return;
      Map<String, Object?>? source;
      if (pending.isNotEmpty) {
        final selected = await showDialog<int>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const V370Text('Falla declarada'),
            scrollable: true,
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < pending.length; i++)
                  ListTile(
                    title: Text(WebIntake.text(pending[i]['falla'])),
                    subtitle: Text(
                      WebIntake.text(pending[i]['fecha_recepcion']),
                    ),
                    onTap: () => Navigator.pop(dialogContext, i),
                  ),
                ListTile(
                  title: const Text('Nueva falla / New issue'),
                  onTap: () => Navigator.pop(dialogContext, -1),
                ),
              ],
            ),
          ),
        );
        if (!mounted || selected == null) return;
        if (selected >= 0) source = pending[selected];
      }
      final code = await _createIntakeOrder(context, device, source: source);
      if (mounted && code != null) _reload();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: V370Text('No se pudo crear la orden.')),
      );
    }
  }
}

class _OrderCustomerPicker extends StatefulWidget {
  const _OrderCustomerPicker();

  @override
  State<_OrderCustomerPicker> createState() => _OrderCustomerPickerState();
}

class _OrderCustomerPickerState extends State<_OrderCustomerPicker> {
  late var _customers = _readCustomers();

  Future<void> _createCustomerForOrder() async {
    final customer = await showDialog<Map<String, Object?>>(
      context: context,
      builder: (_) => const _NewCustomerDialog(),
    );
    if (!mounted || customer == null) return;
    Navigator.of(context).pop(customer);
  }

  @override
  Widget build(BuildContext context) {
    v370WatchLanguage(context);
    // Encabezado de alta de orden.
    return OrdenSocBackdrop(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: OrdenSocHeader(
          title: const V370Text('Nueva orden'),
          headerActions: const [],
          showSectionMenu: false,
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: IconButton(
                onPressed: _createCustomerForOrder,
                icon: const V370Icon(Icons.person_add_outlined),
                tooltip: v370UiNullable('Nuevo cliente'),
              ),
            ),
          ],
        ),
        body: FutureBuilder<List<Map<String, Object?>>>(
          future: _customers,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Center(
                child: OutlinedButton(
                  onPressed: () => setState(() {
                    _customers = _readCustomers();
                  }),
                  child: const V370Text(
                    'No se pudo cargar Clientes. Reintentar',
                  ),
                ),
              );
            }

            final customers = snapshot.requireData;
            if (customers.isEmpty) {
              return const Center(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: V370Text(
                    'Todavía no hay clientes. Tocá Nuevo cliente para continuar.',
                  ),
                ),
              );
            }

            return ListView.builder(
              padding: const EdgeInsets.all(16),

              itemCount: customers.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: V370Text(
                      'Elegir cliente',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  );
                }
                final customer = customers[index - 1];

                return Card(
                  child: ListTile(
                    leading: const V370Icon(Icons.person_outline),
                    title: Text(customer['customer'] as String),
                    subtitle: V370Text(
                      customer['customer_phone'] as String? ??
                          'Sin teléfono registrado',
                    ),
                    trailing: const V370Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).pop(customer),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

enum _DeleteTarget { order, device, customer }

Future<void> _deleteWorkshopRecord(
  BuildContext context,
  _DeleteTarget target,
  Object id, {
  VoidCallback? onDeleted,
}) async {
  final label = switch (target) {
    _DeleteTarget.order => 'orden',
    _DeleteTarget.device => 'equipo',
    _DeleteTarget.customer => 'cliente',
  };

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text('Eliminar $label'),
      content: V370Text(switch (target) {
        _DeleteTarget.order => 'Se eliminarán la orden y su historial. Las salidas de inventario se conservarán; devolvé antes los repuestos que vuelvan físicamente al stock.',
        _DeleteTarget.device => 'Solo se puede eliminar un equipo sin órdenes.',
        _DeleteTarget.customer =>
          'Solo se puede eliminar un cliente sin equipos.',
      }),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const V370Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(dialogContext).colorScheme.error,
            foregroundColor: Theme.of(dialogContext).colorScheme.onError,
          ),
          child: V370Text(
            'Eliminar',
            style: TextStyle(
              color: v370UiColor(context, const Color(0xFFFF6675)),
            ),
          ),
        ),
      ],
    ),
  );
  if (!context.mounted || confirmed != true) return;

  try {
    final db = await _openWorkshop();
    final deleted = await db.transaction((txn) async {
      return switch (target) {
        _DeleteTarget.order => txn.delete(
          'work_orders',
          where:
              'code = ? AND NOT EXISTS '
              '(SELECT 1 FROM order_payments WHERE order_id = work_orders.id)',
          whereArgs: [id],
        ),
        _DeleteTarget.device => txn.delete(
          'devices',
          where:
              'id = ? AND NOT EXISTS '
              '(SELECT 1 FROM work_orders WHERE device_id = devices.id)',
          whereArgs: [id],
        ),
        _DeleteTarget.customer => txn.delete(
          'customers',
          where:
              'id = ? AND NOT EXISTS '
              '(SELECT 1 FROM devices WHERE customer_id = customers.id)',
          whereArgs: [id],
        ),
      };
    });

    if (!context.mounted) return;
    if (deleted != 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: V370Text(switch (target) {
            _DeleteTarget.order =>
              'La orden tiene cobros registrados o ya no está disponible.',
            _DeleteTarget.device =>
              'El equipo tiene órdenes asociadas o ya no está disponible.',
            _DeleteTarget.customer =>
              'El cliente tiene equipos asociados o ya no está disponible.',
          }),
        ),
      );
      return;
    }

    if (target == _DeleteTarget.customer) {}
    if (onDeleted != null) {
      onDeleted();
    } else if (ModalRoute.of(context)?.isCurrent == true) {
      Navigator.of(context).pop();
    }
  } catch (_) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('No se pudo eliminar el registro de $label.')),
    );
  }
}

Future<void> _createOrderSequence(Database db) async {
  await db.execute('''
    CREATE TABLE order_sequence (
      id INTEGER PRIMARY KEY CHECK (id = 1),
      last_number INTEGER NOT NULL
    )
  ''');
  await db.execute('''
    INSERT INTO order_sequence (id, last_number)
    SELECT 1, COALESCE(MAX(id), 0) FROM work_orders
  ''');
}

Future<void> _migrateOrderCodes(DatabaseExecutor db) async {
  // onUpgrade is already transactional. Keep the primary keys and relations.
  final sequence = (await db.query('order_sequence')).single;
  var highWater = sequence['last_number'] as int;
  if (highWater < 0 || highWater > V370OrderCode.maxNumber) {
    throw const FormatException('Numeración de órdenes inválida.');
  }
  final orders = await db.query('work_orders', columns: ['id', 'code']);
  final planned = <int, String>{};
  final used = <String>{};
  for (final row in orders) {
    final id = row['id'] as int;
    final number = V370OrderCode.parse(row['code'] as String);
    if (number == null) {
      throw const FormatException('Hay un código de orden inválido.');
    }
    final code = V370OrderCode.format(number);
    if (!used.add(code)) {
      throw const FormatException('Hay códigos de orden duplicados.');
    }
    planned[id] = code;
    highWater = math.max(highWater, math.max(id, number));
  }
  for (final entry in planned.entries) {
    await db.update(
      'work_orders',
      {'code': entry.value},
      where: 'id = ?',
      whereArgs: [entry.key],
    );
  }
  await db.execute('''
    UPDATE stock_movements SET order_code = (
      SELECT code FROM work_orders WHERE id = stock_movements.order_id
    ) WHERE order_id IS NOT NULL
  ''');
  // Deleted orders may still be referenced in the stock movement history.
  final detached = await db.query(
    'stock_movements',
    columns: ['id', 'order_code'],
    where: 'order_id IS NULL AND order_code IS NOT NULL',
  );
  for (final row in detached) {
    final number = V370OrderCode.parse(row['order_code'] as String);
    if (number == null) continue; // Preserve unknown historical references.
    highWater = math.max(highWater, number);
    await db.update(
      'stock_movements',
      {'order_code': V370OrderCode.format(number)},
      where: 'id = ?',
      whereArgs: [row['id']],
    );
  }
  await db.update('order_sequence', {
    'last_number': highWater,
  }, where: 'id = 1');
}

Future<int> _reserveOrderNumber(Transaction txn) async {
  await txn.rawUpdate('''
    UPDATE order_sequence
    SET last_number = MAX(
      last_number,
      (SELECT COALESCE(MAX(id), 0) FROM work_orders)
    ) + 1
    WHERE id = 1
  ''');
  final rows = await txn.query(
    'order_sequence',
    columns: ['last_number'],
    where: 'id = 1',
  );
  final number = rows.single['last_number'] as int;
  if (number > V370OrderCode.maxNumber) {
    throw StateError('Order sequence exhausted');
  }
  return number;
}

String _budgetReference(Object? id) => 'PR-${id.toString().padLeft(6, '0')}';

Future<void> _createBudgets(Database db) async {
  await db.execute('''
    CREATE TABLE budgets (
      id INTEGER PRIMARY KEY,
      order_id INTEGER NOT NULL UNIQUE
        REFERENCES work_orders(id) ON DELETE CASCADE
    )
  ''');
  await db.execute('''
    CREATE TABLE budget_items (
      id INTEGER PRIMARY KEY,
      budget_id INTEGER NOT NULL
        REFERENCES budgets(id) ON DELETE CASCADE,
      description TEXT NOT NULL,
      amount_cents INTEGER NOT NULL CHECK (amount_cents >= 0)
    )
  ''');
}

Future<List<Map<String, Object?>>> _readBudgets(String? orderCode) async {
  final db = await _openWorkshop();
  return db.rawQuery(
    '''
    SELECT b.id, o.code, TRIM(COALESCE(d.brand || ' ', '') || d.model) AS model, c.name AS customer,
           b.validity_days, b.warranty, b.notes,
           COALESCE(SUM(i.amount_cents), 0) AS total_cents
    FROM budgets b
    JOIN work_orders o ON o.id = b.order_id
    JOIN devices d ON d.id = o.device_id
    JOIN customers c ON c.id = d.customer_id
    LEFT JOIN budget_items i ON i.budget_id = b.id
    WHERE (? IS NULL OR o.code = ?)
    GROUP BY b.id, o.code, d.model, c.name
    ORDER BY b.id DESC
    ''',
    [orderCode, orderCode],
  );
}

String _budgetAmount(int cents) => _money(cents);

class WorkshopBudgetsLink extends StatelessWidget {
  const WorkshopBudgetsLink({super.key});

  @override
  Widget build(BuildContext context) {
    v370WatchLanguage(context);
    return Card(
      child: ListTile(
        leading: const V370Icon(Icons.receipt_long_outlined),
        title: const V370Text('Presupuestos'),
        trailing: const V370Icon(Icons.chevron_right),
        onTap: () => Navigator.of(context).push<void>(
          MaterialPageRoute(builder: (_) => const WorkshopBudgetsPage()),
        ),
      ),
    );
  }
}

class _OrderBudgetLink extends StatelessWidget {
  const _OrderBudgetLink({required this.code, required this.onReturn});

  final String code;
  final VoidCallback onReturn;

  @override
  Widget build(BuildContext context) {
    v370WatchLanguage(context);
    return ListTile(
      leading: const V370Icon(Icons.receipt_long_outlined),
      title: const V370Text('Ver presupuesto'),
      trailing: const V370Icon(Icons.chevron_right),
      onTap: () async {
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => WorkshopBudgetsPage(orderCode: code),
          ),
        );
        if (context.mounted) onReturn();
      },
    );
  }
}

class WorkshopBudgetsPage extends StatefulWidget {
  const WorkshopBudgetsPage({super.key, this.orderCode});

  final String? orderCode;

  @override
  State<WorkshopBudgetsPage> createState() => _WorkshopBudgetsPageState();
}

class _WorkshopBudgetsPageState extends State<WorkshopBudgetsPage> {
  late Future<List<Map<String, Object?>>> _budgets = _readBudgets(
    widget.orderCode,
  );

  @override
  Widget build(BuildContext context) {
    v370WatchLanguage(context);
    return Scaffold(
      backgroundColor: v370UiColor(context, const Color(0xff11151d)),
      appBar: OrdenSocHeader(
        title: const V370Text('Presupuestos'),
        showSectionMenu: false,
      ),

      floatingActionButton: widget.orderCode == null
          ? null
          : FloatingActionButton.extended(
              icon: const V370Icon(Icons.edit_outlined),
              label: const V370Text('Crear o editar'),
              onPressed: () async {
                final saved = await Navigator.of(context).push<bool>(
                  MaterialPageRoute(
                    builder: (_) => _BudgetEditor(code: widget.orderCode!),
                  ),
                );
                if (mounted && saved == true) {
                  setState(() {
                    _budgets = _readBudgets(widget.orderCode);
                  });
                }
              },
            ),
      body: FutureBuilder(
        future: _budgets,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: OutlinedButton(
                onPressed: () => setState(() {
                  _budgets = _readBudgets(widget.orderCode);
                }),
                child: const V370Text(
                  'No se pudieron leer los presupuestos. Reintentar',
                ),
              ),
            );
          }

          final budgets = snapshot.requireData;
          if (budgets.isEmpty) {
            return const Center(
              child: V370Text('No hay presupuestos registrados.'),
            );
          }

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Chip(
                    label: V370Text('Presupuestos: ${budgets.length}'),
                  ),
                ),
              ),
              for (final (index, budget) in budgets.indexed)
                _budgetCard(budget, index),
            ],
          );
        },
      ),
    );
  }

  Widget _budgetCard(Map<String, Object?> budget, int index) {
    final theme = Theme.of(context);
    final accent = index.isEven
        ? v370UiColor(context, const Color(0xff10d9ef))
        : v370UiColor(context, const Color(0xffedaafb));
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: BorderSide(color: v370UiColor(context, const Color(0xff454b55))),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: v370UiColor(context, const Color(0xff1e2229)),
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () async {
            await Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => _BudgetDetails(
                  budget: budget,
                  showOrderLink: widget.orderCode == null,
                ),
              ),
            );
            if (mounted) {
              setState(() {
                _budgets = _readBudgets(widget.orderCode);
              });
            }
          },
          child: Stack(
            children: [
              PositionedDirectional(
                start: 0,
                top: 0,
                bottom: 0,
                width: 6,
                child: Ink(color: accent),
              ),
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 12, 14),
                child: LayoutBuilder(
                  builder: (context, constraints) => Row(
                    children: [
                      const V370Icon(Icons.assignment_outlined, size: 23),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              budget['customer'] as String,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              budget['model'] as String,
                              style: theme.textTheme.bodySmall,
                            ),
                            Text(
                              '${_budgetReference(budget['id'])} · ${budget['code']}',
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        constraints: BoxConstraints(
                          maxWidth: constraints.maxWidth * .40,
                        ),
                        decoration: BoxDecoration(
                          border: Border(
                            left: BorderSide(
                              color: v370UiColor(
                                context,
                                const Color(0xff555d68),
                              ),
                            ),
                          ),
                        ),
                        padding: const EdgeInsetsDirectional.only(start: 8),
                        child: Text(
                          _budgetAmount(budget['total_cents'] as int),
                          textAlign: TextAlign.end,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BudgetDetails extends StatefulWidget {
  const _BudgetDetails({required this.budget, required this.showOrderLink});

  final Map<String, Object?> budget;
  final bool showOrderLink;

  @override
  State<_BudgetDetails> createState() => _BudgetDetailsState();
}

class _BudgetDetailsState extends State<_BudgetDetails> {
  late var _items = _loadItems();
  bool _openingOrder = false;

  Future<void> _openRelatedOrder() async {
    if (_openingOrder) return;
    setState(() => _openingOrder = true);

    try {
      final orders = await _readOrders();
      if (!mounted) return;
      final code = widget.budget['code'];
      final order = orders.where((row) => row['code'] == code).firstOrNull;
      if (order == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: V370Text('La orden asociada ya no está disponible.'),
          ),
        );
        return;
      }

      await Navigator.of(context).push<void>(
        MaterialPageRoute(builder: (_) => _OrderDetails(order: order)),
      );
      if (mounted) {
        setState(() {
          _items = _loadItems();
        });
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: V370Text('No se pudo abrir la orden.')),
        );
      }
    } finally {
      if (mounted) setState(() => _openingOrder = false);
    }
  }

  Future<List<Map<String, Object?>>> _loadItems() async {
    final db = await _openWorkshop();
    return db.query(
      'budget_items',
      where: 'budget_id = ?',
      whereArgs: [widget.budget['id']],
      orderBy: 'id',
    );
  }

  @override
  Widget build(BuildContext context) {
    v370WatchLanguage(context);
    return Scaffold(
      backgroundColor: v370UiColor(context, const Color(0xff11151d)),
      appBar: OrdenSocHeader(
        title: V370Text('Presupuesto · ${widget.budget['code']}'),
        showSectionMenu: false,
      ),
      body: FutureBuilder(
        future: _items,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return const Center(child: V370Text('No se pudo leer el detalle.'));
          }

          final items = snapshot.requireData;
          final total = items.fold<int>(
            0,
            (sum, item) => sum + (item['amount_cents'] as int),
          );
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: ListTile(
                  leading: const V370Icon(Icons.person_outline),
                  title: Text(widget.budget['customer'] as String),
                  subtitle: Text(
                    '${widget.budget['model']}\n'
                    '${_budgetReference(widget.budget['id'])} · ${widget.budget['code']}',
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                color: v370UiColor(context, const Color(0xff263943)),
                child: ListTile(
                  title: V370Text(
                    'Total cotizado',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  trailing: Text(
                    _budgetAmount(total),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              V370Text(
                'Conceptos',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              if (items.isEmpty)
                const Card(child: ListTile(title: V370Text('Sin conceptos'))),
              for (final item in items)
                Card(
                  child: ListTile(
                    leading: const V370Icon(Icons.receipt_long_outlined),
                    title: Text(item['description'] as String),
                    subtitle: Text(
                      '${item['quantity']} × '
                      '${_budgetAmount((item['amount_cents'] as int) ~/ (item['quantity'] as int))}',
                    ),
                    trailing: Text(_budgetAmount(item['amount_cents'] as int)),
                  ),
                ),
              const SizedBox(height: 12),
              if (widget.budget['validity_days'] != null)
                ListTile(
                  title: const V370Text('Validez'),
                  trailing: V370Text('${widget.budget['validity_days']} días'),
                ),
              if (widget.budget['warranty'] case final String warranty)
                ListTile(
                  title: const V370Text('Garantía'),
                  subtitle: Text(warranty),
                ),
              if (widget.budget['notes'] case final String notes)
                ListTile(
                  title: const V370Text('Observaciones'),
                  subtitle: Text(notes),
                ),
              _WorkshopPdfButton(
                code: widget.budget['code'] as String,
                budget: true,
              ),
              if (widget.showOrderLink)
                OutlinedButton.icon(
                  onPressed: _openingOrder ? null : _openRelatedOrder,
                  icon: const V370Icon(Icons.receipt_long_outlined),
                  label: const V370Text('Ir a la orden'),
                ),
            ],
          );
        },
      ),
    );
  }
}

Future<void> _createCatalog(Database db) async {
  await db.execute('''
    CREATE TABLE suppliers (
      id INTEGER PRIMARY KEY,
      name TEXT NOT NULL,
      contact TEXT
    )
  ''');
  await db.execute('''
    CREATE TABLE stock_items (
      id INTEGER PRIMARY KEY,
      name TEXT NOT NULL,
      model TEXT NOT NULL,
      quantity INTEGER NOT NULL CHECK (quantity >= 0),
      supplier_id INTEGER REFERENCES suppliers(id) ON DELETE SET NULL
    )
  ''');
}

class WorkshopCatalogLink extends StatelessWidget {
  const WorkshopCatalogLink({
    super.key,
    required this.suppliers,
    this.supplierNavigation,
  });

  final Widget? supplierNavigation;

  final bool suppliers;

  @override
  Widget build(BuildContext context) {
    v370WatchLanguage(context);
    return Card(
      child: ListTile(
        leading: V370Icon(
          suppliers
              ? Icons.local_shipping_outlined
              : Icons.inventory_2_outlined,
        ),
        title: V370Text(suppliers ? 'Proveedores' : 'Inventario'),
        trailing: const V370Icon(Icons.chevron_right),
        onTap: () => Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => _CatalogPage(
              suppliers: suppliers,
              supplierNavigation: supplierNavigation,
            ),
          ),
        ),
      ),
    );
  }
}

class _CatalogPage extends StatefulWidget {
  const _CatalogPage({
    required this.suppliers,
    this.supplierId,
    this.supplierNavigation,
  });

  final Widget? supplierNavigation;

  final bool suppliers;
  final int? supplierId;

  @override
  State<_CatalogPage> createState() => _CatalogPageState();
}

class _CatalogPageState extends State<_CatalogPage> {
  late Future<List<Map<String, Object?>>> _rows = _load();
  String _search = '';

  Future<List<Map<String, Object?>>> _load() async {
    final db = await _openWorkshop();

    if (widget.supplierId case final supplierId?) {
      return db.rawQuery(
        '''
        SELECT s.*, i.name AS part, i.model, i.quantity
        FROM suppliers s
        LEFT JOIN stock_items i ON i.supplier_id = s.id
        WHERE s.id = ?
        ORDER BY i.name COLLATE NOCASE
        ''',
        [supplierId],
      );
    }

    if (widget.suppliers) {
      return db.query('suppliers', orderBy: 'name COLLATE NOCASE, id');
    }

    return db.rawQuery('''
      SELECT i.*, s.name AS supplier
      FROM stock_items i
      LEFT JOIN suppliers s ON s.id = i.supplier_id
      ORDER BY i.name COLLATE NOCASE, i.id
    ''');
  }

  Future<void> _openStockMovements(Map<String, Object?> item) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => _StockMovementsPage(item: item)),
    );
    if (mounted) {
      setState(() {
        _rows = _load();
      });
    }
  }

  Future<void> _editStockItem([Map<String, Object?>? item]) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _StockItemEditor(item: item),
    );
    if (mounted && saved == true) {
      setState(() {
        _rows = _load();
      });
    }
  }

  Future<void> _editSupplier([Map<String, Object?>? supplier]) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => _SupplierEditor(
          supplier: supplier,
          supplierNavigation: widget.supplierNavigation,
        ),
      ),
    );

    if (mounted && saved == true) {
      setState(() {
        _rows = _load();
      });
    }
  }

  Widget _supplierAccentCard(Widget child, Color accent) {
    return Card(
      color: v370UiColor(context, const Color(0xff22272f)),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: v370UiColor(context, const Color(0xff3d4652))),
      ),
      child: Stack(
        children: [
          child,
          Positioned(
            left: 1,
            top: 3,
            bottom: 3,
            width: 4,
            child: IgnorePointer(child: ColoredBox(color: accent)),
          ),
        ],
      ),
    );
  }

  Widget _supplierListTile(Map<String, Object?> supplier) {
    final savedPhone = (supplier['phone'] as String? ?? '').trim();
    final legacyContact = (supplier['contact'] as String? ?? '').trim();
    final legacyNumber = legacyContact.replaceAll(RegExp(r'[\s().-]'), '');
    final phone = savedPhone.isNotEmpty
        ? savedPhone
        : RegExp(r'^\+?[0-9]{6,15}$').hasMatch(legacyNumber)
        ? legacyContact
        : '';
    final number = phone.replaceAll(RegExp(r'[\s().-]'), '');
    final address = (supplier['address'] as String? ?? '').trim();
    final city = (supplier['city'] as String? ?? '').trim();
    final location = [
      if (address.isNotEmpty) address,
      if (city.isNotEmpty) city,
    ].join(', ');

    return ListTile(
      title: Text(
        supplier['name'] as String,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          V370Text(
            phone.isNotEmpty
                ? phone
                : (supplier['contact'] as String? ?? 'Sin contacto registrado'),
          ),
          if (location.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                location,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (phone.isNotEmpty)
            IconButton(
              tooltip: v370UiNullable('Abrir WhatsApp'),
              icon: FaIcon(
                FontAwesomeIcons.whatsapp,
                color: v370UiColor(context, const Color(0xFF66BD88)),
                size: 23,
              ),
              onPressed: () async {
                if (!RegExp(r'^\+[1-9][0-9]{5,14}$').hasMatch(number)) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: V370Text(
                        'Editá el teléfono e incluí + y el código de país.',
                      ),
                    ),
                  );
                  return;
                }
                await _SupplierContactDetails._open(
                  context,
                  Uri.https('wa.me', '/${number.substring(1)}'),
                );
              },
            ),
          const V370Icon(Icons.chevron_right),
        ],
      ),
      onTap: () => _openSupplier(supplier['id'] as int),
    );
  }

  bool _deletingSupplier = false;

  Future<void> _deleteSupplier(Map<String, Object?> supplier) async {
    if (_deletingSupplier) return;
    setState(() => _deletingSupplier = true);
    final route = ModalRoute.of(context);

    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const V370Text('Eliminar proveedor'),
          content: V370Text(
            'Se eliminarán la ficha de ${supplier['name']} y todos sus datos. '
            'Sus repuestos quedarán en Inventario sin proveedor asociado. '
            'Esta acción no se puede deshacer.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const V370Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: V370Text(
                'Eliminar',
                style: TextStyle(
                  color: v370UiColor(context, const Color(0xFFFF6675)),
                ),
              ),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true || route?.isCurrent != true) return;

      final db = await _openWorkshop();
      await db.delete(
        'suppliers',
        where: 'id = ?',
        whereArgs: [supplier['id']],
      );

      if (!mounted) return;
      if (route?.isCurrent == true) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: V370Text('Proveedor eliminado.')),
        );
        Navigator.of(context).pop();
      } else {
        setState(() {
          _rows = _load();
        });
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: V370Text('No se pudo eliminar el proveedor.')),
      );
    } finally {
      if (mounted) setState(() => _deletingSupplier = false);
    }
  }

  Future<void> _openSupplier(int id) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => _CatalogPage(
          suppliers: true,
          supplierId: id,
          supplierNavigation: widget.supplierNavigation,
        ),
      ),
    );
    if (mounted) {
      setState(() {
        _rows = _load();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    v370WatchLanguage(context);
    final isDetail = widget.supplierId != null;
    final title = isDetail
        ? 'Ficha del proveedor'
        : (widget.suppliers ? 'Proveedores' : 'Inventario');

    // Encabezado compartido de proveedores.
    final page = Scaffold(
      bottomNavigationBar: widget.supplierNavigation,
      backgroundColor: Colors.transparent,
      appBar: widget.suppliers
          ? OrdenSocHeader(
              title: V370Text(title),
              showSectionMenu: false,
              headerActions: [
                if (isDetail)
                  FutureBuilder<List<Map<String, Object?>>>(
                    future: _rows,
                    builder: (context, snapshot) {
                      final rows = snapshot.data;
                      if (snapshot.connectionState != ConnectionState.done ||
                          snapshot.hasError ||
                          rows == null ||
                          rows.isEmpty) {
                        return const SizedBox.shrink();
                      }
                      return IconButton(
                        tooltip: v370UiNullable('Editar proveedor'),
                        icon: const V370Icon(Icons.edit_outlined),
                        onPressed: () => _editSupplier(rows.first),
                      );
                    },
                  ),
              ],
            )
          : OrdenSocHeader(
              title: V370Text(title),
              showSectionMenu: false,
              actions: [
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: IconButton(
                    tooltip: v370UiNullable('Nuevo repuesto'),
                    icon: const V370Icon(Icons.add),
                    onPressed: () => _editStockItem(),
                  ),
                ),
              ],
            ),
      body: FutureBuilder<List<Map<String, Object?>>>(
        future: _rows,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done &&
              (widget.suppliers || !snapshot.hasData)) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: OutlinedButton(
                onPressed: () => setState(() {
                  _rows = _load();
                }),
                child: V370Text(
                  widget.suppliers
                      ? 'No se pudieron cargar los proveedores. Reintentar'
                      : 'No se pudo cargar Inventario. Reintentar',
                ),
              ),
            );
          }

          final rows = snapshot.requireData;
          if (!widget.suppliers && !isDetail) {
            return _InventoryContent(
              rows: rows,
              onEdit: (item) => _editStockItem(item),
              onAdjust: _openStockMovements,
              onSupplier: _openSupplier,
              onAdd: () => _editStockItem(),
              onProviders: () async {
                await Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => _CatalogPage(
                      suppliers: true,
                      supplierNavigation: widget.supplierNavigation,
                    ),
                  ),
                );
                if (mounted) {
                  setState(() {
                    _rows = _load();
                  });
                }
              },
            );
          }
          if (rows.isEmpty && isDetail) {
            return const Center(child: V370Text('Proveedor no disponible.'));
          }

          if (isDetail) {
            final supplier = rows.first;
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // Ficha de proveedor: identidad y contacto
                Card(
                  child: ListTile(
                    title: Text(
                      supplier['name'] as String,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    subtitle: Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.only(top: 4),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: supplier['active'] == 1
                                ? v370UiColor(context, const Color(0xff66bd88))
                                : v370UiColor(context, const Color(0xffaab2be)),
                          ),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: V370Text(
                          supplier['active'] == 1 ? 'Activo' : 'Inactivo',
                          style: TextStyle(
                            color: supplier['active'] == 1
                                ? v370UiColor(context, const Color(0xff66bd88))
                                : v370UiColor(context, const Color(0xffaab2be)),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const Divider(),
                _SupplierContactDetails(supplier: supplier),
                const Divider(),
                const ListTile(title: V370Text('Repuestos asociados')),

                if (supplier['part'] == null)
                  const ListTile(title: V370Text('Sin repuestos asociados')),
                for (final row in rows)
                  if (row['part'] != null)
                    ListTile(
                      title: Text(row['part'] as String),
                      subtitle: Text(row['model'] as String),
                      trailing: Text('${row['quantity']} unidades'),
                    ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: _deletingSupplier
                      ? null
                      : () => _deleteSupplier(supplier),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error,
                  ),
                  icon: const V370Icon(
                    Icons.delete_outline,
                    color: Color(0xFFFF6675),
                  ),
                  label: V370Text(
                    'Eliminar proveedor',
                    style: TextStyle(
                      color: v370UiColor(context, const Color(0xFFFF6675)),
                    ),
                  ),
                ),
              ],
            );
          }

          final matches = rows.where((row) {
            final name = row['name'] as String;
            final model = row['model'] as String? ?? '';
            return '$name $model'.toLowerCase().contains(_search);
          }).toList();

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (widget.suppliers) ...[
                _supplierAccentCard(
                  ListTile(
                    leading: const V370Icon(Icons.add_circle_outline),
                    title: const V370Text('Nuevo proveedor'),
                    trailing: const V370Icon(Icons.chevron_right),
                    onTap: () => _editSupplier(),
                  ),
                  v370UiColor(context, const Color(0xff00cbe7)),
                ),
                const SizedBox(height: 8),
              ],
              TextField(
                decoration: InputDecoration(
                  prefixIcon: const V370Icon(Icons.search),
                  border: widget.suppliers ? const OutlineInputBorder() : null,
                  labelText: v370UiNullable(
                    widget.suppliers
                        ? 'Buscar proveedor'
                        : 'Buscar repuesto o modelo',
                  ),
                ),
                onChanged: (value) =>
                    setState(() => _search = value.trim().toLowerCase()),
              ),
              const SizedBox(height: 12),
              if (rows.isEmpty)
                const ListTile(title: V370Text('Todavía no hay proveedores'))
              else if (matches.isEmpty)
                const ListTile(title: V370Text('Sin coincidencias')),
              for (final row in matches)
                _supplierAccentCard(
                  _supplierListTile(row),
                  v370UiColor(context, const Color(0xffc9a6f2)),
                ),
            ],
          );
        },
      ),
    );
    return OrdenSocBackdrop(child: page);
  }
}

class _OrderStatusBadge extends StatelessWidget {
  const _OrderStatusBadge({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    v370WatchLanguage(context);
    final theme = Theme.of(context);
    final accent = v370UiColor(context, _v370OrderStatusColor(status));

    return SizedBox(
      width: 112,
      height: 31,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: accent.withValues(alpha: 0.17),
          border: Border.all(color: accent.withValues(alpha: 0.52), width: 0.8),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 5),
          child: Center(
            child: V370Text(
              status == 'Retirado'
                  ? 'Entregado'
                  : status == 'Entregar'
                  ? 'Entregar'
                  : status,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall?.copyWith(
                color: accent,
                fontWeight: FontWeight.w700,
                fontSize: 11,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> _createOrderPhotos(Database db) async {
  await db.execute('''
    CREATE TABLE order_photos (
      id INTEGER PRIMARY KEY,
      order_id INTEGER NOT NULL
        REFERENCES work_orders(id) ON DELETE CASCADE,
      image BLOB NOT NULL
    )
  ''');
  await db.execute(
    'CREATE INDEX order_photos_order_idx ON order_photos(order_id, id)',
  );
}

class _OrderPhotos extends StatefulWidget {
  const _OrderPhotos({required this.code});

  final String code;

  @override
  State<_OrderPhotos> createState() => _OrderPhotosState();
}

class _OrderPhotosState extends State<_OrderPhotos> {
  late var _photos = _load();
  bool _busy = false;

  Future<List<Map<String, Object?>>> _load() async {
    final db = await _openWorkshop();
    return db.rawQuery(
      '''
      SELECT p.id, p.image
      FROM order_photos p
      JOIN work_orders o ON o.id = p.order_id
      WHERE o.code = ?
      ORDER BY p.id DESC
    ''',
      [widget.code],
    );
  }

  Future<void> _change(
    Future<void> Function() action,
    String errorMessage,
  ) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      if (mounted) {
        setState(() {
          _photos = _load();
        });
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: V370Text(errorMessage)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _add(ImageSource source) => _change(() async {
    final file = await ImagePicker().pickImage(
      source: source,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 75,
    );
    if (!mounted || file == null) return;
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty || bytes.length > 750 * 1024) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: V370Text('Elegí una imagen válida de hasta 750 KB.'),
          ),
        );
      }
      return;
    }

    final db = await _openWorkshop();
    final inserted = await db.rawInsert(
      '''
      INSERT INTO order_photos (order_id, image, attached_at)
      VALUES ((SELECT id FROM work_orders WHERE code = ?), ?, ?)
    ''',
      [widget.code, bytes, DateTime.now().millisecondsSinceEpoch],
    );
    if (inserted < 1) throw StateError('No se guardó la foto.');
  }, 'No se pudo agregar la foto.');

  Future<void> _remove(int id) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const V370Text('Quitar foto'),
        content: const V370Text('¿Querés quitar esta foto de la orden?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(false),
            child: const V370Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialog).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialog).colorScheme.error,
              foregroundColor: Theme.of(dialog).colorScheme.onError,
            ),
            child: const V370Text('Quitar'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    await _change(() async {
      final db = await _openWorkshop();
      await db.delete(
        'order_photos',
        where:
            'id = ? AND order_id IN '
            '(SELECT id FROM work_orders WHERE code = ?)',
        whereArgs: [id, widget.code],
      );
    }, 'No se pudo quitar la foto.');
  }

  void _view(List<Map<String, Object?>> photos, int initialIndex) {
    var index = initialIndex;
    showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => Dialog(
          backgroundColor: v370UiColor(context, const Color(0xff22272f)),
          child: SizedBox(
            height: MediaQuery.sizeOf(context).height * .65,
            child: Column(
              children: [
                Expanded(
                  child: InteractiveViewer(
                    key: ValueKey(index),
                    child: Center(
                      child: Image.memory(
                        photos[index]['image'] as Uint8List,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) =>
                            const V370Text('No se pudo mostrar la foto.'),
                      ),
                    ),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    IconButton(
                      tooltip: v370UiNullable('Foto anterior'),
                      onPressed: index == 0
                          ? null
                          : () => setDialogState(() => index--),
                      icon: const V370Icon(Icons.chevron_left),
                    ),
                    Text('${index + 1} / ${photos.length}'),
                    IconButton(
                      tooltip: v370UiNullable('Foto siguiente'),
                      onPressed: index == photos.length - 1
                          ? null
                          : () => setDialogState(() => index++),
                      icon: const V370Icon(Icons.chevron_right),
                    ),
                    IconButton(
                      tooltip: v370UiNullable('Cerrar fotos'),
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      icon: const V370Icon(Icons.close),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    v370WatchLanguage(context);
    return PopScope(
      canPop: !_busy,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          V370Text('Fotos', style: Theme.of(context).textTheme.titleLarge),
          Wrap(
            children: [
              TextButton.icon(
                onPressed: _busy ? null : () => _add(ImageSource.camera),
                icon: const V370Icon(Icons.photo_camera_outlined),
                label: const V370Text('Sacar foto'),
              ),
              TextButton.icon(
                onPressed: _busy ? null : () => _add(ImageSource.gallery),
                icon: const V370Icon(Icons.photo_library_outlined),
                label: const V370Text('Galería'),
              ),
            ],
          ),
          FutureBuilder<List<Map<String, Object?>>>(
            future: _photos,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const LinearProgressIndicator();
              }
              if (snapshot.hasError) {
                return TextButton(
                  onPressed: _busy
                      ? null
                      : () => setState(() {
                          _photos = _load();
                        }),
                  child: const V370Text(
                    'No se pudieron leer las fotos. Reintentar',
                  ),
                );
              }
              final photos = snapshot.requireData;
              if (photos.isEmpty) {
                return const V370Text('Todavía no hay fotos adjuntas.');
              }
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (index, photo) in photos.indexed)
                    Card(
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          InkWell(
                            onTap: () => _view(photos, index),
                            child: Image.memory(
                              photo['image'] as Uint8List,
                              width: 112,
                              height: 88,
                              cacheWidth: 224,
                              fit: BoxFit.cover,
                            ),
                          ),
                          IconButton(
                            tooltip: v370UiNullable('Quitar foto'),
                            onPressed: _busy
                                ? null
                                : () => _remove(photo['id'] as int),
                            icon: const V370Icon(
                              Icons.delete_outline,
                              color: Color(0xFFFF6675),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

Future<void> _addCustomerEmail(Database db) =>
    db.execute('ALTER TABLE customers ADD COLUMN email TEXT');

class _CustomerEmailTile extends StatefulWidget {
  const _CustomerEmailTile({required this.customerId});

  final int customerId;

  @override
  State<_CustomerEmailTile> createState() => _CustomerEmailTileState();
}

class _CustomerEmailTileState extends State<_CustomerEmailTile> {
  late Future<String?> _email = _load();
  bool _saving = false;

  Future<String?> _load() async {
    final db = await _openWorkshop();
    final rows = await db.query(
      'customers',
      columns: ['email'],
      where: 'id = ?',
      whereArgs: [widget.customerId],
    );
    return rows.single['email'] as String?;
  }

  Future<void> _edit(String? current) async {
    final form = GlobalKey<FormState>();
    var input = current ?? '';

    final email = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: const V370Text('Correo de contacto'),
        content: Form(
          key: form,
          child: TextFormField(
            initialValue: input,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            decoration: InputDecoration(
              labelText: v370UiNullable('Correo electrónico'),
              helperText: v370UiNullable('Dejalo vacío para quitarlo.'),
            ),
            onChanged: (value) => input = value.trim(),
            validator: (value) {
              final text = (value ?? '').trim();
              if (text.isEmpty ||
                  RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(text)) {
                return null;
              }
              return v370UiLabel('Ingresá un correo válido.');
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const V370Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) {
                Navigator.of(dialogContext).pop(input);
              }
            },
            child: const V370Text('Guardar'),
          ),
        ],
      ),
    );

    if (!mounted || email == null || _saving) return;
    final value = email.isEmpty ? null : email;
    if (value == current) return;

    setState(() => _saving = true);
    try {
      final db = await _openWorkshop();
      if (value != null) {
        final others = await db.query(
          'customers',
          columns: ['id'],
          where: 'id != ? AND lower(trim(email)) = ?',
          whereArgs: [widget.customerId, value.toLowerCase()],
        );
        if (others.isNotEmpty) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: V370Text(
                  'Ese correo ya pertenece a otro cliente. Revisá la ficha existente.',
                ),
              ),
            );
          }
          return;
        }
      }
      final updated = await db.update(
        'customers',
        {'email': value},
        where: 'id = ?',
        whereArgs: [widget.customerId],
      );
      if (updated != 1) throw StateError('Cliente no encontrado.');
      if (mounted) {
        setState(() {
          _email = Future.value(value);
        });
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: V370Text('No se pudo guardar el correo.')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    v370WatchLanguage(context);
    return Card(
      child: FutureBuilder<String?>(
        future: _email,
        builder: (context, snapshot) {
          final loaded = snapshot.connectionState == ConnectionState.done;
          return ListTile(
            leading: const V370Icon(Icons.email_outlined),
            title: const V370Text('Correo de contacto'),
            subtitle: V370Text(
              snapshot.hasError
                  ? 'No se pudo leer el correo. Tocá para reintentar.'
                  : !loaded
                  ? 'Cargando…'
                  : snapshot.data ?? 'Sin correo registrado',
            ),
            trailing: const V370Icon(Icons.edit_outlined),
            onTap: !loaded || _saving
                ? null
                : snapshot.hasError
                ? () => setState(() {
                    _email = _load();
                  })
                : () => _edit(snapshot.data),
          );
        },
      ),
    );
  }
}

class _CustomerAddressTile extends StatefulWidget {
  const _CustomerAddressTile({required this.customerId});

  final int customerId;

  @override
  State<_CustomerAddressTile> createState() => _CustomerAddressTileState();
}

class _CustomerAddressTileState extends State<_CustomerAddressTile> {
  late Future<String?> _address = _load();
  bool _saving = false;

  Future<String?> _load() async {
    final db = await _openWorkshop();
    final rows = await db.query(
      'customers',
      columns: ['address'],
      where: 'id = ?',
      whereArgs: [widget.customerId],
    );
    return rows.single['address'] as String?;
  }

  Future<void> _edit(String? current) async {
    var input = current ?? '';

    final address = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        scrollable: true,
        title: const V370Text('Dirección del cliente'),
        content: TextFormField(
          initialValue: input,
          keyboardType: TextInputType.streetAddress,
          decoration: InputDecoration(
            labelText: v370UiNullable('Dirección'),
            helperText: v370UiNullable('Dejalo vacío para quitarlo.'),
          ),
          onChanged: (value) => input = value.trim(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const V370Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(dialogContext).pop(input);
            },
            child: const V370Text('Guardar'),
          ),
        ],
      ),
    );

    if (!mounted || address == null || _saving) return;
    final value = address.isEmpty ? null : address;
    if (value == current) return;

    setState(() => _saving = true);
    try {
      final db = await _openWorkshop();
      final updated = await db.update(
        'customers',
        {'address': value},
        where: 'id = ?',
        whereArgs: [widget.customerId],
      );
      if (updated != 1) throw StateError('Cliente no encontrado.');
      if (mounted) {
        setState(() {
          _address = Future.value(value);
        });
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: V370Text('No se pudo guardar la dirección.')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    v370WatchLanguage(context);
    return Card(
      child: FutureBuilder<String?>(
        future: _address,
        builder: (context, snapshot) {
          final loaded = snapshot.connectionState == ConnectionState.done;
          return ListTile(
            leading: const V370Icon(Icons.location_on_outlined),
            title: const V370Text('Dirección del cliente'),
            subtitle: V370Text(
              snapshot.hasError
                  ? 'No se pudo leer la dirección. Tocá para reintentar.'
                  : !loaded
                  ? 'Cargando…'
                  : snapshot.data ?? 'Sin dirección registrada',
            ),
            trailing: const V370Icon(Icons.edit_outlined),
            onTap: !loaded || _saving
                ? null
                : snapshot.hasError
                ? () => setState(() {
                    _address = _load();
                  })
                : () => _edit(snapshot.data),
          );
        },
      ),
    );
  }
}

Future<void> _addBudgetQuantity(Database db) => db.execute(
  'ALTER TABLE budget_items ADD COLUMN quantity INTEGER NOT NULL DEFAULT 1',
);

typedef _BudgetLine = ({
  String description,
  int quantity,
  int unitCents,
  int? stockItemId,
});

class _BudgetEditor extends StatefulWidget {
  const _BudgetEditor({required this.code});

  final String code;

  @override
  State<_BudgetEditor> createState() => _BudgetEditorState();
}

class _BudgetEditorState extends State<_BudgetEditor> {
  final _lines = <_BudgetLine>[];
  List<Map<String, Object?>> _usedParts = [];
  bool _loading = true;
  bool _saving = false;
  bool _loadFailed = false;
  String? _error;
  String _validity = '';
  String _warranty = '';
  String _notes = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final db = await _openWorkshop();
      final finance = await _readOrderFinance(db, widget.code);
      if (!mounted) return;
      final rows = await db.rawQuery(
        '''
        SELECT i.description, i.quantity, i.amount_cents, i.stock_item_id
        FROM budget_items i
        JOIN budgets b ON b.id = i.budget_id
        JOIN work_orders o ON o.id = b.order_id
        WHERE o.code = ?
        ORDER BY i.id
      ''',
        [widget.code],
      );

      final usedParts = await _readUsedParts(widget.code);
      if (!mounted) return;
      setState(() {
        _usedParts = usedParts;
        _validity = finance.validityDays?.toString() ?? '';
        _warranty = finance.warranty ?? '';
        _notes = finance.notes ?? '';
        for (final row in rows) {
          final quantity = row['quantity'] as int;
          _lines.add((
            description: row['description'] as String,
            quantity: quantity,
            unitCents: (row['amount_cents'] as int) ~/ quantity,
            stockItemId: row['stock_item_id'] as int?,
          ));
        }
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadFailed = true;
        _error = 'No se pudo cargar el presupuesto. Volvé a abrirlo.';
      });
    }
  }

  int? _parsePrice(String input) {
    return _parseAmount(input);
  }

  Future<void> _linkPart(Map<String, Object?> part) async {
    if (_saving || _loading || _loadFailed) return;
    final stockId = part['id'] as int;
    final linkedIndex = _lines.indexWhere(
      (line) => line.stockItemId == stockId,
    );
    if (linkedIndex >= 0) {
      await _editLine(linkedIndex);
      return;
    }
    final candidates = <int>[
      for (var i = 0; i < _lines.length; i++)
        if (_lines[i].stockItemId == null) i,
    ];
    final choice = await showDialog<int>(
      context: context,
      builder: (dialog) => SimpleDialog(
        title: V370Text('Vincular ${part['name']}'),
        children: [
          const Padding(
            padding: EdgeInsets.all(16),
            child: V370Text(
              'Si ya presupuestaste el repuesto, elegí ese concepto. Se conservan su cantidad y precio.',
            ),
          ),
          for (final index in candidates)
            SimpleDialogOption(
              onPressed: () => Navigator.of(dialog).pop(index),
              child: Text(
                '${_lines[index].description} · ${_budgetAmount(_lines[index].quantity * _lines[index].unitCents)} en total',
              ),
            ),
          SimpleDialogOption(
            onPressed: () => Navigator.of(dialog).pop(-1),
            child: const V370Text('Crear concepto nuevo (suma al total)'),
          ),
        ],
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == -1) {
      await _editLine(null, part);
    } else {
      final line = _lines[choice];
      setState(
        () => _lines[choice] = (
          description: line.description,
          quantity: line.quantity,
          unitCents: line.unitCents,
          stockItemId: stockId,
        ),
      );
    }
  }

  void _unlinkPart(int index) {
    final line = _lines[index];
    setState(
      () => _lines[index] = (
        description: line.description,
        quantity: line.quantity,
        unitCents: line.unitCents,
        stockItemId: null,
      ),
    );
  }

  Widget _budgetPartsPanel() {
    // One commercial link per stock item, even when units have different costs.
    final groups = <int, List<Map<String, Object?>>>{};
    for (final row in _usedParts) {
      groups.putIfAbsent(row['id'] as int, () => []).add(row);
    }
    final total = _usedParts.fold<int>(
      0,
      (sum, row) =>
          sum + (row['used'] as int) * (row['unit_cost_cents'] as int? ?? 0),
    );
    final incomplete = _usedParts.any((row) => row['unit_cost_cents'] == null);
    final absentLinks = <int>[
      for (var i = 0; i < _lines.length; i++)
        if (_lines[i].stockItemId != null &&
            !groups.containsKey(_lines[i].stockItemId))
          i,
    ];
    return Card(
      child: ExpansionTile(
        leading: const V370Icon(Icons.inventory_2_outlined),
        title: const V370Text('Repuestos vinculados a la orden'),
        subtitle: V370Text(
          '${groups.length} repuestos · ${incomplete ? 'Costo conocido' : 'Costo interno'}: ${_money(total)}',
        ),
        initiallyExpanded: groups.isNotEmpty || absentLinks.isNotEmpty,
        childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        children: [
          const Padding(
            padding: EdgeInsets.only(bottom: 8),
            child: V370Text(
              'Información interna. No aparece en el PDF. Vincular un concepto existente no modifica su precio ni el stock.',
              style: TextStyle(fontSize: 12),
            ),
          ),
          if (groups.isEmpty)
            const Padding(
              padding: EdgeInsets.all(8),
              child: V370Text(
                'No hay repuestos utilizados. Podés presupuestar normalmente y vincularlos después.',
              ),
            ),
          for (final entry in groups.entries) _budgetPartCard(entry.value),
          for (final index in absentLinks)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(_lines[index].description),
              subtitle: const V370Text(
                'Vínculo comercial sin unidades utilizadas actualmente. El importe se conserva.',
              ),
              trailing: IconButton(
                tooltip: v370UiNullable('Desvincular sin modificar importe'),
                onPressed: _saving ? null : () => _unlinkPart(index),
                icon: const Icon(Icons.link_off),
              ),
            ),
        ],
      ),
    );
  }

  Widget _budgetPartCard(List<Map<String, Object?>> rows) {
    final first = rows.first;
    final stockId = first['id'] as int;
    final units = rows.fold<int>(0, (sum, row) => sum + (row['used'] as int));
    final cost = rows.fold<int>(
      0,
      (sum, row) =>
          sum + (row['used'] as int) * (row['unit_cost_cents'] as int? ?? 0),
    );
    final incomplete = rows.any((row) => row['unit_cost_cents'] == null);
    final linkedIndex = _lines.indexWhere(
      (line) => line.stockItemId == stockId,
    );
    final line = linkedIndex < 0 ? null : _lines[linkedIndex];
    final part = <String, Object?>{...first, 'used': units};
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        color: v370UiColor(context, const Color(0xff29323c)),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const V370Icon(Icons.memory),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      first['name'] as String,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              V370Text(
                '$units u. · ${first['brand'] ?? ''} ${first['model'] ?? ''} · ${first['sku'] ?? ''}',
              ),
              const SizedBox(height: 8),
              for (final row in rows)
                V370Text(
                  '${row['used']} u. × ${_orderPartCost(row['unit_cost_cents'] as int?)} / u.',
                  style: const TextStyle(fontSize: 12),
                ),
              V370Text(
                '${incomplete ? 'Costo conocido (parcial)' : 'Costo interno total'}: ${_money(cost)}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              if (line == null) ...[
                const SizedBox(height: 8),
                V370Text(
                  'Sin vínculo comercial',
                  style: TextStyle(
                    color: v370UiColor(context, _inventoryAmber),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: _saving ? null : () => _linkPart(part),
                  icon: const V370Icon(Icons.link),
                  label: const V370Text('Vincular al presupuesto'),
                ),
              ] else ...[
                const SizedBox(height: 8),
                V370Text(
                  'Vinculado a: ${line.description}',
                  style: TextStyle(
                    color: v370UiColor(context, _inventoryGreen),
                  ),
                ),
                V370Text('Precio al cliente: ${_money(line.unitCents)} / u.'),
                V370Text(
                  'Importe del concepto: ${_money(line.quantity * line.unitCents)}',
                ),
                if (line.quantity != units)
                  V370Text(
                    'Cantidad cotizada: ${line.quantity}; utilizada: $units. Revisá si corresponde.',
                    style: TextStyle(
                      color: v370UiColor(context, _inventoryAmber),
                      fontSize: 12,
                    ),
                  )
                else if (!incomplete)
                  V370Text(
                    'Margen parcial: ${_money(line.quantity * line.unitCents - cost)}',
                  ),
                Wrap(
                  spacing: 8,
                  children: [
                    TextButton.icon(
                      onPressed: _saving ? null : () => _editLine(linkedIndex),
                      icon: const Icon(Icons.edit_outlined),
                      label: const V370Text('Editar concepto'),
                    ),
                    TextButton.icon(
                      onPressed: _saving
                          ? null
                          : () => _unlinkPart(linkedIndex),
                      icon: const Icon(Icons.link_off),
                      label: const V370Text('Desvincular'),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _editLine([int? index, Map<String, Object?>? part]) async {
    final initial = index == null ? null : _lines[index];
    final form = GlobalKey<FormState>();
    final stockId = initial?.stockItemId ?? (part?['id'] as int?);
    final linked = stockId != null;
    var description = initial?.description ?? (part?['name'] as String? ?? '');
    var quantity =
        initial?.quantity.toString() ?? (part?['used']?.toString() ?? '1');
    var price = initial == null
        ? ''
        : '${initial.unitCents ~/ 100},'
              '${(initial.unitCents % 100).toString().padLeft(2, '0')}';

    final line = await showDialog<_BudgetLine>(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
        title: V370Text(index == null ? 'Agregar concepto' : 'Editar concepto'),
        content: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                initialValue: description,
                decoration: InputDecoration(
                  labelText: v370UiNullable('Concepto'),
                  prefixIcon: V370Icon(Icons.receipt_long_outlined),
                ),
                onChanged: (value) => description = value,
                validator: (value) => (value ?? '').trim().isEmpty
                    ? v370UiLabel('Ingresá un concepto.')
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                initialValue: quantity,
                decoration: InputDecoration(
                  labelText: v370UiNullable('Cantidad'),
                  prefixIcon: V370Icon(Icons.numbers),
                ),
                keyboardType: TextInputType.number,
                onChanged: (value) => quantity = value,
                validator: (value) {
                  final number = int.tryParse((value ?? '').trim());
                  return number == null || number < 1 || number > 9999
                      ? v370UiLabel('Ingresá una cantidad de 1 a 9999.')
                      : null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                initialValue: price,
                decoration: InputDecoration(
                  labelText: v370UiNullable(
                    linked
                        ? 'Precio al cliente por unidad'
                        : 'Precio unitario en pesos',
                  ),
                  prefixIcon: const V370Icon(Icons.payments_outlined),
                  hintText: v370UiNullable('Ejemplo: 1250,50'),
                ),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (value) => price = value,
                validator: (value) =>
                    _parsePrice((value ?? '').trim().isEmpty ? '0' : value!) ==
                        null
                    ? v370UiLabel(
                        'Ingresá un precio válido, sin separador de miles.',
                      )
                    : null,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(),
            child: const V370Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              if (!form.currentState!.validate()) return;
              Navigator.of(dialog).pop((
                description: description.trim(),
                quantity: int.parse(quantity.trim()),
                unitCents: _parsePrice(price.trim().isEmpty ? '0' : price)!,
                stockItemId: stockId,
              ));
            },
            child: const V370Text('Aplicar'),
          ),
        ],
      ),
    );

    if (!mounted || line == null) return;
    setState(() {
      if (index == null) {
        _lines.add(line);
      } else {
        _lines[index] = line;
      }
    });
  }

  Future<void> _save() async {
    if (_saving || _loadFailed) return;
    final days = int.tryParse(_validity.trim());
    if (_validity.trim().isNotEmpty &&
        (days == null || days < 1 || days > 3650)) {
      setState(() => _error = 'Ingresá una validez de 1 a 3650 días.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final db = await _openWorkshop();
      final before = await _readOrderFinance(db, widget.code);
      final newTotal = _lines.fold<int>(
        0,
        (sum, line) => sum + line.quantity * line.unitCents,
      );
      final oldTotal = before.agreed;
      if (oldTotal != null && oldTotal != newTotal) {
        if (!mounted) return;
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialog) => AlertDialog(
            title: const V370Text('Corregir total acordado'),
            content: V370Text(
              'Total anterior: ${_money(oldTotal)}\n'
              'Total nuevo: ${_money(newTotal)}\n'
              '${newTotal < before.received ? 'Cobrado en exceso' : 'Saldo restante'}: ${_money((newTotal - before.received).abs())}\n\n'
              'Se conservan los pagos y se desmarca Cobrado si cambia el total.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialog).pop(false),
                child: const V370Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialog).pop(true),
                child: const V370Text('Guardar'),
              ),
            ],
          ),
        );
        if (!mounted) return;
        if (confirmed != true) {
          setState(() => _saving = false);
          return;
        }
      }
      await db.transaction((txn) async {
        final finance = await _readOrderFinance(txn, widget.code);
        if (finance != before) {
          throw StateError(
            'La orden cambió. Revisá el resumen y volvé a guardar.',
          );
        }
        final orderId = finance.id;

        final budgets = await txn.query(
          'budgets',
          columns: ['id'],
          where: 'order_id = ?',
          whereArgs: [orderId],
        );
        final budgetId = budgets.isEmpty
            ? await txn.insert('budgets', {'order_id': orderId})
            : budgets.single['id'] as int;

        await txn.update(
          'budgets',
          {
            'validity_days': days,
            'warranty': _warranty.trim().isEmpty ? null : _warranty.trim(),
            'notes': _notes.trim().isEmpty ? null : _notes.trim(),
          },
          where: 'id = ?',
          whereArgs: [budgetId],
        );
        await txn.delete(
          'budget_items',
          where: 'budget_id = ? AND stock_item_id IS NULL',
          whereArgs: [budgetId],
        );
        final linkedRows = await txn.query(
          'budget_items',
          where: 'budget_id = ? AND stock_item_id IS NOT NULL',
          whereArgs: [budgetId],
        );
        final linkedLines = _lines
            .where((line) => line.stockItemId != null)
            .toList();
        final linkedIds = linkedLines.map((line) => line.stockItemId).toSet();
        if (linkedIds.length != linkedLines.length) {
          throw StateError('Hay un repuesto vinculado a más de un concepto.');
        }
        for (final row in linkedRows) {
          if (!linkedIds.contains(row['stock_item_id'])) {
            await txn.delete(
              'budget_items',
              where: 'id = ?',
              whereArgs: [row['id']],
            );
          }
        }
        for (final line in _lines) {
          final values = {
            'description': line.description,
            'quantity': line.quantity,
            'amount_cents': line.quantity * line.unitCents,
          };
          final existing = linkedRows
              .where((row) => row['stock_item_id'] == line.stockItemId)
              .firstOrNull;
          if (line.stockItemId == null || existing == null) {
            await txn.insert('budget_items', {
              'budget_id': budgetId,
              'stock_item_id': line.stockItemId,
              ...values,
            });
          } else {
            await txn.update(
              'budget_items',
              values,
              where: 'id = ?',
              whereArgs: [existing['id']],
            );
          }
        }
        if (oldTotal != null && oldTotal != newTotal) {
          await _clearPaidMarker(txn, orderId);
          await txn.update(
            'work_orders',
            {'agreed_cents': newTotal},
            where: 'id = ?',
            whereArgs: [orderId],
          );
        }
      });

      v370SyncWorkshopReminders();
      if (mounted) Navigator.of(context).pop(true);
    } on StateError catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'No se pudo guardar. Tus cambios siguen en el editor.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    v370WatchLanguage(context);
    final total = _lines.fold<int>(
      0,
      (sum, line) => sum + line.quantity * line.unitCents,
    );

    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        backgroundColor: v370UiColor(context, const Color(0xff11151d)),
        appBar: OrdenSocHeader(
          title: const V370Text('Editar presupuesto'),
          showSectionMenu: false,
        ),
        bottomNavigationBar: _loading || _loadFailed
            ? null
            : SafeArea(
                minimum: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Card(
                      color: v370UiColor(context, const Color(0xff263943)),
                      child: ListTile(
                        title: const V370Text('Total cotizado'),
                        trailing: Text(
                          _budgetAmount(total),
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: _saving ? null : _save,
                      child: V370Text(
                        _saving ? 'Guardando…' : 'Guardar presupuesto',
                      ),
                    ),
                  ],
                ),
              ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: V370Text(
                        _error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const V370Text('Conceptos'),
                    subtitle: V370Text('Orden ${widget.code}'),
                  ),
                  for (var i = 0; i < _lines.length; i++)
                    Card(
                      child: ListTile(
                        title: Text(_lines[i].description),
                        subtitle: V370Text(
                          '${_lines[i].stockItemId == null ? '' : 'Repuesto vinculado · precio al cliente\n'}'
                          '${_lines[i].quantity} × ${_budgetAmount(_lines[i].unitCents)}\n'
                          'Subtotal: ${_budgetAmount(_lines[i].quantity * _lines[i].unitCents)}',
                        ),
                        onTap: _saving ? null : () => _editLine(i),
                        trailing: IconButton(
                          tooltip: v370UiNullable(
                            'Quitar concepto (sin cambiar stock)',
                          ),
                          onPressed: _saving
                              ? null
                              : () => setState(() => _lines.removeAt(i)),
                          icon: const V370Icon(
                            Icons.delete_outline,
                            color: Color(0xFFFF6675),
                          ),
                        ),
                      ),
                    ),
                  if (!_loadFailed) ...[
                    OutlinedButton.icon(
                      onPressed: _saving ? null : () => _editLine(),
                      icon: const V370Icon(Icons.add),
                      label: const V370Text('Agregar concepto'),
                    ),
                    const SizedBox(height: 12),
                    _budgetPartsPanel(),
                    const SizedBox(height: 16),
                    TextFormField(
                      initialValue: _validity,
                      enabled: !_saving,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: v370UiNullable('Validez en días'),
                      ),
                      onChanged: (value) => _validity = value,
                    ),
                    TextFormField(
                      initialValue: _warranty,
                      enabled: !_saving,
                      maxLength: 160,
                      decoration: InputDecoration(
                        labelText: v370UiNullable('Garantía'),
                      ),
                      onChanged: (value) => _warranty = value,
                    ),
                    TextFormField(
                      initialValue: _notes,
                      enabled: !_saving,
                      maxLength: 400,
                      decoration: InputDecoration(
                        labelText: v370UiNullable(
                          'Observaciones del presupuesto',
                        ),
                      ),
                      onChanged: (value) => _notes = value,
                    ),
                    const SizedBox(height: 12),
                  ],
                ],
              ),
      ),
    );
  }
}

Future<void> _addDeviceFields(Database db) async {
  await db.execute('ALTER TABLE devices ADD COLUMN brand TEXT');
  await db.execute('ALTER TABLE devices ADD COLUMN color TEXT');
  await db.execute('ALTER TABLE devices ADD COLUMN device_identifier TEXT');
}

String _deviceLabel(Map<String, Object?> device) {
  final brand = device['brand'] as String? ?? '';
  return '$brand ${device['model']}'.trim();
}

Future<bool?> _showWorkshopDevice(
  BuildContext context,
  Map<String, Object?> device, {
  bool canEdit = false,
}) async {
  final fichaFrp = _readDeviceFrp(device['id'] as int);
  return showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      scrollable: true,
      backgroundColor: v370UiColor(context, const Color(0xff22272f)),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: v370UiColor(context, const Color(0xff454b55))),
      ),
      title: const V370Text('Ficha del equipo'),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const V370Icon(Icons.phone_android),
            title: Text(_deviceLabel(device)),
          ),
          V370Text('Marca: ${device['brand'] ?? 'Sin registrar'}'),
          V370Text('Modelo: ${device['model']}'),
          Text('Color: ${device['color'] ?? 'Sin registrar'}'),
          Builder(
            builder: (tileContext) {
              final identifier =
                  (device['device_identifier'] as String?)?.trim() ?? '';
              return ListTile(
                contentPadding: EdgeInsets.zero,
                title: const V370Text('IMEI / Número de serie'),
                subtitle: V370Text(
                  identifier.isEmpty ? 'Sin registrar' : identifier,
                ),
                onTap: identifier.isEmpty
                    ? null
                    : () async {
                        await Clipboard.setData(
                          ClipboardData(text: identifier),
                        );
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: V370Text('Identificador copiado.'),
                          ),
                        );
                      },
              );
            },
          ),
          FutureBuilder<Map<String, Object?>?>(
            future: fichaFrp,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: V370Text('No se pudo leer la información FRP.'),
                );
              }

              final ficha = snapshot.data;
              return ficha == null
                  ? const SizedBox.shrink()
                  : _DeviceFrpDetails(ficha: ficha);
            },
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const V370Text('Cerrar'),
        ),
        if (canEdit)
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const V370Text('Editar'),
          ),
      ],
    ),
  );
}

extension on _CustomerDetailsState {
  Future<void> _showDevice(Map<String, Object?> device) async {
    final edit = await _showWorkshopDevice(context, device, canEdit: true);
    if (mounted && edit == true) await _saveDevice(device);
  }

  Future<void> _saveDevice([Map<String, Object?>? device]) async {
    final form = GlobalKey<FormState>();
    final fields = <String, String>{
      'brand': 'Marca',
      'model': 'Modelo',
      'color': 'Color',
      'device_identifier': 'IMEI / Número de serie',
    };
    final values = <String, String>{
      for (final field in fields.keys) field: device?[field] as String? ?? '',
    };
    var saving = false;
    String? error;

    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, updateDialog) => PopScope(
          canPop: !saving,
          child: AlertDialog(
            scrollable: true,
            backgroundColor: v370UiColor(context, const Color(0xff22272f)),
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(
                color: v370UiColor(context, const Color(0xff454b55)),
              ),
            ),
            title: V370Text(
              device == null ? 'Agregar equipo' : 'Editar equipo',
            ),
            content: Form(
              key: form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final field in fields.entries)
                    TextFormField(
                      initialValue: values[field.key],
                      enabled: !saving,
                      decoration: InputDecoration(
                        labelText: v370UiNullable(field.value),
                        border: const OutlineInputBorder(),
                      ),
                      onChanged: (value) => values[field.key] = value.trim(),
                      validator: (value) {
                        final required =
                            field.key == 'brand' || field.key == 'model';
                        if (required && (value ?? '').trim().isEmpty) {
                          return 'Completá ${field.value.toLowerCase()}.';
                        }
                        return null;
                      },
                    ),
                  if (error != null) V370Text(error!),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: saving
                    ? null
                    : () => Navigator.of(dialogContext).pop(),
                child: const V370Text('Cancelar'),
              ),
              FilledButton(
                onPressed: saving
                    ? null
                    : () async {
                        if (saving || !form.currentState!.validate()) return;
                        updateDialog(() {
                          saving = true;
                          error = null;
                        });

                        try {
                          final db = await _openWorkshop();
                          final customerId = widget.customer['customer_id'];
                          final data = <String, Object?>{
                            for (final entry in values.entries)
                              entry.key: entry.value.isEmpty
                                  ? null
                                  : entry.value,
                          };

                          if (device == null) {
                            await db.insert('devices', {
                              ...data,
                              'customer_id': customerId,
                            });
                          } else {
                            final updated = await db.update(
                              'devices',
                              data,
                              where: 'id = ? AND customer_id = ?',
                              whereArgs: [device['id'], customerId],
                            );
                            if (updated != 1) {
                              throw StateError('Equipo no encontrado.');
                            }
                          }

                          if (dialogContext.mounted) {
                            Navigator.of(dialogContext).pop(true);
                          }
                        } catch (_) {
                          if (dialogContext.mounted) {
                            updateDialog(() {
                              saving = false;
                              error = 'No se pudo guardar el equipo.';
                            });
                          }
                        }
                      },
                child: V370Text(saving ? 'Guardando…' : 'Guardar'),
              ),
            ],
          ),
        ),
      ),
    );

    if (mounted && saved == true) _reload();
  }
}

Future<void> _addReceptionFields(Database db) async {
  await db.execute('ALTER TABLE work_orders ADD COLUMN received_at INTEGER');
  await db.execute(
    'ALTER TABLE work_orders ADD COLUMN received_accessories TEXT',
  );
  await db.execute('ALTER TABLE work_orders ADD COLUMN intake_notes TEXT');
}

typedef _ReceptionData = ({
  String issue,
  String? accessories,
  String? notes,
  String status,
});

class _ReceptionDialog extends StatefulWidget {
  const _ReceptionDialog({required this.deviceLabel, this.initialIssue = ''});

  final String deviceLabel;
  final String initialIssue;

  @override
  State<_ReceptionDialog> createState() => _ReceptionDialogState();
}

class _ReceptionDialogState extends State<_ReceptionDialog> {
  final _form = GlobalKey<FormState>();
  late String _issue = widget.initialIssue;
  String _accessories = '';
  String _notes = '';
  String _status = 'Pendiente';

  void _confirm() {
    if (!_form.currentState!.validate()) return;
    Navigator.of(context).pop<_ReceptionData>((
      issue: _issue,
      accessories: _accessories.isEmpty ? null : _accessories,
      notes: _notes.isEmpty ? null : _notes,
      status: _status,
    ));
  }

  @override
  Widget build(BuildContext context) {
    v370WatchLanguage(context);
    return AlertDialog(
      scrollable: true,
      backgroundColor: v370UiColor(context, const Color(0xff22272f)),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: v370UiColor(context, const Color(0xff454b55))),
      ),
      title: const V370Text('Recepción de la orden'),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const V370Icon(Icons.phone_android),
              title: Text(
                widget.deviceLabel,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              initialValue: _issue,
              decoration: InputDecoration(
                border: OutlineInputBorder(),
                labelText: v370UiNullable('Falla declarada'),
              ),
              minLines: 2,
              maxLines: 4,
              onChanged: (value) => _issue = value.trim(),
              validator: (value) => (value ?? '').trim().isEmpty
                  ? v370UiLabel('Ingresá la falla que informó el cliente.')
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              decoration: InputDecoration(
                border: OutlineInputBorder(),
                labelText: v370UiNullable('Accesorios recibidos'),
              ),
              onChanged: (value) => _accessories = value.trim(),
            ),
            const SizedBox(height: 12),
            TextFormField(
              decoration: InputDecoration(
                border: OutlineInputBorder(),
                labelText: v370UiNullable('Observaciones del ingreso'),
              ),
              minLines: 2,
              maxLines: 4,
              onChanged: (value) => _notes = value.trim(),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: _status,
              decoration: InputDecoration(
                labelText: v370UiNullable('Estado'),
                border: OutlineInputBorder(),
              ),
              items: [
                for (final status in _OrderDetailsState._statuses)
                  if (status != 'Cancelado')
                    DropdownMenuItem(value: status, child: V370Text(status)),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _status = value);
              },
            ),
          ],
        ),
      ),
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const V370Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _confirm,
          style: FilledButton.styleFrom(
            backgroundColor: v370UiColor(context, const Color(0xff10d9ef)),
            foregroundColor: Theme.of(context).brightness == Brightness.light
                ? Colors.white
                : const Color(0xff11151d),
          ),
          child: const V370Text('Crear orden'),
        ),
      ],
    );
  }
}

class _OrderReceptionCard extends StatefulWidget {
  const _OrderReceptionCard({required this.code});

  final String code;

  @override
  State<_OrderReceptionCard> createState() => _OrderReceptionCardState();
}

class _OrderReceptionCardState extends State<_OrderReceptionCard> {
  late Future<Map<String, Object?>> _reception = _load();

  Future<void> _editField(
    String field,
    String label,
    Object? previous, {
    bool clear = false,
  }) async {
    Object? next;
    if (field == 'received_at') {
      final today = DateUtils.dateOnly(DateTime.now());
      final current = previous is int
          ? DateTime.fromMillisecondsSinceEpoch(previous)
          : today;
      final first = DateTime(current.year < 2000 ? current.year : 2000);
      final last = current.isAfter(today) ? DateUtils.dateOnly(current) : today;
      final picked = await showDatePicker(
        context: context,
        initialDate: current,
        firstDate: first,
        lastDate: last,
      );
      if (picked == null) return;
      next = DateTime(
        picked.year,
        picked.month,
        picked.day,
        current.hour,
        current.minute,
      ).millisecondsSinceEpoch;
    } else if (!clear) {
      var value = previous as String? ?? '';
      next = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: V370Text(label),
          content: TextFormField(
            initialValue: value,
            maxLines: 3,
            onChanged: (text) => value = text,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const V370Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(value.trim()),
              child: const V370Text('Guardar'),
            ),
          ],
        ),
      );
      if (next == null || next == '') return;
    } else {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text('Quitar $label'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const V370Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const V370Text('Quitar'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }
    if (!mounted) return;
    try {
      final db = await _openWorkshop();
      final count = await db.update(
        'work_orders',
        {field: next},
        where: 'code = ? AND $field IS ?',
        whereArgs: [widget.code, previous],
      );
      if (!mounted) return;
      setState(() {
        _reception = _load();
      });
      if (count != 1) throw StateError('La recepción cambió');
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: V370Text('No se pudo actualizar la recepción.'),
          ),
        );
      }
    }
  }

  Widget _field(String field, String label, String value, Object? previous) {
    return ListTile(
      title: V370Text(label),
      subtitle: Text(value),
      trailing: PopupMenuButton<bool>(
        tooltip: v370UiNullable('Acciones de $label'),
        onSelected: (clear) => _editField(field, label, previous, clear: clear),
        itemBuilder: (_) => [
          PopupMenuItem(
            value: false,
            child: V370Text(previous == null ? 'Agregar' : 'Editar'),
          ),
          if (field != 'received_at' && previous != null)
            const PopupMenuItem(value: true, child: V370Text('Quitar')),
        ],
      ),
    );
  }

  Future<Map<String, Object?>> _load() async {
    final db = await _openWorkshop();
    final rows = await db.query(
      'work_orders',
      columns: ['received_at', 'received_accessories', 'intake_notes'],
      where: 'code = ?',
      whereArgs: [widget.code],
    );
    return rows.single;
  }

  @override
  Widget build(BuildContext context) {
    v370WatchLanguage(context);
    return Card(
      child: FutureBuilder<Map<String, Object?>>(
        future: _reception,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return ListTile(
              title: const V370Text('No se pudo leer la recepción.'),
              subtitle: const V370Text('Tocá para reintentar.'),
              onTap: () => setState(() {
                _reception = _load();
              }),
            );
          }

          final data = snapshot.data;
          if (data == null) return const LinearProgressIndicator();

          final timestamp = data['received_at'] as int?;
          final date = timestamp == null
              ? 'Sin fecha registrada'
              : MaterialLocalizations.of(context).formatShortDate(
                  DateTime.fromMillisecondsSinceEpoch(timestamp),
                );

          return Column(
            children: [
              _field('received_at', 'Fecha de ingreso', date, timestamp),
              _field(
                'received_accessories',
                'Accesorios recibidos',
                data['received_accessories'] as String? ?? 'Sin registrar',
                data['received_accessories'],
              ),
              _field(
                'intake_notes',
                'Observaciones del ingreso',
                data['intake_notes'] as String? ?? 'Sin registrar',
                data['intake_notes'],
              ),
            ],
          );
        },
      ),
    );
  }
}

const _supplierFields = {
  'contact_person': 'Persona de contacto',
  'phone': 'Teléfono / WhatsApp',
  'address': 'Dirección',
  'city': 'Ciudad',
  'hours': 'Horarios de atención',
  'website': 'Página web',
  'email': 'Correo electrónico',
  'tax_id': 'CUIT',
  'category': 'Categoría / rubro',
  'payment_terms': 'Condiciones de pago',
  'warranty_days': 'Garantía (días)',
  'notes': 'Observaciones',
};

Uri? _supplierWebsite(String value) {
  final text = value.trim();
  if (text.isEmpty || RegExp(r'\s').hasMatch(text)) return null;
  final uri = Uri.tryParse(text.contains('://') ? text : 'https://$text');
  if (uri == null ||
      (uri.scheme != 'http' && uri.scheme != 'https') ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty) {
    return null;
  }
  return uri;
}

class _SupplierContactDetails extends StatelessWidget {
  const _SupplierContactDetails({required this.supplier});

  final Map<String, Object?> supplier;

  static Future<void> _open(BuildContext context, Uri uri) async {
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // Show the same message if Android cannot open the destination.
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: V370Text('No se pudo abrir el contacto.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    v370WatchLanguage(context);
    final phone = (supplier['phone'] as String? ?? '').replaceAll(
      RegExp(r'[\s().-]'),
      '',
    );
    final address = supplier['address'] as String?;
    final city = supplier['city'] as String?;
    final website = _supplierWebsite(supplier['website'] as String? ?? '');
    final email = supplier['email'] as String?;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Card(
          child: Column(
            children: [
              if ((supplier['contact'] as String? ?? '').trim().isNotEmpty)
                ListTile(
                  title: const V370Text('Contacto registrado'),
                  subtitle: Text(supplier['contact'] as String),
                ),
              for (final field in _supplierFields.entries)
                if (supplier[field.key] != null)
                  ListTile(
                    leading: V370Icon(switch (field.key) {
                      'phone' => Icons.call_outlined,
                      'email' => Icons.mail_outline,
                      'address' || 'city' => Icons.location_on_outlined,
                      'website' => Icons.language,
                      'contact_person' => Icons.person_outline,
                      'hours' => Icons.schedule_outlined,
                      _ => Icons.info_outline,
                    }),
                    title: V370Text(field.value),

                    subtitle: Text(supplier[field.key].toString()),
                  ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (RegExp(r'^\+?[0-9]{6,15}$').hasMatch(phone))
                OutlinedButton.icon(
                  icon: const V370Icon(Icons.call_outlined),
                  label: const V370Text('Llamar'),
                  onPressed: () =>
                      _open(context, Uri(scheme: 'tel', path: phone)),
                ),
              if (RegExp(r'^\+[1-9][0-9]{5,14}$').hasMatch(phone))
                OutlinedButton.icon(
                  icon: FaIcon(
                    FontAwesomeIcons.whatsapp,
                    color: v370UiColor(context, const Color(0xFF66BD88)),
                    size: 18,
                  ),
                  label: const Text('WhatsApp'),
                  onPressed: () => _open(
                    context,
                    Uri.https('wa.me', '/${phone.substring(1)}'),
                  ),
                ),
              if (website != null)
                OutlinedButton.icon(
                  icon: const V370Icon(Icons.language),
                  label: const V370Text('Abrir web'),
                  onPressed: () => _open(context, website),
                ),
              if (email != null)
                OutlinedButton.icon(
                  icon: const V370Icon(Icons.email_outlined),
                  label: const V370Text('Enviar correo'),
                  onPressed: () =>
                      _open(context, Uri(scheme: 'mailto', path: email)),
                ),
              if (address != null)
                OutlinedButton.icon(
                  icon: const V370Icon(Icons.location_on_outlined),
                  label: const V370Text('Ver en Maps'),
                  onPressed: () => _open(
                    context,
                    Uri.https('www.google.com', '/maps/search/', {
                      'api': '1',
                      'query': [address, ?city].join(', '),
                    }),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SupplierEditor extends StatefulWidget {
  const _SupplierEditor({this.supplier, this.supplierNavigation});

  final Widget? supplierNavigation;

  final Map<String, Object?>? supplier;

  @override
  State<_SupplierEditor> createState() => _SupplierEditorState();
}

class _SupplierEditorState extends State<_SupplierEditor> {
  final _form = GlobalKey<FormState>();
  late String _name = widget.supplier?['name'] as String? ?? '';
  late String _contact = widget.supplier?['contact'] as String? ?? '';
  late bool _active = widget.supplier?['active'] != 0;
  late final _fields = <String, String>{
    for (final key in _supplierFields.keys)
      key: widget.supplier?[key]?.toString() ?? '',
  };
  bool _saving = false;

  String? _error;

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final db = await _openWorkshop();
      final data = <String, Object?>{
        'name': _name.trim(),
        'contact': _contact.trim().isEmpty ? null : _contact.trim(),
        'active': _active ? 1 : 0,
        for (final field in _fields.entries)
          field.key: field.key == 'warranty_days'
              ? int.tryParse(field.value.trim())
              : field.value.trim().isEmpty
              ? null
              : field.value.trim(),
      };
      final supplier = widget.supplier;

      if (supplier == null) {
        await db.insert('suppliers', data);
      } else {
        final updated = await db.update(
          'suppliers',
          data,
          where: 'id = ?',
          whereArgs: [supplier['id']],
        );
        if (updated != 1) throw StateError('Proveedor no encontrado.');
      }

      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'No se pudo guardar el proveedor. Volvé a intentar.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    v370WatchLanguage(context);
    const camposPrincipales = ['phone', 'address', 'city'];
    return PopScope(
      canPop: !_saving,
      // Formulario de proveedor a pantalla completa.
      child: OrdenSocBackdrop(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: OrdenSocHeader(
            title: V370Text(
              widget.supplier == null ? 'Nuevo proveedor' : 'Editar proveedor',
            ),
            showSectionMenu: false,
            headerActions: const [],
          ),
          body: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.all(16),
            child: Form(
              key: _form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: TextFormField(
                      initialValue: _name,
                      enabled: !_saving,
                      decoration: InputDecoration(
                        labelText: v370UiNullable('Nombre comercial'),
                        prefixIcon: V370Icon(Icons.storefront_outlined),
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (value) => _name = value,
                      validator: (value) => (value ?? '').trim().isEmpty
                          ? v370UiLabel('Ingresá el nombre.')
                          : null,
                    ),
                  ),
                  for (final field in [
                    for (final key in camposPrincipales)
                      MapEntry(key, _supplierFields[key]!),
                    for (final field in _supplierFields.entries)
                      if (!camposPrincipales.contains(field.key)) field,
                  ])
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: TextFormField(
                        initialValue: _fields[field.key],
                        enabled: !_saving,
                        minLines: field.key == 'notes' ? 3 : 1,
                        maxLines: field.key == 'notes' ? 6 : 1,
                        keyboardType: switch (field.key) {
                          'phone' => TextInputType.phone,
                          'website' => TextInputType.url,
                          'email' => TextInputType.emailAddress,
                          'warranty_days' => TextInputType.number,
                          'notes' => TextInputType.multiline,
                          _ => TextInputType.text,
                        },
                        decoration: InputDecoration(
                          labelText: v370UiNullable(field.value),
                          border: const OutlineInputBorder(),
                          prefixIcon: V370Icon(switch (field.key) {
                            'phone' => Icons.call_outlined,
                            'address' || 'city' => Icons.location_on_outlined,
                            'website' => Icons.language,
                            'email' => Icons.mail_outline,
                            'contact_person' => Icons.person_outline,
                            'hours' => Icons.schedule_outlined,
                            _ => Icons.info_outline,
                          }),

                          helperText: v370UiNullable(
                            field.key == 'phone'
                                ? 'Para WhatsApp, usá + y el código de país.'
                                : null,
                          ),
                        ),
                        onChanged: (value) => _fields[field.key] = value,
                        validator: (input) {
                          final value = (input ?? '').trim();
                          if (value.isEmpty) return null;
                          if (field.key == 'website' &&
                              _supplierWebsite(value) == null) {
                            return v370UiLabel(
                              'Ingresá una dirección web válida.',
                            );
                          }
                          if (field.key == 'phone' &&
                              !RegExp(r'^\+?[0-9]{6,15}$').hasMatch(
                                value.replaceAll(RegExp(r'[\s().-]'), ''),
                              )) {
                            return 'Ingresá un teléfono válido.';
                          }
                          if (field.key == 'warranty_days' &&
                              (int.tryParse(value) ?? -1) < 0) {
                            return 'Ingresá una cantidad de días válida.';
                          }
                          return null;
                        },
                      ),
                    ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: V370Text(_active ? 'Activo' : 'Inactivo'),
                    value: _active,
                    onChanged: _saving
                        ? null
                        : (value) => setState(() => _active = value),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: TextFormField(
                      initialValue: _contact,
                      enabled: !_saving,
                      decoration: InputDecoration(
                        labelText: v370UiNullable(
                          'Contacto anterior (opcional)',
                        ),
                        helperText: v370UiNullable('Teléfono, correo o enlace'),
                      ),
                      onChanged: (value) => _contact = value,
                    ),
                  ),
                  if (_error != null) V370Text(_error!),
                ],
              ),
            ),
          ),
          bottomNavigationBar: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                  child: OverflowBar(
                    alignment: MainAxisAlignment.end,
                    spacing: 8,
                    children: [
                      TextButton(
                        onPressed: _saving
                            ? null
                            : () => Navigator.of(context).pop(),
                        child: const V370Text('Cancelar'),
                      ),
                      FilledButton(
                        onPressed: _saving ? null : _save,
                        child: V370Text(_saving ? 'Guardando…' : 'Guardar'),
                      ),
                    ],
                  ),
                ),
                if (widget.supplierNavigation case final navigation?)
                  ExcludeFocus(
                    excluding: _saving,
                    child: IgnorePointer(ignoring: _saving, child: navigation),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StockItemEditor extends StatefulWidget {
  const _StockItemEditor({this.item});

  final Map<String, Object?>? item;

  @override
  State<_StockItemEditor> createState() => _StockItemEditorState();
}

class _StockItemEditorState extends State<_StockItemEditor> {
  final _form = GlobalKey<FormState>();
  late String _name = widget.item?['name'] as String? ?? '';
  late String _model = widget.item?['model'] as String? ?? '';
  late String _brand = widget.item?['brand'] as String? ?? '';
  late String _category = widget.item?['category'] as String? ?? '';
  late String _sku = widget.item?['sku'] as String? ?? '';
  late String _price = widget.item?['price_cents'] is int
      ? _money(widget.item!['price_cents'] as int).replaceFirst('ARS ', '')
      : '';
  late String _minimum = '${widget.item?['min_quantity'] ?? 2}';
  late int _supplierId = widget.item?['supplier_id'] as int? ?? 0;
  late Future<List<Map<String, Object?>>> _suppliers = _loadSuppliers();
  bool _saving = false;
  String? _error;

  Future<List<Map<String, Object?>>> _loadSuppliers() async {
    final db = await _openWorkshop();
    return db.query('suppliers', orderBy: 'name COLLATE NOCASE, id');
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final db = await _openWorkshop();
      final data = <String, Object?>{
        'name': _name.trim(),
        'model': _model.trim(),
        'brand': _brand.trim(),
        'category': _category.trim(),
        'sku': _sku.trim(),
        'price_cents': _price.trim().isEmpty ? null : _parseAmount(_price),
        'min_quantity': int.parse(_minimum.trim()),
        'supplier_id': _supplierId == 0 ? null : _supplierId,
      };
      final item = widget.item;

      if (item == null) {
        await db.insert('stock_items', {...data, 'quantity': 0});
      } else {
        final updated = await db.update(
          'stock_items',
          data,
          where: 'id = ?',
          whereArgs: [item['id']],
        );
        if (updated != 1) throw StateError('Repuesto no encontrado.');
      }

      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'No se pudo guardar el repuesto. Volvé a intentar.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    v370WatchLanguage(context);
    return PopScope(
      canPop: !_saving,
      child: FutureBuilder<List<Map<String, Object?>>>(
        future: _suppliers,
        builder: (context, snapshot) {
          final suppliers = snapshot.data;
          return AlertDialog(
            scrollable: true,
            backgroundColor: v370UiColor(context, const Color(0xff22272f)),
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(
                color: v370UiColor(context, const Color(0xff454b55)),
              ),
            ),
            title: V370Text(
              widget.item == null ? 'Nuevo repuesto' : 'Editar repuesto',
            ),
            content: Form(
              key: _form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    initialValue: _name,
                    enabled: !_saving,
                    decoration: InputDecoration(
                      labelText: v370UiNullable('Nombre'),
                    ),
                    onChanged: (value) => _name = value,
                    validator: (value) => (value ?? '').trim().isEmpty
                        ? v370UiLabel('Ingresá el nombre del repuesto.')
                        : null,
                  ),
                  TextFormField(
                    initialValue: _model,
                    enabled: !_saving,
                    decoration: InputDecoration(
                      labelText: v370UiNullable('Modelo compatible'),
                    ),
                    onChanged: (value) => _model = value,
                    validator: (value) => (value ?? '').trim().isEmpty
                        ? v370UiLabel('Ingresá el modelo compatible.')
                        : null,
                  ),
                  TextFormField(
                    initialValue: _brand,
                    enabled: !_saving,
                    decoration: InputDecoration(
                      labelText: v370UiNullable('Marca (opcional)'),
                    ),
                    onChanged: (value) => _brand = value,
                  ),
                  TextFormField(
                    initialValue: _category,
                    enabled: !_saving,
                    decoration: InputDecoration(
                      labelText: v370UiNullable('Categoría'),
                      hintText: v370UiNullable(
                        'Batería, pantalla, pin de carga…',
                      ),
                    ),
                    onChanged: (value) => _category = value,
                  ),
                  TextFormField(
                    initialValue: _sku,
                    enabled: !_saving,
                    decoration: InputDecoration(
                      labelText: v370UiNullable(
                        'Código de repuesto (opcional)',
                      ),
                    ),
                    onChanged: (value) => _sku = value,
                  ),
                  TextFormField(
                    initialValue: _price,
                    enabled: !_saving,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: v370UiNullable(
                        'Coste de compra unitario (ARS)',
                      ),
                      hintText: '28000,00',
                    ),
                    onChanged: (value) => _price = value,
                    validator: (value) =>
                        (value ?? '').trim().isNotEmpty &&
                            _parseAmount(value!) == null
                        ? v370UiLabel('Ingresá un importe válido.')
                        : null,
                  ),
                  TextFormField(
                    initialValue: _minimum,
                    enabled: !_saving,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: v370UiNullable('Stock mínimo'),
                      helperText: v370UiNullable(
                        'Umbral de alerta por repuesto',
                      ),
                    ),
                    onChanged: (value) => _minimum = value,
                    validator: (value) {
                      final minimum = int.tryParse((value ?? '').trim());
                      return minimum == null || minimum < 0 || minimum > 999999
                          ? v370UiLabel('Ingresá un entero de 0 a 999999.')
                          : null;
                    },
                  ),
                  const SizedBox(height: 12),
                  if (snapshot.hasError)
                    TextButton(
                      onPressed: () => setState(() {
                        _suppliers = _loadSuppliers();
                      }),
                      child: const V370Text(
                        'No se pudieron leer los proveedores. Reintentar',
                      ),
                    )
                  else if (suppliers == null)
                    const LinearProgressIndicator()
                  else
                    DropdownButton<int>(
                      isExpanded: true,
                      value: _supplierId,
                      items: [
                        const DropdownMenuItem(
                          value: 0,
                          child: V370Text('Sin proveedor'),
                        ),
                        for (final supplier in suppliers)
                          DropdownMenuItem(
                            value: supplier['id'] as int,
                            child: Text(
                              supplier['name'] as String,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: _saving
                          ? null
                          : (value) {
                              if (value != null) {
                                setState(() => _supplierId = value);
                              }
                            },
                    ),
                  if (_error != null) V370Text(_error!),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: _saving ? null : () => Navigator.of(context).pop(),
                child: const V370Text('Cancelar'),
              ),
              FilledButton(
                onPressed: _saving || suppliers == null ? null : _save,
                child: V370Text(_saving ? 'Guardando…' : 'Guardar'),
              ),
            ],
          );
        },
      ),
    );
  }
}

Future<void> _createStockMovements(Database db) async {
  await db.execute('''
    CREATE TABLE stock_movements (
      id INTEGER PRIMARY KEY,
      stock_item_id INTEGER NOT NULL REFERENCES stock_items(id),
      delta INTEGER NOT NULL CHECK (delta <> 0),
      reason TEXT NOT NULL,
      recorded_at INTEGER NOT NULL
    )
  ''');
  await db.execute(
    'CREATE INDEX stock_movements_item_idx ON stock_movements(stock_item_id, id)',
  );
  await db.rawInsert(
    '''
    INSERT INTO stock_movements (stock_item_id, delta, reason, recorded_at)
    SELECT id, quantity, ?, ? FROM stock_items WHERE quantity > 0
  ''',
    ['Saldo inicial', DateTime.now().millisecondsSinceEpoch],
  );
}

typedef _StockMovementInput = ({int delta, String reason, int? target});

class _StockMovementDialog extends StatefulWidget {
  const _StockMovementDialog({
    required this.incoming,
    required this.correction,
    required this.balance,
  });

  final bool incoming;
  final bool correction;
  final int balance;

  @override
  State<_StockMovementDialog> createState() => _StockMovementDialogState();
}

class _StockMovementDialogState extends State<_StockMovementDialog> {
  final _form = GlobalKey<FormState>();
  late final _quantity = TextEditingController(
    text: '${widget.correction ? widget.balance : 1}',
  );
  final _reason = TextEditingController();

  int get _minimum => widget.correction ? 0 : 1;
  int get _maximum =>
      !widget.correction && !widget.incoming && widget.balance < 999999
      ? widget.balance
      : (widget.correction && widget.balance > 999999
            ? widget.balance
            : 999999);
  int? get _units => int.tryParse(_quantity.text.trim());
  bool get _valid =>
      _units != null && _units! >= _minimum && _units! <= _maximum;

  @override
  void dispose() {
    _quantity.dispose();
    _reason.dispose();
    super.dispose();
  }

  void _step(int delta) {
    final next = (_units ?? _minimum) + delta;
    if (_maximum < _minimum) return;
    final value = next.clamp(_minimum, _maximum).toInt().toString();
    setState(() {
      _quantity.value = TextEditingValue(
        text: value,
        selection: TextSelection.collapsed(offset: value.length),
      );
    });
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final units = _units!;
    final note = _reason.text.trim();
    final reason = note.isNotEmpty
        ? note
        : widget.correction
        ? 'Ajuste de inventario'
        : widget.incoming
        ? 'Entrada de repuesto'
        : 'Salida de repuesto';
    Navigator.of(context).pop<_StockMovementInput>((
      delta: widget.incoming ? units : -units,
      reason: reason,
      target: widget.correction ? units : null,
    ));
  }

  @override
  Widget build(BuildContext context) {
    v370WatchLanguage(context);
    final units = _units;
    final result = !_valid
        ? null
        : widget.correction
        ? units
        : widget.balance + (widget.incoming ? units! : -units!);
    final accent = widget.correction
        ? v370UiColor(context, _inventoryViolet)
        : widget.incoming
        ? v370UiColor(context, _inventoryGreen)
        : v370UiColor(context, _inventoryRed);
    return AlertDialog(
      scrollable: true,
      backgroundColor: v370UiColor(context, const Color(0xff22272f)),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: v370UiColor(context, const Color(0xff454b55))),
      ),
      title: V370Text(
        widget.correction
            ? 'Corregir cantidad'
            : widget.incoming
            ? 'Registrar entrada'
            : 'Registrar salida',
      ),
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            V370Text(
              'Stock actual: ${widget.balance} u.',
              style: TextStyle(color: v370UiColor(context, _inventoryMuted)),
            ),
            const SizedBox(height: 12),
            V370Text(
              widget.correction ? 'Cantidad física real' : 'Unidades',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: accent,
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(48, 48),
                  ),
                  onPressed: (_units ?? _minimum) <= _minimum
                      ? null
                      : () => _step(-1),
                  child: Icon(
                    Icons.remove,
                    semanticLabel: v370UiNullable('Restar una unidad'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextFormField(
                    controller: _quantity,
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                    ),
                    decoration: const InputDecoration(
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => setState(() {}),
                    validator: (value) {
                      final number = int.tryParse((value ?? '').trim());
                      if (number == null ||
                          number < _minimum ||
                          number > _maximum) {
                        return v370UiLabel('Cantidad inválida');
                      }
                      return null;
                    },
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: accent,
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(48, 48),
                  ),
                  onPressed:
                      (_units ?? _minimum) >= _maximum || _maximum < _minimum
                      ? null
                      : () => _step(1),
                  child: Icon(
                    Icons.add,
                    semanticLabel: v370UiNullable('Sumar una unidad'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (result != null)
              V370Text(
                'Stock resultante: $result u.',
                style: TextStyle(color: accent, fontWeight: FontWeight.w700),
              ),
            if (!widget.correction && !widget.incoming && !_valid)
              V370Text(
                'Ingresá una cantidad que no supere el stock disponible.',
                style: TextStyle(
                  color: v370UiColor(context, _inventoryAmber),
                  fontSize: 12,
                ),
              ),
            if (widget.correction)
              V370Text(
                'Ingresá la cantidad total que tenés físicamente. No modifica el precio.',
                style: TextStyle(
                  color: v370UiColor(context, _inventoryMuted),
                  fontSize: 12,
                ),
              ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _reason,
              decoration: InputDecoration(
                labelText: v370UiNullable('Motivo (opcional)'),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const V370Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _valid ? _save : null,
          child: const V370Text('Guardar'),
        ),
      ],
    );
  }
}

class _StockMovementsPage extends StatefulWidget {
  const _StockMovementsPage({required this.item});

  final Map<String, Object?> item;

  @override
  State<_StockMovementsPage> createState() => _StockMovementsPageState();
}

class _StockMovementsPageState extends State<_StockMovementsPage> {
  int get _itemId => widget.item['id'] as int;
  late var _data = _load();
  bool _saving = false;

  Future<({int balance, List<Map<String, Object?>> history})> _load() async {
    final db = await _openWorkshop();
    return db.transaction((txn) async {
      final item = await txn.query(
        'stock_items',
        columns: ['quantity'],
        where: 'id = ?',
        whereArgs: [_itemId],
      );
      final history = await txn.query(
        'stock_movements',
        where: 'stock_item_id = ?',
        whereArgs: [_itemId],
        orderBy: 'id DESC',
      );
      return (balance: item.single['quantity'] as int, history: history);
    });
  }

  Future<void> _register(
    bool incoming, {
    bool correction = false,
    required int balance,
  }) async {
    final input = await showDialog<_StockMovementInput>(
      context: context,
      builder: (_) => _StockMovementDialog(
        incoming: incoming,
        correction: correction,
        balance: balance,
      ),
    );

    if (!mounted || input == null || _saving) return;
    setState(() => _saving = true);

    try {
      final db = await _openWorkshop();
      final saved = await db.transaction((txn) async {
        var delta = input.delta;
        if (input.target != null) {
          final current = await txn.query(
            'stock_items',
            columns: ['quantity'],
            where: 'id = ?',
            whereArgs: [_itemId],
          );
          if (current.isEmpty) return false;
          delta = input.target! - (current.single['quantity'] as int);
          if (delta == 0) return true;
        }
        final updated = await txn.rawUpdate(
          '''
          UPDATE stock_items
          SET quantity = quantity + ?
          WHERE id = ? AND quantity + ? >= 0
        ''',
          [delta, _itemId, delta],
        );
        if (updated != 1) return false;

        await txn.insert('stock_movements', {
          'stock_item_id': _itemId,
          'delta': delta,
          'reason': input.target == null
              ? input.reason
              : 'Corrección: ${input.reason}',
          'recorded_at': DateTime.now().millisecondsSinceEpoch,
        });
        return true;
      });

      if (!mounted) return;
      if (saved) {
        setState(() {
          _data = _load();
        });
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: V370Text('Stock insuficiente o repuesto no disponible.'),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: V370Text('No se pudo guardar el movimiento.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    v370WatchLanguage(context);
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        backgroundColor: v370UiColor(context, const Color(0xff11151d)),
        appBar: OrdenSocHeader(
          title: const V370Text('Movimientos de stock'),
          showSectionMenu: false,
        ),
        body: FutureBuilder(
          future: _data,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Center(
                child: OutlinedButton(
                  onPressed: () => setState(() {
                    _data = _load();
                  }),
                  child: const V370Text(
                    'No se pudo cargar el stock. Reintentar',
                  ),
                ),
              );
            }

            final data = snapshot.requireData;
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: ListTile(
                    leading: const V370Icon(Icons.inventory_2_outlined),
                    title: Text(widget.item['name'] as String),
                    subtitle: V370Text(
                      'Stock actual: ${data.balance} unidades',
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 12,
                  children: [
                    FilledButton(
                      onPressed: _saving
                          ? null
                          : () => _register(true, balance: data.balance),
                      child: const V370Text('Entrada'),
                    ),
                    OutlinedButton(
                      onPressed: _saving || data.balance == 0
                          ? null
                          : () => _register(false, balance: data.balance),
                      child: const V370Text('Salida'),
                    ),
                    OutlinedButton(
                      onPressed: _saving
                          ? null
                          : () => _register(
                              true,
                              correction: true,
                              balance: data.balance,
                            ),
                      child: const V370Text('Corregir cantidad'),
                    ),
                  ],
                ),
                const Divider(),
                if (data.history.isEmpty)
                  const ListTile(
                    title: V370Text('Todavía no hay movimientos.'),
                  ),
                for (final movement in data.history)
                  Card(
                    child: ListTile(
                      title: Text(
                        [
                          movement['reason'],
                          if (movement['order_code'] != null)
                            movement['order_code'],
                        ].join(' · '),
                      ),
                      subtitle: Text(
                        MaterialLocalizations.of(context).formatShortDate(
                          DateTime.fromMillisecondsSinceEpoch(
                            movement['recorded_at'] as int,
                          ),
                        ),
                      ),
                      trailing: V370Text(
                        '${(movement['delta'] as int) > 0 ? '+' : ''}'
                        '${movement['delta']} u.',
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _WorkshopPdfButton extends StatefulWidget {
  const _WorkshopPdfButton({required this.code, this.budget = false});

  final String code;
  final bool budget;

  @override
  State<_WorkshopPdfButton> createState() => _WorkshopPdfButtonState();
}

class _WorkshopPdfButtonState extends State<_WorkshopPdfButton> {
  bool _busy = false;

  Future<List<Map<String, Object?>>?> _selectPhotos(
    List<Map<String, Object?>> photos,
  ) {
    final selected = <int>{};
    return showDialog<List<Map<String, Object?>>>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, setSelection) => AlertDialog(
          title: const V370Text('Fotos para compartir'),
          content: SizedBox(
            width: 420,
            height: 260,
            child: ListView.builder(
              itemCount: photos.length,
              itemBuilder: (context, index) => CheckboxListTile(
                title: V370Text('Foto ${index + 1}'),
                secondary: Image.memory(
                  photos[index]['image'] as Uint8List,
                  width: 52,
                  height: 44,
                  fit: BoxFit.cover,
                ),
                value: selected.contains(index),
                onChanged: (checked) => setSelection(() {
                  if (checked == true) {
                    selected.add(index);
                  } else {
                    selected.remove(index);
                  }
                }),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialog).pop(),
              child: const V370Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialog).pop([
                for (var i = 0; i < photos.length; i++)
                  if (selected.contains(i)) photos[i],
              ]),
              child: V370Text(
                selected.isEmpty ? 'Exportar sin fotos' : 'Exportar',
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _export() async {
    if (_busy) return;
    setState(() => _busy = true);

    try {
      final db = await _openWorkshop();
      final data = await db.transaction((txn) async {
        final orders = await txn.rawQuery(
          '''
          SELECT o.id, o.code, o.issue, o.status, o.received_at,
                 o.received_accessories, o.intake_notes, o.pickup_date,
                 o.frp_method,
                 c.name AS customer,
                 c.phone AS customer_phone, c.email AS customer_email,
                 d.color AS device_color, d.device_identifier, d.brand, d.model,
                 b.id AS budget_id
          FROM work_orders o
          JOIN devices d ON d.id = o.device_id
          JOIN customers c ON c.id = d.customer_id
          LEFT JOIN budgets b ON b.order_id = o.id
          WHERE o.code = ?
        ''',
          [widget.code],
        );

        final order = orders.single;
        final items = widget.budget
            ? await txn.rawQuery(
                '''
                SELECT i.description, i.quantity, i.amount_cents
                FROM budget_items i
                JOIN budgets b ON b.id = i.budget_id
                WHERE b.order_id = ?
                ORDER BY i.id
              ''',
                [order['id']],
              )
            : <Map<String, Object?>>[];

        if (widget.budget && order['budget_id'] == null) {
          throw StateError('Presupuesto no registrado.');
        }

        final photos = await txn.query(
          'order_photos',
          columns: ['image', 'attached_at'],
          where: 'order_id = ?',
          whereArgs: [order['id']],
          orderBy: 'id',
        );
        final finance = await _readOrderFinance(txn, widget.code);
        return (order: order, items: items, photos: photos, finance: finance);
      });

      if (!mounted) return;
      final order = data.order;
      final items = data.items;
      final photos = widget.budget && data.photos.isNotEmpty
          ? await _selectPhotos(data.photos)
          : data.photos;
      if (!mounted || photos == null) return;
      final finance = data.finance;
      final received = order['received_at'] as int?;
      final pickup = DateTime.tryParse(order['pickup_date'] as String? ?? '');
      final title = widget.budget ? 'Presupuesto' : 'Orden de trabajo';
      final agreed = finance.agreed;
      final total = agreed ?? finance.quoted;
      final balance = total == null ? null : total - finance.received;

      pw.Widget heading(String label) => pw.Padding(
        padding: const pw.EdgeInsets.only(top: 18, bottom: 6),
        child: pw.Text(
          v370UiLabel(label),
          style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
        ),
      );

      pw.Widget field(String label, Object? value) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 5),
        child: pw.Text(
          '${v370UiLabel(label)}: ${(value?.toString().trim() ?? '').isEmpty ? v370UiLabel('Sin registrar') : value}',
        ),
      );

      const budgetAccent = PdfColor(0.43, 0.33, 0.19);
      const budgetTint = PdfColor(0.96, 0.93, 0.87);
      pw.Widget economicRow(
        String label,
        String value, {
        bool highlight = false,
      }) {
        final style = pw.TextStyle(
          color: highlight ? budgetAccent : null,
          fontSize: highlight ? 13 : 10,
          fontWeight: highlight ? pw.FontWeight.bold : pw.FontWeight.normal,
        );
        return pw.Padding(
          padding: const pw.EdgeInsets.symmetric(vertical: 3),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(v370UiLabel(label), style: style),
              pw.Text(v370UiLabel(value), style: style),
            ],
          ),
        );
      }

      String attachmentDate(int? timestamp) => timestamp == null
          ? ''
          : ' · Adjuntada el ${_displayDate(DateTime.fromMillisecondsSinceEpoch(timestamp))}';

      final documentReference = widget.budget
          ? "PR-${order['budget_id'].toString().padLeft(6, '0')}"
          : widget.code;
      final document = pw.Document();
      document.addPage(
        pw.MultiPage(
          margin: const pw.EdgeInsets.all(36),
          maxPages: 25 + photos.length,
          header: (_) => pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                'v370',
                style: pw.TextStyle(
                  fontSize: 22,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.Text(v370UiLabel('Servicio técnico')),
              if (!widget.budget)
                pw.Text(v370UiLabel('Uso interno del taller')),
              pw.Container(
                margin: const pw.EdgeInsets.only(top: 8),
                height: 2,
                width: 54,
                color: budgetAccent,
              ),
              pw.Divider(),
            ],
          ),
          footer: (page) => pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Text(
              v370UiLabel(
                '$documentReference · Página ${page.pageNumber} de ${page.pagesCount}',
              ),
              style: const pw.TextStyle(fontSize: 9),
            ),
          ),
          build: (_) => [
            pw.SizedBox(height: 12),
            pw.Text(
              v370UiLabel(title),
              style: pw.TextStyle(fontSize: 19, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 8),
            if (widget.budget) field('Presupuesto', documentReference),
            field(widget.budget ? 'Orden asociada' : 'Orden', order['code']),
            field('Fecha de emisión', _displayDate(DateTime.now())),
            heading('Datos del cliente'),
            field('Nombre', order['customer']),
            field('Teléfono', order['customer_phone']),
            field('Correo', order['customer_email']),
            heading('Datos del equipo'),
            field('Marca', order['brand']),
            field('Modelo', order['model']),
            field('IMEI / Número de serie', order['device_identifier']),
            field('Color', order['device_color']),
            if (widget.budget) ...[
              heading('Detalle del presupuesto'),
              if (finance.agreed != null && finance.agreed != finance.quoted)
                pw.Text(
                  v370UiLabel(
                    'Propuesta de modificación pendiente de aceptación.',
                  ),
                ),
              pw.TableHelper.fromTextArray(
                headerDecoration: const pw.BoxDecoration(color: budgetTint),
                headers: [
                  'Concepto',
                  'Cant.',
                  'Precio unitario',
                  'Subtotal',
                ].map(v370UiLabel).toList(),
                data: [
                  for (final item in items)
                    [
                      item['description'],
                      item['quantity'],
                      _money(
                        (item['amount_cents'] as int) ~/
                            (item['quantity'] as int),
                      ),
                      _money(item['amount_cents'] as int),
                    ],
                ],
                headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                cellPadding: const pw.EdgeInsets.all(7),
                cellAlignments: {
                  1: pw.Alignment.centerRight,
                  2: pw.Alignment.centerRight,
                  3: pw.Alignment.centerRight,
                },
                columnWidths: {
                  0: const pw.FlexColumnWidth(4),
                  1: const pw.FlexColumnWidth(1),
                  2: const pw.FlexColumnWidth(2.4),
                  3: const pw.FlexColumnWidth(2.4),
                },
              ),
              pw.SizedBox(height: 10),
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: const pw.BoxDecoration(color: budgetTint),
                child: economicRow(
                  'Total del presupuesto',
                  _money(finance.quoted ?? 0),
                  highlight: true,
                ),
              ),
            ] else ...[
              heading('Recepción'),
              field(
                'Fecha de ingreso',
                received == null
                    ? null
                    : _displayDate(
                        DateTime.fromMillisecondsSinceEpoch(received),
                      ),
              ),
              field('Accesorios recibidos', order['received_accessories']),
              field('Falla declarada', order['issue']),
              if (order['frp_method'] != null)
                field('Método FRP a utilizar', order['frp_method']),
              field('Observaciones del ingreso', order['intake_notes']),
              field(
                'Estado',
                v370UiLabel(order['status']?.toString() ?? 'Sin registrar'),
              ),
              if (pickup != null) field('Retiro pactado', _displayDate(pickup)),
            ],
            if (!widget.budget) ...[
              heading('Resumen económico'),
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 9,
                ),
                decoration: const pw.BoxDecoration(color: budgetTint),
                child: pw.Column(
                  children: [
                    economicRow(
                      agreed != null ? 'Total acordado' : 'Total presupuestado',
                      total == null ? 'Sin presupuesto' : _money(total),
                    ),
                    economicRow('Seña recibida', _money(finance.deposits)),
                    economicRow('Total cobrado', _money(finance.received)),
                    economicRow(
                      balance != null && balance < 0
                          ? 'Cobrado por encima del presupuesto'
                          : 'Saldo restante',
                      balance == null ? 'Por calcular' : _money(balance.abs()),
                      highlight: true,
                    ),
                  ],
                ),
              ),
            ],
            if (widget.budget &&
                (finance.validityDays != null ||
                    finance.warranty != null ||
                    finance.notes != null)) ...[
              heading('Condiciones del presupuesto'),
              if (finance.validityDays != null)
                field('Validez', v370UiLabel('${finance.validityDays} días')),
              if (finance.warranty != null) field('Garantía', finance.warranty),
              if (finance.notes != null) field('Observaciones', finance.notes),
            ],
            pw.SizedBox(height: 18),
            pw.Text(
              v370UiLabel(
                'Firma / conformidad del cliente __________________________',
              ),
            ),
            if (photos.isNotEmpty) ...[
              pw.NewPage(),
              heading('Registro fotográfico · ${widget.code}'),
              for (var index = 0; index < photos.length; index += 2)
                pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 12),
                  child: pw.Row(
                    mainAxisAlignment: photos.length == 1
                        ? pw.MainAxisAlignment.center
                        : pw.MainAxisAlignment.start,
                    children: [
                      for (var column = 0; column < 2; column++)
                        if (index + column < photos.length)
                          pw.Container(
                            width: photos.length == 1 ? 420 : 230,
                            margin: const pw.EdgeInsets.only(right: 8),
                            child: pw.Column(
                              children: [
                                pw.Image(
                                  pw.MemoryImage(
                                    photos[index + column]['image']
                                        as Uint8List,
                                  ),
                                  width: photos.length == 1 ? 420 : 230,
                                  height: photos.length == 1 ? 230 : 145,
                                  fit: pw.BoxFit.contain,
                                ),
                                pw.SizedBox(height: 5),
                                pw.Text(
                                  'Foto ${index + column + 1}'
                                  '${attachmentDate(photos[index + column]['attached_at'] as int?)}',
                                  textAlign: pw.TextAlign.center,
                                ),
                              ],
                            ),
                          ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      );
      final bytes = await document.save();
      if (!mounted) return;

      final prefix = widget.budget ? 'presupuesto' : 'orden';
      await Printing.sharePdf(
        bytes: bytes,
        filename: '$prefix-$documentReference.pdf',
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: V370Text('No se pudo exportar el PDF.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    v370WatchLanguage(context);
    return OutlinedButton.icon(
      onPressed: _busy ? null : _export,
      icon: const V370Icon(Icons.picture_as_pdf_outlined),
      label: V370Text(_busy ? 'Generando PDF…' : 'Exportar PDF'),
    );
  }
}

Future<void> _createDeviceFrp(Database db) => db.execute('''
  CREATE TABLE device_frp (
    device_id INTEGER PRIMARY KEY REFERENCES devices(id) ON DELETE CASCADE,
    build_number TEXT NOT NULL,
    brand TEXT,
    model TEXT,
    android_version TEXT,
    processor_soc TEXT,
    binary TEXT,
    method TEXT
  )
''');

Future<List<Map<String, Object?>>> readFrpDevices() async {
  final db = await _openWorkshop();
  return db.rawQuery('''
    SELECT d.id, d.model, c.name AS customer,
           EXISTS(SELECT 1 FROM device_frp f WHERE f.device_id = d.id) AS has_frp
    FROM devices d
    JOIN customers c ON c.id = d.customer_id
    ORDER BY c.name COLLATE NOCASE, d.model COLLATE NOCASE, d.id
  ''');
}

Future<void> saveDeviceFrp(
  int deviceId,
  Map<String, Object?> ficha, {
  Map<String, Object?>? order,
}) async {
  final db = await _openWorkshop();
  await db.transaction((txn) async {
    await _writeDeviceFrp(txn, deviceId, ficha);
    if (order == null) return;
    final count = await txn.update(
      'work_orders',
      {'frp_method': ficha['method']},
      where: 'device_id = ? AND code = ? AND status NOT IN (?, ?) AND frp_method IS ?',
      whereArgs: [
        deviceId,
        order['code'],
        'Retirado',
        'Cancelado',
        order['frp_method'],
      ],
    );
    if (count != 1) {
      throw StateError('La orden cambió durante la consulta.');
    }
  });
}

Future<Map<String, Object?>?> _readDeviceFrp(int deviceId) async {
  final db = await _openWorkshop();
  final filas = await db.query(
    'device_frp',
    where: 'device_id = ?',
    whereArgs: [deviceId],
    limit: 1,
  );
  return filas.isEmpty ? null : filas.single;
}

class _DeviceFrpDetails extends StatefulWidget {
  const _DeviceFrpDetails({required this.ficha});

  final Map<String, Object?> ficha;

  @override
  State<_DeviceFrpDetails> createState() => _DeviceFrpDetailsState();
}

class _DeviceFrpDetailsState extends State<_DeviceFrpDetails> {
  Map<String, Object?> get ficha => widget.ficha;

  bool _deleting = false;
  bool _deleted = false;

  Future<void> _delete(int deviceId) async {
    if (_deleting) return;
    setState(() => _deleting = true);
    try {
      final confirmed = await _confirmFrpDelete(
        context,
        '¿Eliminar la información FRP?',
        'Se borrarán los datos FRP guardados en este equipo.',
      );
      if (!mounted || !confirmed) return;
      final db = await _openWorkshop();
      await db.delete(
        'device_frp',
        where: 'device_id = ?',
        whereArgs: [deviceId],
      );
      if (mounted) setState(() => _deleted = true);
    } catch (_) {
      if (mounted) {
        _frpMessage(context, 'No se pudo eliminar la información FRP.');
      }
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  String _valor(String campo, {String faltante = 'Sin verificar'}) {
    final valor = (ficha[campo] as String?)?.trim();
    return valor == null || valor.isEmpty ? faltante : valor;
  }

  @override
  Widget build(BuildContext context) {
    v370WatchLanguage(context);
    if (_deleted) return const SizedBox.shrink();
    final deviceId = ficha['device_id'] as int?;
    final compilacion = ficha['build_number'] as String;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 12),
        const Divider(),
        V370Text(
          'Información FRP',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        const V370Text('Número de compilación'),
        Row(
          children: [
            Expanded(child: SelectableText(compilacion)),
            IconButton(
              tooltip: v370UiNullable('Copiar compilación'),
              icon: const V370Icon(Icons.copy_outlined),
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: compilacion));
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: V370Text('Compilación copiada')),
                );
              },
            ),
          ],
        ),
        V370Text('Marca detectada: ${_valor('brand')}'),
        V370Text('Modelo detectado: ${_valor('model')}'),
        Text('Procesador (SoC): ${_valor('processor_soc')}'),
        V370Text('Versión de Android: ${_valor('android_version')}'),
        V370Text('Binario: ${_valor('binary')}'),
        Row(
          children: [
            Expanded(
              child: V370Text(
                'Método FRP: ${_valor('method', faltante: 'Sin seleccionar')}',
              ),
            ),
            if (deviceId != null)
              IconButton(
                tooltip: v370UiNullable('Eliminar información FRP'),
                icon: const V370Icon(
                  Icons.delete_outline,
                  color: Color(0xFFFF6675),
                ),
                onPressed: _deleting ? null : () => _delete(deviceId),
              ),
          ],
        ),
      ],
    );
  }
}

// v370: cierre de copias y exportacion

// Indicadores MVP: consultas de solo lectura; no modifica el esquema SQLite.
class WorkshopIndicatorsPage extends StatefulWidget {
  const WorkshopIndicatorsPage({super.key});

  @override
  State<WorkshopIndicatorsPage> createState() => _WorkshopIndicatorsPageState();
}

class _WorkshopIndicatorsPageState extends State<WorkshopIndicatorsPage>
    with WidgetsBindingObserver {
  late Future<Map<String, Object>> _data = _load();
  int _days = 30;
  String _area = "General";

  void _refresh() {
    if (mounted) setState(() => _data = _load());
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<Map<String, Object>> _load() async {
    final db = await _openWorkshop();
    Future<int> count(String sql, [List<Object?> args = const []]) async {
      final rows = await db.rawQuery(sql, args);
      return (rows.first.values.first as num?)?.toInt() ?? 0;
    }

    final now = DateTime.now();
    final tomorrow = DateTime(
      now.year,
      now.month,
      now.day,
    ).add(const Duration(days: 1));
    final periodEnd = tomorrow.millisecondsSinceEpoch;
    final since = tomorrow
        .subtract(Duration(days: _days))
        .millisecondsSinceEpoch;
    final states = await db.rawQuery(
      'SELECT status, COUNT(*) AS total FROM work_orders GROUP BY status ORDER BY status',
    );
    final paymentsByDay = await db.rawQuery(
      "SELECT strftime('%Y-%m-%d', received_at / 1000, 'unixepoch', 'localtime') AS day, "
      "SUM(amount_cents) AS total FROM order_payments "
      "WHERE received_at >= ? AND received_at < ? "
      "GROUP BY strftime('%Y-%m-%d', received_at / 1000, 'unixepoch', 'localtime') "
      "ORDER BY day",
      [since, periodEnd],
    );
    // Cada orden se contabiliza una sola vez por periodo.
    final deliveriesByDay = await db.rawQuery(
      '''
      SELECT
        strftime(
          '%Y-%m-%d',
          first_delivery / 1000,
          'unixepoch',
          'localtime'
        ) AS day,
        COUNT(*) AS total
      FROM (
        SELECT order_id, MIN(changed_at) AS first_delivery
        FROM order_status_history
        WHERE new_status = 'Retirado'
          AND changed_at >= ?
          AND changed_at < ?
        GROUP BY order_id
      )
      GROUP BY day
      ORDER BY day
      ''',
      [since, periodEnd],
    );
    final previousSince = tomorrow
        .subtract(Duration(days: _days * 2))
        .millisecondsSinceEpoch;
    final previousPayments = await count(
      'SELECT COALESCE(SUM(amount_cents),0) FROM order_payments '
      'WHERE received_at >= ? AND received_at < ?',
      [previousSince, since],
    );
    final finalizedPeriod = await count(
      "SELECT COUNT(DISTINCT order_id) FROM order_status_history "
      "WHERE new_status = 'Entregar' AND changed_at >= ? AND changed_at < ?",
      [since, periodEnd],
    );
    final previousFinalized = await count(
      "SELECT COUNT(DISTINCT order_id) FROM order_status_history "
      "WHERE new_status = 'Entregar' AND changed_at >= ? AND changed_at < ?",
      [previousSince, since],
    );
    final previousTransitions = await count(
      'SELECT COUNT(*) FROM order_status_history WHERE changed_at >= ? AND changed_at < ?',
      [previousSince, since],
    );
    final previousDeliveries = await count(
      "SELECT COUNT(DISTINCT order_id) FROM order_status_history "
      "WHERE new_status = 'Retirado' AND changed_at >= ? AND changed_at < ?",
      [previousSince, since],
    );
    final previousMovements = await count(
      'SELECT COUNT(*) FROM stock_movements WHERE recorded_at >= ? AND recorded_at < ?',
      [previousSince, since],
    );
    final previousStockIn = await count(
      'SELECT COALESCE(SUM(delta),0) FROM stock_movements '
      'WHERE recorded_at >= ? AND recorded_at < ? AND delta > 0',
      [previousSince, since],
    );
    final previousStockOut = await count(
      'SELECT COALESCE(SUM(-delta),0) FROM stock_movements '
      'WHERE recorded_at >= ? AND recorded_at < ? AND delta < 0',
      [previousSince, since],
    );
    final stockDelta = await count(
      'SELECT COALESCE(SUM(delta),0) FROM stock_movements WHERE recorded_at >= ? AND recorded_at < ?',
      [since, periodEnd],
    );
    final previousStockDelta = await count(
      'SELECT COALESCE(SUM(delta),0) FROM stock_movements '
      'WHERE recorded_at >= ? AND recorded_at < ?',
      [previousSince, since],
    );
    // A timestamped status transition exists; a creation date for customers,
    // orders, budgets and catalog items does not exist in this schema.
    // Do not infer historical creation counts from their numeric IDs.
    // Reconstruccion de ciclos de reparacion completados.
    final repairHistory = await db.rawQuery(
      '''
      SELECT h.order_id, h.previous_status, h.new_status,
             h.changed_at, o.received_at, o.planning_json
      FROM order_status_history h
      JOIN work_orders o ON o.id = h.order_id
      WHERE h.changed_at < ?
        AND EXISTS (
          SELECT 1
          FROM order_status_history done
          WHERE done.order_id = h.order_id
            AND done.new_status = 'Entregar'
            AND done.changed_at >= ?
            AND done.changed_at < ?
        )
      ORDER BY h.order_id, h.id
    ''',
      [periodEnd, since, periodEnd],
    );

    // Solo descontar intervalos de bloqueo verificables.
    List<({int start, int end})> readVerifiedBlocks(Object? raw) {
      final blocks = <({int start, int end})>[];

      if (raw is! String || raw.trim().isEmpty) {
        return blocks;
      }

      try {
        final decoded = jsonDecode(raw);
        if (decoded is! Map) return blocks;

        final waits = decoded['waits'];
        if (waits is! List) return blocks;

        for (final wait in waits) {
          if (wait is! Map) continue;

          final changes = wait['changes'];
          if (changes != null && changes is! List) continue;

          final versions = <Object?>[if (changes is List) ...changes, wait];

          int? began;
          int? closed;
          bool valid = true;

          for (final version in versions) {
            if (version is! Map || version['blocking'] != true) {
              valid = false;
              break;
            }

            final versionStart = version['start'];
            if (versionStart is! int || versionStart < 0) {
              valid = false;
              break;
            }

            began ??= versionStart;

            if (began != versionStart) {
              valid = false;
              break;
            }

            final end = version['end'];

            if (end != null) {
              if (end is! int || end < versionStart) {
                valid = false;
                break;
              }

              // La primera resolucion es verificable.
              // Una reapertura sin fecha exacta no lo es.
              closed = end;
              break;
            }
          }

          if (!valid || began == null) continue;

          final until = closed ?? periodEnd;

          if (until > began) {
            blocks.add((start: began, end: until));
          }
        }
      } catch (error) {
        debugPrint('v370 indicadores: planning_json invalido: $error');
      }

      blocks.sort((a, b) => a.start.compareTo(b.start));
      return blocks;
    }

    // Interseccion y union de bloqueos, sin duplicar esperas.
    int blockedDuration(
      int start,
      int end,
      List<({int start, int end})> blocks,
    ) {
      int total = 0;
      int cursor = start;

      for (final block in blocks) {
        final from = block.start > cursor ? block.start : cursor;

        final until = block.end < end ? block.end : end;

        if (until > from) {
          total += until - from;
          cursor = until;
        }

        if (cursor >= end) break;
      }

      return total;
    }

    var verifiedBlocks = <({int start, int end})>[];

    int? currentOrder;
    int? repairStart;
    int? lastAt;
    String? lastStatus;

    int accumulatedMs = 0;
    int completedMs = 0;
    int completedCycles = 0;

    bool hasRepair = false;
    bool reliable = true;

    for (final row in repairHistory) {
      final orderId = row['order_id'] as int;
      final changedAt = row['changed_at'] as int;
      final previous = _normalizarEstadoOrden(row['previous_status'] as String);
      final next = _normalizarEstadoOrden(row['new_status'] as String);

      if (currentOrder != orderId) {
        currentOrder = orderId;
        verifiedBlocks = readVerifiedBlocks(row['planning_json']);
        accumulatedMs = 0;
        repairStart = null;
        hasRepair = false;
        reliable = true;
        lastAt = null;
        lastStatus = null;

        // Una orden puede ingresar directamente en Reparacion.
        if (previous == 'Reparación') {
          final received = row['received_at'] as int?;
          if (received != null && received <= changedAt) {
            repairStart = received;
          } else {
            reliable = false;
          }
        }
      } else if (lastStatus != previous ||
          (lastAt != null && changedAt < lastAt)) {
        reliable = false;
        repairStart = null;
      }

      // Cerrar el intervalo al abandonar Reparacion.
      if (previous == 'Reparación' && next != 'Reparación') {
        if (repairStart != null && changedAt >= repairStart) {
          final blockedMs = blockedDuration(
            repairStart,
            changedAt,
            verifiedBlocks,
          );

          accumulatedMs += changedAt - repairStart - blockedMs;
          hasRepair = true;
        } else {
          reliable = false;
        }

        repairStart = null;
      }

      // Abrir un nuevo intervalo de Reparacion.
      if (next == 'Reparación' && previous != 'Reparación') {
        repairStart = changedAt;
      }

      // Contabilizar exclusivamente ciclos finalizados.
      if (next == 'Entregar') {
        if (reliable &&
            hasRepair &&
            changedAt >= since &&
            changedAt < periodEnd) {
          completedMs += accumulatedMs;
          completedCycles++;
        }
      }

      // Separar ciclos terminados, retirados o cancelados.
      if (next == 'Entregar' || next == 'Retirado' || next == 'Cancelado') {
        accumulatedMs = 0;
        repairStart = null;
        hasRepair = false;
        reliable = true;
      }

      lastAt = changedAt;
      lastStatus = next;
    }

    final avgMs = completedCycles == 0 ? null : completedMs / completedCycles;
    return {
      'previousTransitions': previousTransitions,
      'previousDeliveries': previousDeliveries,
      'previousMovements': previousMovements,
      'previousStockIn': previousStockIn,
      'previousStockOut': previousStockOut,
      'stockDelta': stockDelta,
      'previousStockDelta': previousStockDelta,
      'previousPayments': previousPayments,
      'finalizedPeriod': finalizedPeriod,
      'previousFinalized': previousFinalized,
      'avgRepairHours': avgMs == null ? -1.0 : avgMs / 3600000,
      'paymentsByDay': paymentsByDay,
      'deliveriesByDay': deliveriesByDay,
      'customers': await count('SELECT COUNT(*) FROM customers'),
      'orders': await count('SELECT COUNT(*) FROM work_orders'),
      'budgets': await count('SELECT COUNT(*) FROM budgets'),
      'states': states,
      'payments': await count(
        'SELECT COALESCE(SUM(amount_cents),0) FROM order_payments WHERE received_at >= ? AND received_at < ?',
        [since, periodEnd],
      ),
      'stock': await count('SELECT COUNT(*) FROM stock_items'),
      'units': await count('SELECT COALESCE(SUM(quantity),0) FROM stock_items'),
      'movements': await count(
        'SELECT COUNT(*) FROM stock_movements WHERE recorded_at >= ? AND recorded_at < ?',
        [since, periodEnd],
      ),
      'retired': await count(
        'SELECT COUNT(*) FROM work_orders WHERE status = ?',
        ['Retirado'],
      ),
      'active': await count(
        "SELECT COUNT(*) FROM work_orders WHERE status NOT IN ('Retirado','Entregar','Cancelado')",
      ),
      'ready': await count(
        "SELECT COUNT(*) FROM work_orders WHERE status = 'Entregar'",
      ),
      'transitions': await count(
        'SELECT COUNT(*) FROM order_status_history WHERE changed_at >= ? AND changed_at < ?',
        [since, periodEnd],
      ),
      'deliveredPeriod': await count(
        "SELECT COUNT(DISTINCT order_id) FROM order_status_history WHERE new_status = 'Retirado' AND changed_at >= ? AND changed_at < ?",
        [since, periodEnd],
      ),
      'attendedCustomers': await count(
        'SELECT COUNT(DISTINCT d.customer_id) FROM devices d JOIN work_orders w ON w.device_id = d.id',
      ),
      'stockIn': await count(
        'SELECT COALESCE(SUM(delta),0) FROM stock_movements WHERE recorded_at >= ? AND recorded_at < ? AND delta > 0',
        [since, periodEnd],
      ),
      'stockOut': await count(
        'SELECT COALESCE(SUM(-delta),0) FROM stock_movements WHERE recorded_at >= ? AND recorded_at < ? AND delta < 0',
        [since, periodEnd],
      ),
    };
  }

  static const _cyan = Color(0xFF57D7F5);
  static const _muted = Color(0xFFAAB6C3);
  static const _panel = Color(0xFF1A202A);
  static const _border = Color(0xFF34414F);

  static const _statusColors = <String, Color>{
    'Pendiente': Color(0xFFFF6675),
    'Diagnóstico': Color(0xFFC69AFF),
    'Presupuestado': Color(0xFFFFD166),
    'Reparación': Color(0xFF57D7F5),
    'Entregar': Color(0xFF6BE6A0),
    'Retirado': Color(0xFF729BFF),
    'Cancelado': Color(0xFFC1CBD8),
  };

  String _stateLabel(String status) {
    if (status == 'Entregar') return 'Listo para entregar';
    if (status == 'Retirado') return 'Entregado';
    return status;
  }

  IconData _metricIcon(String label) {
    final name = label.toLowerCase();
    if (name.contains('cliente')) return Icons.people_outline_rounded;
    if (name.contains('entregar') || name.contains('retiro')) {
      return Icons.inventory_2_outlined;
    }
    if (name.contains('entregad') || name.contains('entrega')) {
      return Icons.task_alt_rounded;
    }
    if (name.contains('cobrad') || name.contains('pago')) {
      return Icons.payments_outlined;
    }
    if (name.contains('presupuesto')) return Icons.receipt_long_outlined;
    if (name.contains('stock') ||
        name.contains('unidad') ||
        name.contains('artículo')) {
      return Icons.inventory_2_outlined;
    }
    if (name.contains('movimiento')) return Icons.swap_horiz_rounded;
    if (name.contains('cambio')) return Icons.sync_alt_rounded;
    if (name.contains('activ') || name.contains('reparaci')) {
      return Icons.build_outlined;
    }
    return Icons.assignment_outlined;
  }

  Widget _tile(
    String label,
    Object? value, {
    Color color = _cyan,
    int? current,
    int? previous,
    bool lowerIsBetter = false,
    bool neutralTrend = false,
    String? explanation,
  }) {
    final change = current == null || previous == null
        ? (explanation ?? 'Sin historial comparable')
        : _periodChange(current, previous);
    final direction = current == null || previous == null || previous <= 0
        ? 0
        : current.compareTo(previous);
    final favorable = lowerIsBetter ? direction < 0 : direction > 0;
    final trendColor =
        neutralTrend || direction == 0 || current == null || previous == null
        ? v370UiColor(context, _muted)
        : favorable
        ? v370UiColor(context, const Color(0xFF6BE6A0))
        : v370UiColor(context, const Color(0xFFFF6675));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        color: v370UiColor(context, _panel),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: v370UiColor(context, _border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: V370Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: v370UiColor(context, _muted),
                    fontSize: 10.5,
                  ),
                ),
              ),
              V370Icon(
                _metricIcon(label),
                size: 16,
                color: v370UiColor(context, color),
              ),
            ],
          ),
          const SizedBox(height: 5),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              '$value',
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                color: v370UiColor(context, color),
                fontSize: 21,
                height: 1,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const Spacer(),
          Row(
            children: [
              V370Icon(
                direction > 0
                    ? Icons.arrow_upward_rounded
                    : direction < 0
                    ? Icons.arrow_downward_rounded
                    : Icons.remove_rounded,
                size: 14,
                color: trendColor,
              ),
              const SizedBox(width: 3),
              Expanded(
                child: V370Text(
                  change,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: trendColor,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _insightTile(
    String label,
    Object? value,
    String insight, {
    Color color = _cyan,
    bool? positive,
  }) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
    decoration: BoxDecoration(
      color: v370UiColor(context, _panel),
      borderRadius: BorderRadius.circular(13),
      border: Border.all(color: v370UiColor(context, _border)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: V370Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: v370UiColor(context, _muted),
                  fontSize: 11,
                ),
              ),
            ),
            V370Icon(
              _metricIcon(label),
              color: v370UiColor(context, color),
              size: 17,
            ),
          ],
        ),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            '$value',
            style: TextStyle(
              color: v370UiColor(context, color),
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const Spacer(),
        V370Text(
          insight,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: positive == null
                ? v370UiColor(context, _muted)
                : positive
                ? v370UiColor(context, const Color(0xFF6BE6A0))
                : v370UiColor(context, const Color(0xFFFF6675)),
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );

  String _moneyKpi(int cents) {
    final amount = (cents / 100).round();
    final digits = amount.toString();
    final result = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) result.write('.');
      result.write(digits[i]);
    }
    return '\$ ${result.toString()}';
  }

  String _periodChange(int current, int previous) {
    final english = Localizations.localeOf(context).languageCode == 'en';

    if (current == previous) {
      return english ? 'No change' : 'Sin variación';
    }

    if (previous <= 0) {
      return english ? 'No comparison base' : 'Sin base comparable';
    }

    final pct = (current - previous) * 100 / previous;
    final sign = pct > 0 ? '+' : '-';

    if (pct.abs() < 0.1) {
      return '$sign<0.1 %';
    }

    final digits = pct.abs() >= 10 ? 0 : 1;
    return '$sign${pct.abs().toStringAsFixed(digits)} %';
  }

  Widget _tiles(List<Widget> children) => GridView.count(
    crossAxisCount: 2,
    shrinkWrap: true,
    physics: const NeverScrollableScrollPhysics(),
    mainAxisExtent: 91,
    mainAxisSpacing: 9,
    crossAxisSpacing: 9,
    children: children,
  );

  Widget _stockColumns(int incoming, int outgoing) {
    final maxCount = incoming > outgoing ? incoming : outgoing;
    Widget column(String label, int count, Color color) => Expanded(
      child: Column(
        children: [
          Text(
            '$count',
            style: TextStyle(
              color: v370UiColor(context, color),
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 7),
          SizedBox(
            height: 95,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: FractionallySizedBox(
                heightFactor: maxCount == 0
                    ? 0.03
                    : (count / maxCount).clamp(0.03, 1.0),
                child: Container(
                  width: 58,
                  decoration: BoxDecoration(
                    color: v370UiColor(context, color),
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(8),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 9),
          V370Text(
            label,
            style: TextStyle(color: v370UiColor(context, _muted), fontSize: 12),
          ),
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: v370UiColor(context, _panel),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: v370UiColor(context, _border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          V370Text(
            'Entradas y salidas · unidades del período',
            style: TextStyle(color: v370UiColor(context, _muted), fontSize: 12),
          ),
          const SizedBox(height: 20),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              column(
                'Entradas',
                incoming,
                v370UiColor(context, const Color(0xFF6BE6A0)),
              ),
              const SizedBox(width: 16),
              column(
                'Salidas',
                outgoing,
                v370UiColor(context, const Color(0xFFFF6675)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _bar(String label, int value, int maximum, Color color) {
    final fraction = maximum > 0 ? (value / maximum).clamp(0.0, 1.0) : 0.0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: V370Text(
                  label,
                  style: TextStyle(
                    color: v370UiColor(context, const Color(0xFFEAF0F5)),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                '$value',
                style: TextStyle(
                  color: v370UiColor(context, color),
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          Align(
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: fraction == 0 ? 0.001 : fraction,
              child: Container(
                height: 7,
                decoration: BoxDecoration(
                  color: v370UiColor(context, color),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _chartPanel({required String title, required List<Widget> children}) =>
      Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(15, 15, 15, 3),
        decoration: BoxDecoration(
          color: v370UiColor(context, _panel),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: v370UiColor(context, _border)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            V370Text(
              title,
              style: TextStyle(
                color: v370UiColor(context, _muted),
                fontSize: 12,
              ),
            ),
            const SizedBox(height: 14),
            ...children,
          ],
        ),
      );

  Color _areaColor(String name) {
    switch (name) {
      case 'General':
        return v370UiColor(context, const Color(0xFF57D7F5));
      case 'Reparaciones':
        return v370UiColor(context, const Color(0xFFFFB86B));
      case 'Clientes':
        return v370UiColor(context, const Color(0xFFB99AFF));
      case 'Finanzas':
        return v370UiColor(context, const Color(0xFF6BE6A0));
      case 'Inventario':
        return v370UiColor(context, const Color(0xFFE8C76D));
      default:
        return v370UiColor(context, const Color(0xFF72A6FF));
    }
  }

  Widget _selector(String name, IconData icon) {
    final chosen = _area == name;
    final accent = _areaColor(name);
    return InkWell(
      onTap: () => setState(() => _area = name),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 2),
        decoration: BoxDecoration(
          color: chosen
              ? v370UiColor(context, const Color(0xFF153642))
              : v370UiColor(context, const Color(0xFF202733)),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: chosen
                ? v370UiColor(context, _cyan)
                : v370UiColor(context, _border),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: V370Icon(icon, size: 21, color: accent),
            ),
            const SizedBox(height: 5),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                name,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: chosen ? FontWeight.w700 : FontWeight.w500,
                  color: chosen
                      ? v370UiColor(context, _cyan)
                      : v370UiColor(context, const Color(0xFFD5DDE6)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _generalDonut(Map<String, Object> d) {
    final states = d['states'] as List<Map<String, Object?>>;
    final counts = <String, int>{
      for (final row in states)
        '${row['status']}': (row['total'] as num?)?.toInt() ?? 0,
    };
    final total = d['orders'] as int;
    final segments = [
      for (final entry in _statusColors.entries)
        _V370DonutSlice(
          _stateLabel(entry.key),
          counts[entry.key] ?? 0,
          v370UiColor(context, entry.value),
        ),
    ];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: v370UiColor(context, _panel),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: v370UiColor(context, _border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          V370Text(
            'Distribución de órdenes',
            style: TextStyle(
              color: v370UiColor(context, const Color(0xFFEAF0F5)),
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          V370Text(
            'Porcentaje de órdenes en cada estado actual',
            style: TextStyle(color: v370UiColor(context, _muted), fontSize: 11),
          ),
          const SizedBox(height: 15),
          Center(
            child: SizedBox(
              height: 176,
              width: 176,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  CustomPaint(
                    size: const Size(176, 176),
                    painter: _V370GeneralDonutPainter(
                      segments,
                      Theme.of(context).brightness == Brightness.light,
                    ),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '$total',
                        style: TextStyle(
                          color: v370UiColor(context, const Color(0xFFEAF0F5)),
                          fontSize: 31,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      V370Text(
                        'órdenes',
                        style: TextStyle(
                          color: v370UiColor(context, _muted),
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          for (final segment in segments)
            Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: segment.color,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: V370Text(
                      segment.label,
                      style: TextStyle(
                        color: v370UiColor(context, const Color(0xFFD5DDE6)),
                        fontSize: 12,
                      ),
                    ),
                  ),
                  Text(
                    '${segment.count}',
                    style: TextStyle(
                      color: v370UiColor(context, const Color(0xFFEAF0F5)),
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 45,
                    child: Text(
                      total == 0
                          ? '0 %'
                          : '${(segment.count * 100 / total).toStringAsFixed(0)} %',
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        color: v370UiColor(context, _muted),
                        fontSize: 11,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (total == 0)
            V370Text(
              'Todavía no hay órdenes registradas.',
              style: TextStyle(
                color: v370UiColor(context, _muted),
                fontSize: 11,
              ),
            ),
        ],
      ),
    );
  }

  Widget _summaryRow(String label, Object? value) => Padding(
    padding: const EdgeInsets.only(bottom: 13),
    child: Row(
      children: [
        Expanded(
          child: V370Text(
            label,
            style: TextStyle(
              color: v370UiColor(context, const Color(0xFFD5DDE6)),
              fontSize: 12,
            ),
          ),
        ),
        Text(
          '$value',
          style: TextStyle(
            color: v370UiColor(context, _cyan),
            fontWeight: FontWeight.w800,
            fontSize: 15,
          ),
        ),
      ],
    ),
  );

  Widget _dailyChart(
    String title,
    List<Map<String, Object?>> rows,
    Color color, {
    bool money = false,
  }) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    String dayKey(DateTime date) => date.toIso8601String().substring(0, 10);
    final totals = <String, int>{
      for (final row in rows)
        row['day'] as String: (row['total'] as num?)?.toInt() ?? 0,
    };
    final values = List<int>.generate(_days, (i) {
      final date = today.subtract(Duration(days: _days - 1 - i));
      return totals[dayKey(date)] ?? 0;
    });
    final maxValue = values.fold<int>(0, (a, b) => a > b ? a : b);
    final tickStep = maxValue <= 4 ? 1 : (maxValue / 4).ceil();
    final axisMaximum = (maxValue / tickStep).ceil() * tickStep;
    final startDate = today.subtract(Duration(days: _days - 1));
    String dateLabel(DateTime date) =>
        '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}';
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: v370UiColor(context, _panel),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: v370UiColor(context, _border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          V370Text(
            title,
            style: TextStyle(
              color: v370UiColor(context, const Color(0xFFEAF0F5)),
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 5),
          V370Text(
            money
                ? 'Eje vertical: importe cobrado (ARS) · Eje horizontal: fecha'
                : 'Eje vertical: cantidad de órdenes · Eje horizontal: fecha',
            style: TextStyle(color: v370UiColor(context, _muted), fontSize: 10),
          ),
          const SizedBox(height: 14),
          if (maxValue == 0)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: V370Text(
                  'Sin registros en este período',
                  style: TextStyle(
                    color: v370UiColor(context, _muted),
                    fontSize: 12,
                  ),
                ),
              ),
            )
          else
            SizedBox(
              height: 160,
              width: double.infinity,
              child: CustomPaint(
                painter: _V370PeriodLinePainter(
                  values: values,
                  maximum: axisMaximum,
                  color: v370UiColor(context, color),
                  money: money,
                  light: Theme.of(context).brightness == Brightness.light,
                ),
              ),
            ),
          if (maxValue > 0)
            Padding(
              padding: const EdgeInsets.only(left: 37, top: 5),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    dateLabel(startDate),
                    style: TextStyle(
                      color: v370UiColor(context, _muted),
                      fontSize: 10,
                    ),
                  ),
                  Text(
                    dateLabel(today),
                    style: TextStyle(
                      color: v370UiColor(context, _muted),
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 9),
          V370Text(
            money
                ? 'Total cobrado: ${_money(values.fold<int>(0, (a, b) => a + b))}'
                : 'Total de órdenes entregadas: ${values.fold<int>(0, (a, b) => a + b)}',
            style: TextStyle(color: v370UiColor(context, _muted), fontSize: 11),
          ),
        ],
      ),
    );
  }

  Widget _content(Map<String, Object> d) {
    final states = d['states'] as List<Map<String, Object?>>;
    final counts = <String, int>{
      for (final row in states)
        '${row['status']}': (row['total'] as num?)?.toInt() ?? 0,
    };
    final maximum = counts.values.fold<int>(0, (a, b) => a > b ? a : b);
    final incoming = d['stockIn'] as int;
    final outgoing = d['stockOut'] as int;
    switch (_area) {
      case 'General':
        final finalized = d['finalizedPeriod'] as int;
        final oldFinalized = d['previousFinalized'] as int;
        final payments = d['payments'] as int;
        final oldPayments = d['previousPayments'] as int;
        final avg = d['avgRepairHours'] as double;
        final avgLabel = avg < 0
            ? '—'
            : avg < 0.1
            ? '${(avg * 60).round()} min'
            : avg < 24
            ? '${avg.toStringAsFixed(1)} h'
            : '${(avg / 24).toStringAsFixed(1)} días';
        return Column(
          children: [
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisExtent: 108,
              mainAxisSpacing: 9,
              crossAxisSpacing: 9,
              children: [
                _insightTile(
                  'Órdenes activas',
                  d['active'],
                  'En proceso',
                  color: v370UiColor(context, _cyan),
                ),
                _insightTile(
                  'Finalizadas · $_days días',
                  finalized,
                  _periodChange(finalized, oldFinalized),
                  positive: oldFinalized <= 0 || finalized == oldFinalized
                      ? null
                      : finalized > oldFinalized,
                  color: v370UiColor(context, const Color(0xFF6BE6A0)),
                ),
                _insightTile(
                  'Tiempo medio reparación',
                  avgLabel,
                  avg < 0
                      ? 'Sin datos suficientes'
                      : (Localizations.localeOf(context).languageCode == 'en'
                            ? 'Minus known waits'
                            : 'Menos bloqueos'),
                  color: v370UiColor(context, const Color(0xFFB99AFF)),
                ),
                _insightTile(
                  'Ingresos · $_days días',
                  _moneyKpi(payments),
                  _periodChange(payments, oldPayments),
                  positive: oldPayments <= 0 || payments == oldPayments
                      ? null
                      : payments > oldPayments,
                  color: v370UiColor(context, const Color(0xFFE8C76D)),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _generalDonut(d),
            const SizedBox(height: 12),
            _chartPanel(
              title: 'Resumen de órdenes',
              children: [
                _summaryRow('Órdenes registradas', d['orders']),
                _summaryRow('Pendientes de entrega', d['ready']),
                _summaryRow('Entregadas', d['retired']),
              ],
            ),
          ],
        );
      case 'Reparaciones':
        return Column(
          children: [
            _tiles([
              _tile(
                'Órdenes registradas',
                d['orders'],
                explanation: 'Sin fecha de alta',
              ),
              _tile(
                'Cambios de estado · $_days días',
                d['transitions'],
                color: v370UiColor(context, const Color(0xFFFFD166)),
                current: d['transitions'] as int,
                previous: d['previousTransitions'] as int,
                neutralTrend: true,
              ),
            ]),
            const SizedBox(height: 12),
            _chartPanel(
              title: 'Distribución actual por estado',
              children: [
                for (final entry in _statusColors.entries)
                  _bar(
                    _stateLabel(entry.key),
                    counts[entry.key] ?? 0,
                    maximum,
                    entry.value,
                  ),
              ],
            ),
          ],
        );
      case 'Clientes':
        final total = d['customers'] as int;
        final attended = d['attendedCustomers'] as int;
        return Column(
          children: [
            _tiles([
              _tile(
                'Clientes registrados',
                total,
                color: v370UiColor(context, const Color(0xFFC69AFF)),
                explanation: 'Sin fecha de alta',
              ),
              _tile(
                'Clientes con órdenes',
                attended,
                explanation: 'Sin fecha de primera orden',
              ),
            ]),
            const SizedBox(height: 12),
            _chartPanel(
              title: 'Clientes con órdenes',
              children: [
                _bar(
                  'Con órdenes',
                  attended,
                  total,
                  v370UiColor(context, const Color(0xFFC69AFF)),
                ),
                _bar(
                  'Sin órdenes',
                  (total - attended).clamp(0, total),
                  total,
                  v370UiColor(context, const Color(0xFF729BFF)),
                ),
              ],
            ),
          ],
        );
      case 'Finanzas':
        return Column(
          children: [
            _tiles([
              _tile(
                'Cobrado · $_days días',
                _moneyKpi(d['payments'] as int),
                color: v370UiColor(context, const Color(0xFF6BE6A0)),
                current: d['payments'] as int,
                previous: d['previousPayments'] as int,
              ),
              _tile(
                'Presupuestos registrados',
                d['budgets'],
                color: v370UiColor(context, const Color(0xFFFFD166)),
                explanation: 'Sin fecha de alta',
              ),
            ]),
            const SizedBox(height: 12),
            _dailyChart(
              'Evolución de cobros · $_days días',
              d['paymentsByDay'] as List<Map<String, Object?>>,
              v370UiColor(context, const Color(0xFF6BE6A0)),
              money: true,
            ),
          ],
        );
      case 'Inventario':
        return Column(
          children: [
            _tiles([
              _tile(
                'Artículos en catálogo',
                d['stock'],
                explanation: 'Sin fecha de alta',
              ),
              _tile(
                'Unidades existentes',
                d['units'],
                explanation:
                    Localizations.localeOf(context).languageCode == 'en'
                    ? 'Current stock'
                    : 'Existencias actuales',
              ),
              _tile(
                'Movimientos · $_days días',
                d['movements'],
                current: d['movements'] as int,
                previous: d['previousMovements'] as int,
                neutralTrend: true,
              ),
              _tile(
                'Unidades ingresadas',
                incoming,
                color: v370UiColor(context, const Color(0xFF6BE6A0)),
                current: incoming,
                previous: d['previousStockIn'] as int,
                neutralTrend: true,
              ),
            ]),
            const SizedBox(height: 12),
            _stockColumns(incoming, outgoing),
          ],
        );
      default:
        return Column(
          children: [
            _tiles([
              _tile(
                'Entregas · $_days días',
                d['deliveredPeriod'],
                color: v370UiColor(context, const Color(0xFF6BE6A0)),
                current: d['deliveredPeriod'] as int,
                previous: d['previousDeliveries'] as int,
              ),
              _tile(
                'Cambios de estado · $_days días',
                d['transitions'],
                current: d['transitions'] as int,
                previous: d['previousTransitions'] as int,
                neutralTrend: true,
              ),
            ]),
            const SizedBox(height: 12),
            _dailyChart(
              'Cantidad de órdenes entregadas por día · $_days días',
              d['deliveriesByDay'] as List<Map<String, Object?>>,
              v370UiColor(context, _cyan),
            ),
          ],
        );
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: v370UiColor(context, const Color(0xFF11151D)),
    appBar: OrdenSocHeader(
      title: const V370Text('Indicadores'),
      showSectionMenu: false,
    ),
    body: FutureBuilder<Map<String, Object>>(
      future: _data,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: TextButton(
              onPressed: _refresh,
              child: const V370Text(
                'No se pudieron leer los indicadores. Reintentar',
              ),
            ),
          );
        }
        if (snapshot.connectionState != ConnectionState.done ||
            !snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        return RefreshIndicator(
          onRefresh: () async {
            final next = _load();
            setState(() => _data = next);
            await next;
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            children: [
              V370Text(
                'CENTRO DE GESTIÓN',
                style: TextStyle(
                  color: v370UiColor(context, _muted),
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.7,
                ),
              ),
              const SizedBox(height: 4),
              V370Text(
                'Resumen del taller',
                style: TextStyle(
                  color: v370UiColor(context, const Color(0xFFEAF0F5)),
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 15),
              GridView.count(
                crossAxisCount: 3,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                childAspectRatio: 1.28,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                children: [
                  _selector('General', Icons.dashboard_outlined),
                  _selector('Reparaciones', Icons.handyman_outlined),
                  _selector('Clientes', Icons.people_outline),
                  _selector('Finanzas', Icons.account_balance_wallet_outlined),
                  _selector('Inventario', Icons.inventory_2_outlined),
                  _selector('Productividad', Icons.insights_outlined),
                ],
              ),
              const SizedBox(height: 14),
              if (_area != 'Clientes')
                Wrap(
                  spacing: 8,
                  children: [
                    for (final days in [7, 30, 90])
                      ChoiceChip(
                        label: V370Text('$days días'),
                        selected: _days == days,
                        selectedColor: v370UiColor(
                          context,
                          const Color(0xFF16404A),
                        ),
                        labelStyle: TextStyle(
                          color: _days == days
                              ? v370UiColor(context, _cyan)
                              : v370UiColor(context, _muted),
                        ),
                        onSelected: (_) => setState(() {
                          _days = days;
                          _data = _load();
                        }),
                      ),
                  ],
                ),
              const SizedBox(height: 12),
              V370Text(
                _area == 'General' ? 'Resumen general' : _area,
                style: TextStyle(
                  color: v370UiColor(context, const Color(0xFFEAF0F5)),
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              _content(snapshot.requireData),
              const SizedBox(height: 18),
              V370Text(
                'Los estados y las existencias reflejan valores actuales. '
                'Los períodos afectan cobros, movimientos y entregas. '
                'No se calcula rentabilidad ni productividad individual.',
                style: TextStyle(
                  color: v370UiColor(context, _muted),
                  fontSize: 10,
                  height: 1.4,
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}

class _V370PeriodLinePainter extends CustomPainter {
  final List<int> values;
  final int maximum;
  final Color color;
  final bool money;
  final bool light;
  const _V370PeriodLinePainter({
    required this.values,
    required this.maximum,
    required this.color,
    this.money = false,
    this.light = false,
  });

  String _shortMoney(int cents) {
    final pesos = cents / 100;
    if (pesos >= 1000000) return '\$${(pesos / 1000000).toStringAsFixed(1)} M';
    if (pesos >= 1000) return '\$${(pesos / 1000).toStringAsFixed(0)} mil';
    return '\$${pesos.toStringAsFixed(0)}';
  }

  @override
  void paint(Canvas canvas, Size size) {
    const left = 48.0;
    const top = 9.0;
    final right = size.width - 5;
    final bottom = size.height - 12;
    final width = right - left;
    final height = bottom - top;
    final grid = Paint()
      ..color = (light ? const Color(0xffcbd5e1) : const Color(0xFF34414F))
      ..strokeWidth = 1;
    final steps = maximum <= 4 ? maximum : 4;
    for (var i = 0; i <= steps; i++) {
      final value = maximum * i ~/ steps;
      final y = bottom - height * i / steps;
      canvas.drawLine(Offset(left, y), Offset(right, y), grid);
      final label = TextPainter(
        text: TextSpan(
          text: money ? _shortMoney(value) : '$value',
          style: TextStyle(
            color: light ? const Color(0xff566477) : const Color(0xFFAAB6C3),
            fontSize: 10,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      label.paint(canvas, Offset(left - 7 - label.width, y - label.height / 2));
    }
    if (values.isEmpty || maximum <= 0) return;
    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final x = values.length == 1
          ? left + width / 2
          : left + width * i / (values.length - 1);
      final y = bottom - values[i] / maximum * height;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _V370PeriodLinePainter old) =>
      old.values.toString() != values.toString() ||
      old.maximum != maximum ||
      old.color != color ||
      old.money != money ||
      old.light != light;
}

class _V370DonutSlice {
  final String label;
  final int count;
  final Color color;
  const _V370DonutSlice(this.label, this.count, this.color);
}

class _V370GeneralDonutPainter extends CustomPainter {
  final List<_V370DonutSlice> slices;
  final bool light;
  const _V370GeneralDonutPainter(this.slices, this.light);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(9, 9, size.width - 18, size.height - 18);
    final base = Paint()
      ..color = (light ? const Color(0xffcbd5e1) : const Color(0xFF34414F))
      ..style = PaintingStyle.stroke
      ..strokeWidth = 22;
    canvas.drawArc(rect, 0, 2 * math.pi, false, base);
    final total = slices.fold<int>(0, (sum, slice) => sum + slice.count);
    if (total <= 0) return;
    var start = -math.pi / 2;
    for (final slice in slices) {
      if (slice.count <= 0) continue;
      final sweep = 2 * math.pi * slice.count / total;
      final paint = Paint()
        ..color = slice.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 22
        ..strokeCap = StrokeCap.butt;
      canvas.drawArc(rect, start, sweep, false, paint);
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _V370GeneralDonutPainter old) => true;
}

Future<void> v370SyncWorkshopReminders() async {
  try {
    const storage = FlutterSecureStorage();

    final language = await storage.read(key: 'v370_ui_language_v1');

    final english = language == 'en';

    await V370ReminderSync.instance.synchronize(
      english: english,
      loadCandidates: () async {
        final prefs = await V370NotificationPreferences.instance.load();

        final orders = await _readOrders();

        final candidates = <V370ReminderCandidate>[];

        final coordinator = V370ReminderCoordinator.instance;
        final now = DateTime.now();

        for (final order in orders) {
          final status = _normalizarEstadoOrden(order['status'] as String);

          candidates.addAll(
            coordinator.buildCandidates(
              order,
              prefs,
              normalizedStatus: status,
              english: english,
              now: now,
            ),
          );
        }

        return candidates;
      },
    );

    debugPrint('v370: recordatorios sincronizados.');
  } catch (error, stack) {
    debugPrint('v370 recordatorios: $error');
    debugPrintStack(stackTrace: stack);
  }
}

Future<void> _addPickupMinutes(Database db) async {
  await db.execute(
    'ALTER TABLE work_orders ADD COLUMN pickup_minutes INTEGER '
    'CHECK (pickup_minutes IS NULL OR '
    '(pickup_minutes >= 0 AND pickup_minutes < 1440))',
  );
}

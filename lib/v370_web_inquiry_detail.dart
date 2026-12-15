import 'dart:async';

import 'package:flutter/material.dart';

import 'orden_soc.dart';
import 'velo_azul.dart';
import 'workshop_sample.dart';
import 'v370_web_inquiry_actions.dart';

class V370WebInquiryDetail extends StatefulWidget {
  const V370WebInquiryDetail({
    super.key,
    required this.row,
    required this.english,
    required this.setRead,
    this.deleteInquiry,
    this.editContact,
  });

  final Map<String, Object?> row;
  final bool english;
  final Future<void> Function(int id, bool read) setRead;
  final Future<void> Function(int id)? deleteInquiry;
  final InquiryContactEdit? editContact;

  @override
  State<V370WebInquiryDetail> createState() => _V370WebInquiryDetailState();
}

class _V370WebInquiryDetailState extends State<V370WebInquiryDetail> {
  late bool _read = widget.row['leida_en'] != null;
  bool _busy = false;
  bool _failed = false;
  late int? _customerId = widget.row['cliente_id'] as int?;
  bool _customerBusy = false;
  bool _actionBusy = false;
  late final Map<String, Object?> _row = Map.of(widget.row);

  Future<void> _delete() async {
    if (_busy || _customerBusy || _actionBusy || widget.deleteInquiry == null) {
      return;
    }
    setState(() => _actionBusy = true);
    try {
      if (!await confirmWebInquiryDelete(context, widget.english) || !mounted) {
        return;
      }
      await widget.deleteInquiry!(_row['server_id'] as int);
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                'No se pudo eliminar la consulta.',
                'Could not delete inquiry.',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _actionBusy = false);
    }
  }

  Future<void> _edit() async {
    if (_busy || _customerBusy || _actionBusy || widget.editContact == null) {
      return;
    }
    setState(() => _actionBusy = true);
    try {
      final edited = await showDialog<Map<String, Object?>>(
        context: context,
        builder: (_) =>
            InquiryContactDialog(row: _row, english: widget.english),
      );
      if (!mounted || edited == null) return;
      await widget.editContact!(
        _row['server_id'] as int,
        edited['nombre'] as String,
        edited['telefono'] as String,
        edited['correo'] as String?,
      );
      if (mounted) setState(() => _row.addAll(edited));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                'No se pudieron guardar los cambios.',
                'Could not save changes.',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _actionBusy = false);
    }
  }

  Future<void> _customerAction() async {
    if (_customerBusy || _actionBusy || _busy) return;
    setState(() => _customerBusy = true);
    try {
      final id = await createWorkshopCustomerFromWeb(context, _row);
      if (!mounted || id == null) return;
      setState(() {
        _customerId = id;
        _row['cliente_id'] = id;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            tr(
              'Cliente y equipo registrados.',
              'Customer and device registered.',
            ),
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              tr(
                'No se pudo abrir la ficha. Reintentá.',
                'Could not open the customer record. Try again.',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _customerBusy = false);
    }
  }

  String tr(String es, String en) => widget.english ? en : es;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_read) unawaited(_setRead(true));
    });
  }

  Future<void> _setRead(bool value) async {
    if (_busy || _actionBusy || _customerBusy || value == _read) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      await widget.setRead(widget.row['server_id'] as int, value);
      if (mounted) setState(() => _read = value);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _symptom(String s) => widget.english
      ? const {
              'No responde el táctil': 'Touchscreen not responding',
              'Se descarga rápido': 'Battery drains quickly',
              'No carga': 'Not charging',
              'Mantenimiento': 'Maintenance',
              'Software': 'Software',
              'Diagnóstico': 'Diagnosis',
              'No sé qué le pasa': 'Not sure what is wrong',
              'No enciende': 'Will not turn on',
            }[s] ??
            s
      : s;

  Widget _field(String label, Object? value) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 3),
        SelectableText(
          value == null || value.toString().trim().isEmpty
              ? tr('No informado', 'Not provided')
              : value.toString(),
        ),
      ],
    ),
  );

  Widget _section(
    IconData icon,
    String title,
    Color color,
    List<Widget> fields,
  ) => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 21),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          const Divider(height: 24),
          ...fields,
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final row = _row;
    final theme = Theme.of(context);
    final violet = theme.brightness == Brightness.light
        ? const Color(0xff6846ad)
        : const Color(0xffb19af0);
    final cyan = theme.colorScheme.primary;
    final date = DateTime.tryParse(row['fecha_recepcion'] as String)?.toLocal();
    final local = MaterialLocalizations.of(context);
    final dateText = date == null
        ? ''
        : '${local.formatShortDate(date)} · ${local.formatTimeOfDay(TimeOfDay.fromDateTime(date), alwaysUse24HourFormat: true)}';
    final symptoms = (row['sintomas'] as List)
        .cast<String>()
        .map(_symptom)
        .toList();
    return Scaffold(
      backgroundColor: v370UiColor(context, const Color(0xff11151d)),
      appBar: OrdenSocHeader(
        title: Text(tr('Detalle de consulta', 'Inquiry details')),
        headerActions: const [],
        showSectionMenu: false,
        onNotifications: () => Navigator.of(context).pop(),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: violet.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.language, color: violet, size: 27),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('Consulta web', 'Web inquiry'),
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: violet,
                      ),
                    ),
                    Text(
                      row['nombre'] as String,
                      style: theme.textTheme.titleLarge,
                    ),
                    Text(
                      tr(
                        'Consulta N.º ${row['server_id']}',
                        'Inquiry no. ${row['server_id']}',
                      ),
                      style: theme.textTheme.bodySmall,
                    ),
                    if (dateText.isNotEmpty)
                      Text(dateText, style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _section(Icons.smartphone, tr('Equipo', 'Device'), cyan, [
            _field(tr('Marca', 'Brand'), row['marca']),
            _field(
              tr('Modelo', 'Model'),
              row['modelo_desconocido'] == true
                  ? tr('Modelo desconocido', 'Unknown model')
                  : row['modelo'],
            ),
          ]),
          const SizedBox(height: 8),
          _section(Icons.build_outlined, tr('Problema', 'Issue'), cyan, [
            Text(tr('Síntomas', 'Symptoms'), style: theme.textTheme.bodySmall),
            const SizedBox(height: 5),
            if (symptoms.isEmpty) Text(tr('No informados', 'Not provided')),
            for (final symptom in symptoms)
              Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.circle, size: 7, color: cyan),
                    const SizedBox(width: 8),
                    Expanded(child: Text(symptom)),
                  ],
                ),
              ),
            const Divider(height: 22),
            _field(
              tr('Descripción original', 'Original description'),
              row['descripcion'],
            ),
          ]),
          const SizedBox(height: 8),
          _section(
            Icons.person_outline,
            tr('Datos de contacto', 'Contact details'),
            cyan,
            [
              _field(tr('Nombre', 'Name'), row['nombre']),
              _field(
                tr('Teléfono o WhatsApp', 'Phone or WhatsApp'),
                row['telefono'],
              ),
              _field(tr('Correo electrónico', 'Email'), row['correo']),
              if (widget.editContact != null)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: _actionBusy || _customerBusy || _busy
                        ? null
                        : _edit,
                    icon: Icon(Icons.edit_outlined, color: cyan),
                    label: Text(tr('Editar datos', 'Edit details')),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _customerBusy || _actionBusy || _busy
                ? null
                : () => unawaited(_customerAction()),
            icon: Icon(
              _customerId == null
                  ? Icons.person_add_outlined
                  : Icons.person_outline,
            ),
            label: Text(tr('Convertir consulta web', 'Convert web inquiry')),
          ),
          if (_customerId != null)
            TextButton(
              onPressed: _customerBusy || _actionBusy || _busy
                  ? null
                  : () async {
                      setState(() => _customerBusy = true);
                      try {
                        final opened = await openWorkshopWebCustomer(
                          context,
                          _customerId!,
                        );
                        if (!opened && context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                tr(
                                  'La ficha ya no está disponible.',
                                  'Customer record is no longer available.',
                                ),
                              ),
                            ),
                          );
                        }
                      } catch (_) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                tr(
                                  'No se pudo abrir la ficha.',
                                  'Could not open customer record.',
                                ),
                              ),
                            ),
                          );
                        }
                      } finally {
                        if (mounted) setState(() => _customerBusy = false);
                      }
                    },
              child: Text(
                tr('Ver cliente registrado', 'View registered customer'),
              ),
            ),
          const SizedBox(height: 8),
          Text(
            tr(
              'Registrá cliente y equipo o prepará la orden. Confirmá el ingreso físico para crearla.',
              'Register customer and device or prepare an order. Confirm physical intake to create it.',
            ),
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (_busy)
                const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                Icon(
                  _read
                      ? Icons.check_circle_outline
                      : Icons.mark_email_unread_outlined,
                  color: _read ? cyan : violet,
                ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  _busy
                      ? tr('Guardando estado…', 'Saving status…')
                      : _read
                      ? tr('Consulta leída', 'Read inquiry')
                      : tr('Consulta sin leer', 'Unread inquiry'),
                ),
              ),
            ],
          ),
          if (_failed)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                tr(
                  'No se pudo guardar el estado. Reintentá.',
                  'Could not save status. Try again.',
                ),
                textAlign: TextAlign.center,
              ),
            ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _busy || _actionBusy || _customerBusy
                ? null
                : () => unawaited(_setRead(!_read)),
            icon: Icon(
              _read
                  ? Icons.mark_email_unread_outlined
                  : Icons.mark_email_read_outlined,
            ),
            label: Text(
              _read
                  ? tr('Marcar como no leída', 'Mark as unread')
                  : tr('Marcar como leída', 'Mark as read'),
            ),
          ),
          if (widget.deleteInquiry != null)
            Align(
              alignment: Alignment.centerRight,
              child: IconButton(
                tooltip: tr('Eliminar consulta', 'Delete inquiry'),
                color: theme.colorScheme.error,
                onPressed: _busy || _customerBusy || _actionBusy
                    ? null
                    : _delete,
                icon: const Icon(Icons.delete_outline),
              ),
            ),
        ],
      ),
    );
  }
}

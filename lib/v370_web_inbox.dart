import 'dart:async';

import 'package:flutter/material.dart';

import 'v370_web_sync.dart';
import 'v370_web_inquiry_actions.dart';
import 'v370_web_inquiry_detail.dart';
import 'workshop_sample.dart';

Future<List<Map<String, Object?>>> _readLocalInquiries() async =>
    (await openWorkshopWebInquiryStore()).list();

/// The inbox is a view of the local cache. Opening it does not
/// acknowledge inquiries. Remote errors never hide cached records.
class V370WebInbox extends StatefulWidget {
  const V370WebInbox({
    super.key,
    required this.english,
    this.load,
    this.changes,
    this.refreshRemote,
    this.setRead,
    this.deleteInquiry,
    this.editContact,
  });

  final bool english;
  final Future<List<Map<String, Object?>>> Function()? load;
  final Listenable? changes;
  final Future<void> Function()? refreshRemote;
  final Future<void> Function(int id, bool read)? setRead;
  final Future<void> Function(int id)? deleteInquiry;
  final InquiryContactEdit? editContact;

  @override
  State<V370WebInbox> createState() => _V370WebInboxState();
}

class _V370WebInboxState extends State<V370WebInbox> {
  List<Map<String, Object?>> _rows = const [];
  bool _loading = true;
  bool _failed = false;
  bool _refreshing = false;
  bool _onlyUnread = false;
  int _generation = 0;

  Listenable get _changes => widget.changes ?? V370WebSync.instance;
  String tr(String es, String en) => widget.english ? en : es;

  @override
  void initState() {
    super.initState();
    _changes.addListener(_changed);
    unawaited(_reload());
  }

  @override
  void didUpdateWidget(covariant V370WebInbox oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.changes != widget.changes) {
      (oldWidget.changes ?? V370WebSync.instance).removeListener(_changed);
      _changes.addListener(_changed);
    }
    if (oldWidget.load != widget.load) {
      unawaited(_reload());
    }
  }

  void _changed() => unawaited(_reload());

  Future<void> _reload() async {
    final generation = ++_generation;
    try {
      final records = await (widget.load ?? _readLocalInquiries)();
      if (!mounted || generation != _generation) return;
      setState(() {
        _rows = records;
        _failed = false;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _failed = true;
        _loading = false;
      });
    }
  }

  Future<void> _refresh() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    try {
      await (widget.refreshRemote ?? V370WebSync.instance.refresh)();
    } catch (_) {
      // Local inquiries remain available independently of the network.
    } finally {
      if (mounted) {
        await _reload();
        if (mounted) setState(() => _refreshing = false);
      }
    }
  }

  bool _openingDetail = false;
  bool _deleting = false;

  Future<void> _delete(Map<String, Object?> row) async {
    if (_deleting || _openingDetail) return;
    setState(() => _deleting = true);
    try {
      if (!await confirmWebInquiryDelete(context, widget.english) || !mounted) {
        return;
      }
      await (widget.deleteInquiry ?? V370WebSync.instance.deleteInquiry)(
        row['server_id'] as int,
      );
      if (mounted) await _reload();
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
      if (mounted) setState(() => _deleting = false);
    }
  }

  Future<void> _openDetail(Map<String, Object?> row) async {
    if (_openingDetail || _deleting) return;
    _openingDetail = true;
    try {
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => V370WebInquiryDetail(
            row: row,
            english: widget.english,
            setRead: widget.setRead ?? V370WebSync.instance.setReadState,
            deleteInquiry:
                widget.deleteInquiry ?? V370WebSync.instance.deleteInquiry,
            editContact:
                widget.editContact ?? V370WebSync.instance.editInquiryContact,
          ),
        ),
      );
    } finally {
      _openingDetail = false;
      if (mounted) await _reload();
    }
  }

  @override
  void dispose() {
    _generation++;
    _changes.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final unread = _rows.where((r) => r['leida_en'] == null).length;
    final visible = _onlyUnread
        ? _rows.where((r) => r['leida_en'] == null).toList()
        : _rows;
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        padding: const EdgeInsets.all(16),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          Card(
            child: ListTile(
              leading: Icon(
                Icons.language,
                color: Theme.of(context).colorScheme.primary,
              ),
              title: Text(tr('Consultas web', 'Web inquiries')),
              subtitle: Text(tr('$unread sin leer', '$unread unread')),
              trailing: IconButton(
                tooltip: tr('Sincronizar ahora', 'Sync now'),
                onPressed: _refreshing ? null : _refresh,
                icon: _refreshing
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: Text(tr('Todas', 'All')),
                selected: !_onlyUnread,
                onSelected: (_) => setState(() => _onlyUnread = false),
              ),
              ChoiceChip(
                label: Text(tr('No leídas', 'Unread')),
                selected: _onlyUnread,
                onSelected: (_) => setState(() => _onlyUnread = true),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_loading)
            const Center(child: CircularProgressIndicator())
          else if (_failed)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                tr(
                  'No se pudo actualizar la bandeja local. Reintentá.',
                  'Could not refresh the local inbox. Try again.',
                ),
              ),
            )
          else if (visible.isEmpty)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                _onlyUnread
                    ? tr('No hay consultas sin leer.', 'No unread inquiries.')
                    : tr(
                        'Todavía no hay consultas web.',
                        'No web inquiries yet.',
                      ),
                textAlign: TextAlign.center,
              ),
            ),
          for (final row in visible)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: V370WebInquiryCard(
                key: ValueKey(row['server_id']),
                row: row,
                english: widget.english,
                onTap: () => unawaited(_openDetail(row)),
                onDelete: _deleting ? null : () => unawaited(_delete(row)),
              ),
            ),
        ],
      ),
    );
  }
}

class V370WebInquiryCard extends StatelessWidget {
  const V370WebInquiryCard({
    super.key,
    required this.row,
    required this.english,
    this.onTap,
    this.onDelete,
  });

  final Map<String, Object?> row;
  final bool english;
  final VoidCallback? onTap;
  final VoidCallback? onDelete;

  String tr(String es, String en) => english ? en : es;
  String _symptom(String s) => english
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

  @override
  Widget build(BuildContext context) {
    final unread = row['leida_en'] == null;
    final theme = Theme.of(context);
    final violet = theme.brightness == Brightness.light
        ? const Color(0xff6846ad)
        : const Color(0xffb19af0);
    final model = row['modelo_desconocido'] == true
        ? tr('Modelo desconocido', 'Unknown model')
        : (row['modelo'] as String? ?? '').trim();
    final device = [
      row['marca'] as String,
      if (model.isNotEmpty) model,
    ].join(' · ');
    final symptoms = (row['sintomas'] as List)
        .cast<String>()
        .map(_symptom)
        .join(' · ');
    final description = row['descripcion'] as String?;
    final date = DateTime.tryParse(row['fecha_recepcion'] as String)?.toLocal();
    final localizations = MaterialLocalizations.of(context);
    final dateText = date == null
        ? ''
        : '${localizations.formatShortDate(date)} · ${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(date), alwaysUse24HourFormat: true)}';
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: violet.withValues(alpha: .12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(Icons.language, color: violet, size: 24),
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
                        const SizedBox(height: 3),
                        Text(
                          row['nombre'] as String,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium,
                        ),
                        if (dateText.isNotEmpty)
                          Text(dateText, style: theme.textTheme.bodySmall),
                      ],
                    ),
                  ),
                  if (unread)
                    SizedBox(
                      height: 48,
                      width: 20,
                      child: Center(
                        child: Semantics(
                          key: const ValueKey('v370-web-unread-dot'),
                          container: true,
                          label: tr('Sin leer', 'Unread'),
                          child: Container(
                            width: 9,
                            height: 9,
                            decoration: BoxDecoration(
                              color: violet,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (onDelete != null)
                    IconButton(
                      tooltip: tr('Eliminar consulta', 'Delete inquiry'),
                      onPressed: onDelete,
                      color: theme.colorScheme.error,
                      iconSize: 22,
                      constraints: const BoxConstraints.tightFor(
                        width: 48,
                        height: 48,
                      ),
                      icon: const Icon(Icons.delete_outline),
                    ),
                ],
              ),
              const Divider(height: 18),
              Text(
                device,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall,
              ),
              if (symptoms.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(symptoms, maxLines: 3, overflow: TextOverflow.ellipsis),
              ],
              if (description != null && description.trim().isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

part of 'workshop_sample.dart';

/// Read fresh data from the same relations used by the order PDF.
class _OrderLabelButton extends StatefulWidget {
  const _OrderLabelButton({required this.code, this.compact = false, this.enabled = true});
  final String code;
  final bool compact;
  final bool enabled;

  @override
  State<_OrderLabelButton> createState() => _OrderLabelButtonState();
}

class _OrderLabelButtonState extends State<_OrderLabelButton> {
  bool _busy = false;

  Future<void> _openLabel() async {
    if (_busy || !widget.enabled) return;
    final english = Localizations.localeOf(context).languageCode == 'en';
    setState(() => _busy = true);
    try {
      final db = await _openWorkshop();
      final rows = await db.rawQuery('''
        SELECT o.code, o.issue, o.received_at,
               d.brand, d.model, d.color AS device_color,
               c.name AS customer, c.phone AS customer_phone
        FROM work_orders o
        JOIN devices d ON d.id = o.device_id
        JOIN customers c ON c.id = d.customer_id
        WHERE o.code = ?
      ''', [widget.code]);
      if (rows.length != 1) throw StateError('Order unavailable');
      final row = rows.single;
      final received = row['received_at'] as int?;
      final bytes = await V370OrderLabel.build(
        code: row['code'] as String,
        brand: row['brand'], model: row['model'], color: row['device_color'],
        customer: row['customer'], phone: row['customer_phone'], issue: row['issue'],
        receivedAt: received == null ? null : DateTime.fromMillisecondsSinceEpoch(received),
        english: english,
      );
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context, isScrollControlled: true, useSafeArea: true,
        showDragHandle: true,
        builder: (_) => _OrderLabelPreview(code: widget.code, bytes: bytes),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: V370Text('No se pudo generar la etiqueta.'),
        ));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => widget.compact
    ? IconButton(
        tooltip: v370Tr(context, 'Etiqueta de orden'),
        onPressed: _busy || !widget.enabled ? null : _openLabel,
        icon: _busy
            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
            : Icon(Icons.local_offer_outlined, color: v370UiColor(context, const Color(0xFFC69AFF))),
      )
    : OutlinedButton.icon(
    onPressed: _busy || !widget.enabled ? null : _openLabel,
    icon: Icon(Icons.local_offer_outlined,
      color: v370UiColor(context, const Color(0xFFC69AFF))),
    label: V370Text(_busy ? 'Generando etiqueta…' : 'Etiqueta de orden'),
  );
}

class _OrderLabelPreview extends StatefulWidget {
  const _OrderLabelPreview({required this.code, required this.bytes});
  final String code;
  final Uint8List bytes;
  @override
  State<_OrderLabelPreview> createState() => _OrderLabelPreviewState();
}

class _OrderLabelPreviewState extends State<_OrderLabelPreview> {
  bool _busy = false;
  late final Future<Uint8List> _image = _render();

  Future<Uint8List> _render() async {
    final page = await Printing.raster(widget.bytes, pages: [0], dpi: 240).first;
    return page.toPng();
  }

  Future<void> _perform(Future<void> Function() action, String error) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: V370Text(error)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _share() => _perform(() async {
    await Printing.sharePdf(bytes: widget.bytes, filename: 'etiqueta-${widget.code}.pdf');
  }, 'No se pudo compartir la etiqueta.');

  Future<void> _print() => _perform(() async {
    await Printing.layoutPdf(
      name: 'etiqueta-${widget.code}.pdf',
      format: V370OrderLabel.pageFormat,
      dynamicLayout: false,
      onLayout: (_) async => widget.bytes,
    );
  }, 'No se pudo imprimir la etiqueta.');

  Future<void> _save() => _perform(() async {
    final saved = await _backupFile.invokeMethod<bool>('saveLabel', {
      'bytes': widget.bytes,
      'code': widget.code,
    });
    if (mounted && saved == true) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: V370Text('Etiqueta guardada.'),
      ));
    }
  }, 'No se pudo guardar la etiqueta.');

  @override
  Widget build(BuildContext context) {
    return SafeArea(top: false, child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Icon(Icons.local_offer_outlined, color: v370UiColor(context, const Color(0xFFC69AFF))),
            const SizedBox(width: 10),
            Expanded(child: V370Text('Etiqueta de orden', style: Theme.of(context).textTheme.titleLarge)),
            IconButton(tooltip: v370Tr(context, 'Cerrar'), onPressed: _busy ? null : () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close)),
          ]),
          Text('${widget.code} · 50 × 30 mm', style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 12),
          Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 460),
            child: AspectRatio(aspectRatio: 5 / 3, child: FutureBuilder<Uint8List>(
              future: _image,
              builder: (context, snapshot) {
                if (snapshot.hasError) return const Center(child: V370Text('Vista previa no disponible.'));
                if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
                return ColoredBox(color: Colors.white, child: Image.memory(snapshot.data!, fit: BoxFit.contain));
              },
            )),
          )),
          const SizedBox(height: 14),
          FilledButton.icon(onPressed: _busy ? null : _print,
            icon: const Icon(Icons.print_outlined), label: const V370Text('Imprimir etiqueta')),
          const SizedBox(height: 8),
          OutlinedButton.icon(onPressed: _busy ? null : _save,
            icon: const Icon(Icons.save_alt), label: const V370Text('Guardar PDF')),
          OutlinedButton.icon(onPressed: _busy ? null : _share,
            icon: const Icon(Icons.share_outlined), label: const V370Text('Compartir etiqueta PDF')),
          if (_busy) const LinearProgressIndicator(),
          const SizedBox(height: 4),
          const V370Text('Uso interno del taller', textAlign: TextAlign.center),
        ],
      ),
    ));
  }
}

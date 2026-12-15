import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'v370_public_tracking.dart';
import 'v370_tracking_short_code.dart';

/// A code is not evidence of successful web publication.
class V370PublicTrackingPanel extends StatefulWidget {
  const V370PublicTrackingPanel({
    super.key,
    required this.loadCode,
    this.loadShortCode,
    this.copyCode,
    this.openDraft,
  });

  final Future<String?> Function() loadCode;
  final Future<String?> Function(String)? loadShortCode;
  final Future<void> Function(String)? copyCode;
  final Future<bool> Function(Uri)? openDraft;

  @override
  State<V370PublicTrackingPanel> createState() =>
      _V370PublicTrackingPanelState();
}

class _V370PublicTrackingPanelState extends State<V370PublicTrackingPanel> {
  late Future<String?> _code = widget.loadCode();
  bool _busy = false;
  Future<String?>? _short;

  Future<String?> _loadShort(String code) async {
    final value = await widget.loadShortCode?.call(code);
    return value != null && V370TrackingShortCode.valid(value) ? value : null;
  }

  String _shortError(Object? error) {
    if (error is V370ShortCodeException) {
      if (error.kind == 'authorization' || error.status == 401) {
        return _tr(
          context,
          'Revisá la clave de publicación.',
          'Check the publication key.',
        );
      }
      if (error.status == 404) {
        return _tr(
          context,
          'Orden aún no publicada o seguimiento retirado.',
          'Order not published or tracking revoked.',
        );
      }
      if (error.status != null) {
        return _tr(
          context,
          'Servidor: HTTP ${error.status}.',
          'Server: HTTP ${error.status}.',
        );
      }
    }
    return _tr(
      context,
      'Código no disponible. Comprobá la conexión y la publicación.',
      'Code unavailable. Check connection and publication.',
    );
  }

  String _tr(BuildContext context, String es, String en) =>
      Localizations.localeOf(context).languageCode == 'en' ? en : es;

  void _notice(String es, String en) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(_tr(context, es, en))));
  }

  Future<void> _copy(String code) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (widget.copyCode != null) {
        await widget.copyCode!(code);
      } else {
        await Clipboard.setData(ClipboardData(text: code));
      }
      _notice('Código copiado.', 'Code copied.');
    } catch (_) {
      _notice('No se pudo copiar el código.', 'Could not copy the code.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _share(String code) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final message = _tr(
        context,
        'v370 — Código de seguimiento: $code\nConsultá el estado en https://v370.pages.dev/ cuando esté publicado.',
        'v370 — Tracking code: $code\nCheck the status at https://v370.pages.dev/ once published.',
      );
      final accepted = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(_tr(dialogContext, 'Compartir código', 'Share code')),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(_tr(dialogContext, 'Cancelar', 'Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(
                _tr(dialogContext, 'Abrir WhatsApp', 'Open WhatsApp'),
              ),
            ),
          ],
        ),
      );
      if (!mounted || accepted != true) return;
      final uri = Uri.https('wa.me', '/', {'text': message});
      final opened = widget.openDraft != null
          ? await widget.openDraft!(uri)
          : await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened) {
        _notice(
          'No se pudo abrir WhatsApp. Podés copiar el código.',
          'Could not open WhatsApp. You can copy the code.',
        );
      }
    } catch (_) {
      _notice(
        'No se pudo abrir WhatsApp. Podés copiar el código.',
        'Could not open WhatsApp. You can copy the code.',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: _code,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Padding(
            padding: EdgeInsets.all(12),
            child: LinearProgressIndicator(),
          );
        }
        final code = snapshot.data;
        if (snapshot.hasError ||
            code == null ||
            !V370PublicTracking.validCode(code)) {
          return Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _tr(context, 'Código no disponible.', 'Code unavailable.'),
                ),
                TextButton(
                  onPressed: () {
                    final nextCode = widget.loadCode();
                    setState(() {
                      _code = nextCode;
                      _short = null;
                    });
                  },
                  child: Text(_tr(context, 'Reintentar', 'Retry')),
                ),
              ],
            ),
          );
        }
        _short ??= _loadShort(code);
        return FutureBuilder<String?>(
          future: _short,
          builder: (context, shortSnapshot) {
            if (shortSnapshot.connectionState != ConnectionState.done) {
              return const Padding(
                padding: EdgeInsets.all(12),
                child: LinearProgressIndicator(),
              );
            }
            final alias = shortSnapshot.data;
            if (alias == null || shortSnapshot.hasError) {
              return Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_shortError(shortSnapshot.error)),
                    TextButton(
                      onPressed: () => setState(() {
                        _short = _loadShort(code);
                      }),
                      child: Text(_tr(context, 'Reintentar', 'Retry')),
                    ),
                  ],
                ),
              );
            }
            return Padding(
              padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _tr(
                      context,
                      'Código de seguimiento del cliente',
                      'Customer tracking code',
                    ),
                  ),
                  Text(
                    alias,
                    key: const ValueKey('public_tracking_short_code'),
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 3,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      TextButton.icon(
                        key: const ValueKey('public_tracking_copy'),
                        onPressed: _busy ? null : () => _copy(alias),
                        icon: const Icon(Icons.copy_outlined),
                        label: Text(_tr(context, 'Copiar', 'Copy')),
                      ),
                      TextButton.icon(
                        key: const ValueKey('public_tracking_share'),
                        onPressed: _busy ? null : () => _share(alias),
                        icon: const Icon(Icons.share_outlined),
                        label: Text(_tr(context, 'Compartir', 'Share')),
                      ),
                    ],
                  ),
                  Text(
                    _tr(
                      context,
                      'Consultá el estado en v370.pages.dev.',
                      'Check status at v370.pages.dev.',
                    ),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

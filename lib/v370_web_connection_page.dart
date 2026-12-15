import 'package:flutter/material.dart';

import 'orden_soc.dart';
import 'v370_icon_colors.dart';
import 'v370_web_connection.dart';
import 'v370_tracking_authorization_card.dart';
import 'v370_web_sync.dart';
import 'v370_web_sync_status.dart';
import 'velo_azul.dart' show v370UiColor;

class V370WebConnectionPage extends StatefulWidget {
  const V370WebConnectionPage({super.key});

  @override
  State<V370WebConnectionPage> createState() => _V370WebConnectionPageState();
}

class _V370WebConnectionPageState extends State<V370WebConnectionPage> {
  final _connection = V370WebConnection();
  final _input = TextEditingController();
  bool _busy = true;
  bool _configured = false;
  String? _messageEs;
  String? _messageEn;
  bool _success = false;

  String _tr(String es, String en) =>
      Localizations.localeOf(context).languageCode == 'en' ? en : es;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final token = await _connection.readToken();
      if (!mounted) return;
      setState(() => _configured = V370WebConnection.validToken(token ?? ''));
    } catch (_) {
      _message(
        'No se pudo leer el almacenamiento seguro.',
        'Could not read secure storage.',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(String es, String en, {bool success = false}) {
    if (!mounted) return;
    setState(() {
      _messageEs = es;
      _messageEn = en;
      _success = success;
    });
  }

  Future<void> _test({required bool replace}) async {
    if (_busy) return;
    setState(() => _busy = true);
    FocusScope.of(context).unfocus();
    try {
      final token = replace
          ? _input.text.trim()
          : await _connection.readToken();
      if (!mounted) return;
      final result = await _connection.probe(token ?? '');
      if (!mounted) return;
      switch (result) {
        case WebConnectionStatus.connected:
          if (replace) {
            await _connection.saveToken(token!);
            V370WebSync.instance.refresh();
            if (!mounted) return;
            _input.clear();
            setState(() => _configured = true);
          }
          _message(
            'Conexión verificada correctamente.',
            'Connection verified successfully.',
            success: true,
          );
        case WebConnectionStatus.invalidToken:
          _message(
            'Ingresá el token de 64 caracteres de la APK.',
            'Enter the 64-character app token.',
          );
        case WebConnectionStatus.unauthorized:
          _message(
            'Clave no autorizada. Revisá V370_APK_TOKEN.',
            'Unauthorized key. Check V370_APK_TOKEN.',
          );
        case WebConnectionStatus.unavailable:
          _message(
            'No se pudo conectar. Revisá Internet y volvé a intentar.',
            'Could not connect. Check Internet and retry.',
          );
      }
    } catch (_) {
      _message(
        'No se pudo completar la operación de almacenamiento seguro.',
        'Could not complete the secure storage operation.',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _connection.removeToken();
      V370WebSync.instance.refresh();
      if (!mounted) return;
      _input.clear();
      setState(() => _configured = false);
      _message(
        'Credencial eliminada de este dispositivo.',
        'Credential removed from this device.',
      );
    } catch (_) {
      _message(
        'No se pudo eliminar la credencial.',
        'Could not remove credential.',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _input.clear();
    _input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: v370UiColor(context, const Color(0xff11151d)),
      appBar: OrdenSocHeader(
        title: Text(_tr('Conexión web', 'Web connection')),
        headerActions: const [],
        showSectionMenu: false,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              leading: const V370Icon(Icons.language),
              title: const Text('v370.pages.dev'),
              subtitle: Text(
                _configured
                    ? _tr('Credencial guardada', 'Credential saved')
                    : _tr(
                        'Sin credencial configurada',
                        'No credential configured',
                      ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          const V370WebSyncStatus(),
          const SizedBox(height: 16),
          const V370TrackingAuthorizationCard(),
          const SizedBox(height: 16),
          Text(
            _tr(
              'Usá V370_APK_TOKEN. No uses la clave de Turnstile.',
              'Use V370_APK_TOKEN, not the Turnstile key.',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _input,
            enabled: !_busy,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              border: const OutlineInputBorder(),
              labelText: _tr('Clave privada APK', 'Private app token'),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _busy ? null : () => _test(replace: true),
            icon: const Icon(Icons.lock_outline),
            label: Text(_tr('Verificar y guardar', 'Verify and save')),
          ),
          if (_configured) ...[
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _test(replace: false),
              icon: const Icon(Icons.sync),
              label: Text(_tr('Probar conexión', 'Test connection')),
            ),
            TextButton(
              onPressed: _busy ? null : _remove,
              child: Text(
                _tr(
                  'Quitar credencial de este dispositivo',
                  'Remove credential from this device',
                ),
              ),
            ),
          ],
          if (_busy) const LinearProgressIndicator(),
          if (_messageEs != null)
            ListTile(
              leading: Icon(
                _success ? Icons.check_circle_outline : Icons.info_outline,
              ),
              title: Text(_tr(_messageEs!, _messageEn!)),
            ),
          const SizedBox(height: 12),
          Text(
            _tr(
              'La credencial permite sincronizar las consultas web en este dispositivo.',
              'The credential enables web inquiry synchronization on this device.',
            ),
          ),
        ],
      ),
    );
  }
}

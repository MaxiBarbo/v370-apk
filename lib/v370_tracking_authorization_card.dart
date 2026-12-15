import 'package:flutter/material.dart';

import 'v370_public_tracking_sync.dart';
import 'v370_tracking_profile.dart';
import 'v370_tracking_authorization.dart';

class V370TrackingAuthorizationCard extends StatefulWidget {
  const V370TrackingAuthorizationCard({super.key});

  @override
  State<V370TrackingAuthorizationCard> createState() =>
      _V370TrackingAuthorizationCardState();
}

class _V370TrackingAuthorizationCardState
    extends State<V370TrackingAuthorizationCard> {
  final _authorization = V370TrackingAuthorization();
  final _input = TextEditingController();
  bool _busy = true;
  bool _configured = false;
  String? _message;

  bool get _publicationEnabled => V370PublicTrackingSync.publicationEnabled;

  String _tr(String es, String en) =>
      Localizations.localeOf(context).languageCode == 'en' ? en : es;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final token = await _authorization.readToken();
      if (mounted) {
        setState(() => _configured = token != null);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _message = _tr(
            'No se pudo leer la clave.',
            'Could not read credential.',
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _save() async {
    if (_busy) {
      return;
    }
    final value = _input.text.trim();
    if (!V370TrackingAuthorization.validToken(value)) {
      setState(
        () => _message = _tr(
          'Ingresá una clave de publicación de 64 caracteres hexadecimales en minúsculas.',
          'Enter a 64-character lowercase hexadecimal publication key.',
        ),
      );
      return;
    }
    setState(() => _busy = true);
    FocusScope.of(context).unfocus();
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(_tr('Dispositivo operativo', 'Operational device')),
          content: Text(
            _tr(
              'Al guardar esta clave se habilita la publicación automática de todas las órdenes locales elegibles. Usala solo en el teléfono del taller, sin órdenes de prueba.',
              'Saving this key enables automatic publication of all eligible local orders. Use only on the workshop phone, without test orders.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(_tr('Cancelar', 'Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(_tr('Guardar clave', 'Save key')),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true) {
        return;
      }
      await _authorization.saveToken(value);
      if (mounted) {
        _input.clear();
        setState(() {
          _configured = true;
          _message = _tr(
            'Clave guardada localmente. No se verificó con el servidor.',
            'Key saved locally. Not verified with the server.',
          );
        });
      }
    } on FormatException {
      if (mounted) {
        setState(
          () => _message = _tr(
            'Usá una clave distinta de la de consultas web.',
            'Use a different key from the web inquiry credential.',
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _message = _tr(
            'No se pudo guardar la clave.',
            'Could not save credential.',
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _remove() async {
    if (_busy) {
      return;
    }
    setState(() => _busy = true);
    try {
      await _authorization.removeToken();
      if (mounted) {
        _input.clear();
        setState(() {
          _configured = false;
          _message = _tr(
            'Clave de publicación retirada de este dispositivo.',
            'Publication key removed from this device.',
          );
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _message = _tr(
            'No se pudo retirar la clave.',
            'Could not remove credential.',
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _checkPublication() async {
    if (_busy) {
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final result = await V370PublicTrackingSync.instance
          .checkPublicationNow();
      if (!mounted) {
        return;
      }
      final message = switch (result) {
        null => _tr(
          'Publicación ocupada o aplicación no activa. Reintentá.',
          'Publisher busy or app inactive. Retry.',
        ),
        TrackingSyncResult.disabled => _tr(
          'Publicación deshabilitada.',
          'Publication disabled.',
        ),
        TrackingSyncResult.paused => _tr(
          'Publicación pausada. Reintentá con la APK abierta.',
          'Publication paused. Retry with the app open.',
        ),
        TrackingSyncResult.notConfigured => _tr(
          'Falta una clave de publicación válida en esta instalación.',
          'A valid publication key is missing on this installation.',
        ),
        TrackingSyncResult.unauthorized => _tr(
          'Cloudflare rechazó la clave de publicación (HTTP 401).',
          'Cloudflare rejected the publication key (HTTP 401).',
        ),
        TrackingSyncResult.unavailable => _tr(
          'No se pudo completar la publicación: conexión, respuesta o almacenamiento local. Reintentá.',
          'Publication could not complete: connection, response or local storage. Retry.',
        ),
        TrackingSyncResult.conflict => _tr(
          'Conflicto de revisión con el servidor. No se fuerza la actualización.',
          'Server revision conflict. No forced update.',
        ),
        TrackingSyncResult.idle => _tr(
          'No hay publicaciones elegibles pendientes. Esto no confirma que el código exista en la web.',
          'No eligible pending publications. This does not confirm that the code exists on the web.',
        ),
        TrackingSyncResult.ready => _tr(
          'Cloudflare confirmó las publicaciones enviadas.',
          'Cloudflare acknowledged the submitted publications.',
        ),
      };
      if (result == null) {
        setState(() => _message = message);
        return;
      }
      final sync = V370PublicTrackingSync.instance;
      final profileResult = sync.lastProfileResult;
      final details = switch (profileResult) {
        ProfileSyncResult.disabled => _tr(
          'Envío de datos no habilitado en este ciclo.',
          'Order data not enabled in this cycle.',
        ),
        ProfileSyncResult.paused => _tr(
          'Envío de datos pausado.',
          'Order data publication paused.',
        ),
        ProfileSyncResult.notConfigured => _tr(
          'Falta clave de publicación.',
          'Publication key missing.',
        ),
        ProfileSyncResult.idle => _tr(
          'Sin envíos de datos elegibles pendientes.',
          'No eligible order data pending.',
        ),
        ProfileSyncResult.ready => _tr(
          'Cloudflare confirmó los datos enviados.',
          'Cloudflare acknowledged the submitted order data.',
        ),
        ProfileSyncResult.unauthorized => _tr(
          'Cloudflare rechazó los datos (401).',
          'Cloudflare rejected order data (401).',
        ),
        ProfileSyncResult.unavailable => _tr(
          'No se pudieron enviar los datos.',
          'Could not submit order data.',
        ),
        ProfileSyncResult.conflict => _tr(
          'Conflicto de revisión; no se fuerza el envío.',
          'Revision conflict; publication not forced.',
        ),
      };
      String counts;
      try {
        final n = await sync.orderDataSummary();
        counts = _tr(
          'Confirmadas localmente: ${n.confirmed}; pendientes: ${n.pending}; sin datos válidos: ${n.missing}; bloqueadas: ${n.blocked}.',
          'Locally acknowledged: ${n.confirmed}; pending: ${n.pending}; without valid data: ${n.missing}; blocked: ${n.blocked}.',
        );
      } catch (_) {
        counts = _tr(
          'No se pudo leer el resumen local.',
          'Could not read local summary.',
        );
      }
      if (!mounted) return;
      setState(
        () => _message =
            '$message\n${_tr('Datos de la orden', 'Order details')}: $details\n$counts',
      );
    } catch (_) {
      if (mounted) {
        setState(
          () => _message = _tr(
            'No se pudo comprobar la publicación.',
            'Could not check publication.',
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  void dispose() {
    _input.clear();
    _input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _tr('Publicación de seguimiento', 'Tracking publication'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Text(
            _configured
                ? _tr(
                    'Clave local guardada (sin verificar)',
                    'Local key saved (unverified)',
                  )
                : _tr('Sin autorización local', 'No local authorization'),
          ),
          Text(
            _publicationEnabled
                ? _tr(
                    'Publicación disponible: requiere una clave válida y conexión.',
                    'Publication available: requires a valid key and connection.',
                  )
                : _tr(
                    'Publicación real deshabilitada.',
                    'Live publication disabled.',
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
              labelText: _tr(
                'Clave privada de publicación',
                'Private publication key',
              ),
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: _busy ? null : _save,
            child: Text(
              _tr('Guardar clave de publicación', 'Save publication key'),
            ),
          ),
          TextButton(
            onPressed: _busy ? null : _remove,
            child: Text(
              _tr('Quitar clave de publicación', 'Remove publication key'),
            ),
          ),
          OutlinedButton.icon(
            onPressed: _busy ? null : _checkPublication,
            icon: const Icon(Icons.sync),
            label: Text(
              _tr('Comprobar publicación ahora', 'Check publication now'),
            ),
          ),
          if (_busy) const LinearProgressIndicator(),
          if (_message != null) Text(_message!),
          Text(
            _tr(
              'No compartas esta clave. Guardala solo en el teléfono operativo cuando se habilite el servicio.',
              'Do not share this key. Save it only on the operational phone when the service is enabled.',
            ),
          ),
        ],
      ),
    ),
  );
}

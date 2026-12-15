import 'package:flutter/material.dart';

import 'v370_web_sync.dart';

class V370WebSyncStatus extends StatelessWidget {
  const V370WebSyncStatus({super.key});

  @override
  Widget build(BuildContext context) {
    final sync = V370WebSync.instance;
    final en = Localizations.localeOf(context).languageCode == 'en';
    String tr(String es, String english) => en ? english : es;
    return ListenableBuilder(
      listenable: sync,
      builder: (context, _) {
        final s = sync.snapshot;
        final status = switch (s.status) {
          WebSyncStatus.idle => tr('Pendiente', 'Pending'),
          WebSyncStatus.syncing => tr('Sincronizando…', 'Syncing…'),
          WebSyncStatus.ready =>
            s.hasMore
                ? tr(
                    'Sincronización parcial; continuará automáticamente.',
                    'Partial sync; will continue automatically.',
                  )
                : tr('Sincronización correcta', 'Sync successful'),
          WebSyncStatus.notConfigured => tr('Sin credencial', 'No credential'),
          WebSyncStatus.unauthorized => tr(
            'Clave no autorizada',
            'Unauthorized token',
          ),
          WebSyncStatus.unavailable => tr(
            'Sin conexión o servicio no disponible. Reintento automático.',
            'Offline or service unavailable. Automatic retry.',
          ),
          WebSyncStatus.paused => tr('En pausa', 'Paused'),
        };
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('Sincronización de consultas', 'Inquiry synchronization'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Text(status),
                const SizedBox(height: 8),
                Text(
                  '${tr('Consultas sin leer', 'Unread inquiries')}: ${s.unread}',
                ),
                Text('${tr('Último ID local', 'Last local ID')}: ${s.cursor}'),
                if (s.lastSuccess != null)
                  Text(
                    '${tr('Última sincronización', 'Last sync')}: ${MaterialLocalizations.of(context).formatShortDate(s.lastSuccess!.toLocal())} ${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(s.lastSuccess!.toLocal()))}',
                  ),
                const SizedBox(height: 8),
                if (s.status == WebSyncStatus.syncing)
                  const LinearProgressIndicator(),
                OutlinedButton.icon(
                  onPressed: s.status == WebSyncStatus.syncing
                      ? null
                      : () => sync.refresh(),
                  icon: const Icon(Icons.sync),
                  label: Text(tr('Sincronizar ahora', 'Sync now')),
                ),
                Text(
                  tr(
                    'Automática cada 60 segundos con la APK abierta.',
                    'Automatic every 60 seconds while the app is open.',
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

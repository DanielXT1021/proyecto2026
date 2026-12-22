import 'package:flutter/material.dart';

import '../../core/offline/offline_sync_service.dart';

/// Banner reactivo que informa con total claridad al usuario cuando está
/// trabajando sin conexión y cuántos datos se enviarán al recuperar la señal.
class OfflineStatusBanner extends StatelessWidget {
  const OfflineStatusBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final sync = OfflineSyncService.instance;

    return ListenableBuilder(
      listenable: sync,
      builder: (context, _) {
        if (sync.isOnline &&
            sync.pendingCount == 0 &&
            sync.lastSyncBannerMessage == null) {
          return const SizedBox.shrink();
        }

        if (sync.lastSyncBannerMessage != null && sync.isOnline) {
          return Container(
            width: double.infinity,
            color: const Color(0xFF1B5E20),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              children: [
                const Icon(
                  Icons.cloud_done_rounded,
                  color: Colors.white,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    sync.lastSyncBannerMessage!,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                GestureDetector(
                  onTap: sync.clearBannerMessage,
                  child: const Icon(Icons.close, color: Colors.white, size: 16),
                ),
              ],
            ),
          );
        }

        final isOffline = !sync.isOnline;
        final bg = isOffline
            ? const Color(0xFFE65100)
            : const Color(0xFF00695C);

        final text = isOffline
            ? (sync.pendingCount > 0
                  ? 'Sin conexión · Puedes seguir tomando datos (${sync.pendingCount} en cola se enviarán al conectar).'
                  : 'Sin conexión · Modo captura activo. Los datos se enviarán cuando tengas conexión.')
            : (sync.isSyncing
                  ? 'Sincronizando ${sync.pendingCount} registro(s) pendientes con el servidor...'
                  : '${sync.pendingCount} registro(s) listos para enviar al servidor.');

        return Container(
          width: double.infinity,
          color: bg,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            children: [
              Icon(
                isOffline
                    ? Icons.wifi_off_rounded
                    : Icons.cloud_upload_outlined,
                color: Colors.white,
                size: 17,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  text,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (!isOffline && !sync.isSyncing && sync.pendingCount > 0)
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(0, 28),
                  ),
                  onPressed: () => sync.syncPendingOperations(),
                  child: const Text(
                    'Enviar',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

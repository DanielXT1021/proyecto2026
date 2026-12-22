import 'package:flutter/material.dart';

import '../../../core/config/app_config.dart';
import '../../../core/config/app_settings_controller.dart';
import '../../../core/offline/offline_sync_service.dart';
import '../../widgets/brand_logo_widget.dart';

/// Pantalla de Ajustes limpia orientada 100% al usuario final.
/// No expone URLs, IPs, endpoints ni parámetros técnicos de infraestructura.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final settings = AppSettingsController.instance;
    final sync = OfflineSyncService.instance;

    return ListenableBuilder(
      listenable: Listenable.merge([settings, sync]),
      builder: (context, _) {
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Identidad de la app
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      const BrandLogoWidget(size: 46),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppConfig.appName,
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${AppConfig.appTagline}\nVersión ${AppConfig.appVersion}',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: cs.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // 2. Estado de sincronización (sin URLs ni detalles técnicos)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Icon(
                            sync.isOnline
                                ? Icons.cloud_done_rounded
                                : Icons.cloud_off_rounded,
                            color: sync.isOnline
                                ? const Color(0xFF2E7D32)
                                : const Color(0xFFE65100),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  sync.isOnline
                                      ? 'Conectado y al día'
                                      : 'Trabajando sin conexión',
                                  style: Theme.of(context).textTheme.titleSmall
                                      ?.copyWith(fontWeight: FontWeight.bold),
                                ),
                                Text(
                                  sync.pendingCount == 0
                                      ? 'Tus plantas y análisis están respaldados.'
                                      : 'Tienes ${sync.pendingCount} registro(s) guardados en tu teléfono.',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(color: cs.onSurfaceVariant),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      FilledButton.tonalIcon(
                        onPressed: sync.isSyncing
                            ? null
                            : () async {
                                final online = await sync.checkConnectionNow();
                                int count = 0;
                                if (online && sync.pendingCount > 0) {
                                  count = await sync.syncPendingOperations();
                                }
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      online
                                          ? (count > 0
                                                ? 'Se sincronizaron $count registro(s).'
                                                : 'Todo está actualizado.')
                                          : 'Sin conexión por ahora. Tus datos siguen seguros.',
                                    ),
                                  ),
                                );
                              },
                        icon: sync.isSyncing
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.sync_rounded, size: 18),
                        label: Text(
                          sync.isSyncing
                              ? 'Sincronizando...'
                              : 'Sincronizar ahora',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // 3. Preferencias de uso
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Preferencias',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 6),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Sincronización automática'),
                        subtitle: const Text(
                          'Respaldar cambios apenas haya señal',
                        ),
                        value: settings.autoSyncEnabled,
                        onChanged: (v) => settings.updateAutoSync(v),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Guía visual en cámara'),
                        subtitle: const Text(
                          'Ayuda de ángulo al fotografiar plantas',
                        ),
                        value: settings.smartCameraOverlay,
                        onChanged: (v) => settings.updateSmartCameraOverlay(v),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Tamaño de letra',
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(color: cs.onSurfaceVariant),
                      ),
                      const SizedBox(height: 8),
                      SegmentedButton<AppFontScale>(
                        segments: const [
                          ButtonSegment(
                            value: AppFontScale.small,
                            label: Text('Pequeña'),
                          ),
                          ButtonSegment(
                            value: AppFontScale.medium,
                            label: Text('Mediana'),
                          ),
                          ButtonSegment(
                            value: AppFontScale.large,
                            label: Text('Grande'),
                          ),
                        ],
                        selected: {settings.fontScale},
                        onSelectionChanged: (s) =>
                            settings.updateFontScale(s.first),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'Apariencia',
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(color: cs.onSurfaceVariant),
                      ),
                      const SizedBox(height: 8),
                      SegmentedButton<ThemeMode>(
                        segments: const [
                          ButtonSegment(
                            value: ThemeMode.system,
                            icon: Icon(Icons.brightness_auto, size: 16),
                            label: Text('Auto'),
                          ),
                          ButtonSegment(
                            value: ThemeMode.light,
                            icon: Icon(Icons.light_mode_outlined, size: 16),
                            label: Text('Claro'),
                          ),
                          ButtonSegment(
                            value: ThemeMode.dark,
                            icon: Icon(Icons.dark_mode_outlined, size: 16),
                            label: Text('Oscuro'),
                          ),
                        ],
                        selected: {settings.themeMode},
                        onSelectionChanged: (s) =>
                            settings.updateThemeMode(s.first),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

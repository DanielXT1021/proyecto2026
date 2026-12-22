import 'package:flutter/material.dart';

import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/plant_model.dart';

class PlantCardWidget extends StatelessWidget {
  final PlantSummary plant;
  final VoidCallback onTap;
  final VoidCallback? onQuickAnalyze;
  final VoidCallback? onDelete;

  const PlantCardWidget({
    super.key,
    required this.plant,
    required this.onTap,
    this.onQuickAnalyze,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final speciesLabel =
        AppConstants.speciesLabels[plant.species] ?? plant.species;
    final statusLabel = plant.latestHealthStatus != null
        ? AppConstants.healthStatusLabels[plant.latestHealthStatus!]
        : null;
    final healthColor = plant.latestHealthStatus != null
        ? AppTheme.healthColor(plant.latestHealthStatus!)
        : cs.outline;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
      child: Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 4, 16),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 56,
                  decoration: BoxDecoration(
                    color: healthColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(
                      color: healthColor.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Icon(
                    Icons.eco_rounded,
                    color: healthColor,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              plant.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                          ),
                          if (plant.isPendingSync) ...[
                            const SizedBox(width: 6),
                            Tooltip(
                              message:
                                  'Pendiente de envío cuando vuelva la conexión',
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(
                                    0xFFE65100,
                                  ).withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.cloud_upload_outlined,
                                      size: 12,
                                      color: Color(0xFFE65100),
                                    ),
                                    SizedBox(width: 3),
                                    Text(
                                      'En cola',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: Color(0xFFE65100),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        plant.location != null
                            ? '$speciesLabel · ${plant.location}'
                            : speciesLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: cs.onSurfaceVariant,
                            ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (plant.latestHealthScore == null)
                            Text('Sin evaluar',
                                style: TextStyle(
                                    color: cs.onSurfaceVariant, fontSize: 12)),
                          if (plant.latestHealthScore != null)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: healthColor.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: healthColor.withValues(alpha: 0.4),
                                ),
                              ),
                              child: Text(
                                '${plant.latestHealthScore!.toStringAsFixed(0)}% · ${statusLabel ?? ""}',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: healthColor,
                                ),
                              ),
                            ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.photo_library_outlined,
                                size: 13,
                                color: cs.outline,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                '${plant.imageCount}',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(color: cs.outline),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (onQuickAnalyze != null)
                      IconButton(
                        tooltip: 'Capturar con Cámara IA',
                        icon: Icon(
                          Icons.camera_enhance_outlined,
                          color: cs.primary,
                          size: 21,
                        ),
                        onPressed: onQuickAnalyze,
                      ),
                    if (onDelete != null)
                      PopupMenuButton<String>(
                        tooltip: 'Más opciones',
                        icon: Icon(Icons.more_vert_rounded,
                            color: cs.onSurfaceVariant, size: 20),
                        onSelected: (value) {
                          if (value == 'delete') onDelete?.call();
                        },
                        itemBuilder: (_) => [
                          PopupMenuItem(
                              value: 'delete',
                              child: Row(children: [
                                Icon(Icons.delete_outline,
                                    color: cs.error, size: 20),
                                const SizedBox(width: 12),
                                const Text('Eliminar planta'),
                              ]))
                        ],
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
}

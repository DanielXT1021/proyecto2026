import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/constants/app_constants.dart';
import '../../core/offline/offline_sync_service.dart';
import '../../core/theme/app_theme.dart';
import '../../data/models/analysis_model.dart';

class RecommendationCardWidget extends StatelessWidget {
  final WateringRecommendation recommendation;

  const RecommendationCardWidget({super.key, required this.recommendation});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final urgencyColor = AppTheme.urgencyColor(recommendation.urgency);
    final urgencyLabel =
        AppConstants.urgencyLabels[recommendation.urgency] ??
        recommendation.urgency;
    final dateFormatter = DateFormat('dd/MM/yyyy HH:mm');
    final sync = OfflineSyncService.instance;

    return ListenableBuilder(
      listenable: sync,
      builder: (context, _) {
        final isCompleted = sync.isRecommendationCompleted(recommendation.id);

        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.water_drop_rounded, color: cs.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Recomendación de Riego',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: urgencyColor.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: urgencyColor.withValues(alpha: 0.5),
                        ),
                      ),
                      child: Text(
                        urgencyLabel,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: urgencyColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _MetricChip(
                      icon: Icons.opacity,
                      label: '${recommendation.waterAmountMl} ml',
                      subtitle: 'Cantidad',
                      color: cs.primary,
                    ),
                    const SizedBox(width: 10),
                    _MetricChip(
                      icon: Icons.schedule,
                      label:
                          'c/${recommendation.frequencyDays.toStringAsFixed(1)} días',
                      subtitle: 'Frecuencia',
                      color: cs.secondary,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Icon(Icons.event, size: 16, color: cs.outline),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Próximo riego: ${dateFormatter.format(recommendation.nextWatering.toLocal())}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () => sync.toggleRecommendationCompleted(
                        recommendation.id,
                      ),
                      icon: Icon(
                        isCompleted
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_unchecked,
                        size: 18,
                      ),
                      label: Text(isCompleted ? 'Aplicado' : 'Marcar'),
                    ),
                  ],
                ),
                if (recommendation.actions.isNotEmpty) ...[
                  const Divider(),
                  const SizedBox(height: 6),
                  ...recommendation.actions.take(2).map(
                    (a) => Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('• ', style: TextStyle(fontSize: 14)),
                          Expanded(
                            child: Text(
                              a,
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                if (recommendation.careTips.isNotEmpty) ...[
                  Theme(
                    data: Theme.of(context).copyWith(
                      dividerColor: Colors.transparent,
                    ),
                    child: ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      childrenPadding: const EdgeInsets.only(bottom: 4),
                      title: Text(
                        'Consejos de cuidado (${recommendation.careTips.length})',
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: cs.primary,
                        ),
                      ),
                      children: recommendation.careTips
                          .map(
                            (tip) => Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Icon(
                                    Icons.tips_and_updates_outlined,
                                    size: 14,
                                    color: cs.primary,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      tip,
                                      style: Theme.of(
                                        context,
                                      ).textTheme.bodySmall,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _MetricChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final String subtitle;
  final Color color;

  const _MetricChip({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: color,
                      fontSize: 13,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 11,
                      color: color.withValues(alpha: 0.75),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

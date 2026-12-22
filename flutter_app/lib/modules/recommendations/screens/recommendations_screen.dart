import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/config/app_config.dart';
import '../../../core/offline/offline_sync_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/models/analysis_model.dart';

/// Módulo moderno de Recomendaciones de Riego y Cuidado para Trigo.
class RecommendationsScreen extends StatefulWidget {
  const RecommendationsScreen({super.key});

  @override
  State<RecommendationsScreen> createState() => _RecommendationsScreenState();
}

class _RecommendationsScreenState extends State<RecommendationsScreen> {
  String _filter = 'pending'; // all | urgent | pending | done

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dateFmt = DateFormat('dd/MM · HH:mm');

    return ListenableBuilder(
      listenable: OfflineSyncService.instance,
      builder: (context, _) {
        final allItems = OfflineSyncService.instance
            .getAllActivePlantAnalysesWithRecommendations();

        final urgentCount = allItems
            .where(
              (a) =>
                  !(a.recommendation?.isCompleted ?? false) &&
                  (a.recommendation?.urgency == 'immediate' ||
                      a.recommendation?.urgency == 'soon'),
            )
            .length;

        final pendingMl = allItems
            .where((a) => !(a.recommendation?.isCompleted ?? false))
            .fold<int>(
              0,
              (sum, a) => sum + (a.recommendation?.waterAmountMl ?? 0),
            );

        final completedCount = allItems
            .where((a) => a.recommendation?.isCompleted ?? false)
            .length;

        final filtered = allItems.where((a) {
          final rec = a.recommendation!;
          return switch (_filter) {
            'urgent' => !rec.isCompleted &&
                (rec.urgency == 'immediate' || rec.urgency == 'soon'),
            'pending' => !rec.isCompleted,
            'done' => rec.isCompleted,
            _ => true,
          };
        }).toList()
          ..sort((a, b) => a.recommendation!.nextWatering
              .compareTo(b.recommendation!.nextWatering));

        return CustomScrollView(
          key: const PageStorageKey('care_scroll'),
          slivers: [
            SliverToBoxAdapter(
                child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
              child: Text('Cada planta, el cuidado que necesita.',
                  style: TextStyle(color: cs.onSurfaceVariant)),
            )),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Resumen visual superior
                    Row(
                      children: [
                        _SummaryKpiCard(
                          title: 'Urgentes',
                          value: '$urgentCount',
                          icon: Icons.water_drop_rounded,
                          accent: urgentCount > 0
                              ? const Color(0xFFE87A64)
                              : cs.primary,
                        ),
                        const SizedBox(width: 8),
                        _SummaryKpiCard(
                          title: 'Por regar',
                          value: pendingMl >= 1000
                              ? '${(pendingMl / 1000).toStringAsFixed(1)} L'
                              : '$pendingMl ml',
                          icon: Icons.opacity_rounded,
                          accent: cs.primary,
                        ),
                        const SizedBox(width: 8),
                        _SummaryKpiCard(
                          title: 'Aplicadas',
                          value: '$completedCount',
                          icon: Icons.check_circle_outline_rounded,
                          accent: cs.primary,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Filtros limpios
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          ChoiceChip(
                            label: const Text('Pendientes'),
                            selected: _filter == 'pending',
                            onSelected: (_) =>
                                setState(() => _filter = 'pending'),
                          ),
                          const SizedBox(width: 8),
                          ChoiceChip(
                            label: Text('Urgentes ($urgentCount)'),
                            selected: _filter == 'urgent',
                            onSelected: (_) =>
                                setState(() => _filter = 'urgent'),
                          ),
                          const SizedBox(width: 8),
                          ChoiceChip(
                            label: Text('Completadas ($completedCount)'),
                            selected: _filter == 'done',
                            onSelected: (_) => setState(() => _filter = 'done'),
                          ),
                          const SizedBox(width: 8),
                          ChoiceChip(
                            label: Text('Todas (${allItems.length})'),
                            selected: _filter == 'all',
                            onSelected: (_) => setState(() => _filter = 'all'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (filtered.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.water_drop_outlined,
                          size: 52,
                          color: cs.primary.withValues(alpha: 0.7),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          allItems.isEmpty
                              ? 'Sin riegos pendientes todavía'
                              : 'Sin resultados en este filtro',
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          allItems.isEmpty
                              ? 'Toma una foto desde Cámara para generar un plan de cuidado.'
                              : 'Puedes consultar los demás cuidados cambiando el filtro.',
                          textAlign: TextAlign.center,
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(color: cs.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 2, 20, 24),
                sliver: SliverList.separated(
                  itemCount: filtered.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (ctx, idx) {
                    final item = filtered[idx];
                    return _WheatRecommendationCard(
                      analysis: item,
                      dateFmt: dateFmt,
                    );
                  },
                ),
              ),
          ],
        );
      },
    );
  }
}

class _WheatRecommendationCard extends StatelessWidget {
  final PlantAnalysis analysis;
  final DateFormat dateFmt;

  const _WheatRecommendationCard({
    required this.analysis,
    required this.dateFmt,
  });

  static String _stressBadgeText(PlantAnalysis a, String fallbackUrgency) {
    return switch (a.stressLevel) {
      'OM' => 'Humedad óptima',
      'LD' => 'Estrés leve',
      'MD' => 'Estrés moderado',
      'SD' => 'Estrés severo',
      'ED' => 'Riego urgente',
      _ => AppConfig.urgencyLabels[fallbackUrgency] ?? fallbackUrgency,
    };
  }

  static Color _stressBadgeColor(PlantAnalysis a, Color fallback) {
    return switch (a.stressLevel) {
      'OM' => const Color(0xFF2E7D32),
      'LD' => const Color(0xFFA5D6A7),
      'MD' => const Color(0xFFFFB74D),
      'SD' => const Color(0xFFEF8354),
      'ED' => const Color(0xFFE87A64),
      _ => fallback,
    };
  }

  /// Selecciona una recomendación útil y evita repetir los ml/días ya mostrados arriba.
  String? _pickInsight(WateringRecommendation rec) {
    for (final act in rec.actions) {
      final lower = act.toLowerCase();
      if (lower.contains('frecuencia habitual') ||
          lower.contains('cantidad estimada por sesión')) {
        continue;
      }
      return act;
    }
    if (rec.careTips.isNotEmpty) return rec.careTips.first;
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final rec = analysis.recommendation!;
    final isDone = rec.isCompleted;
    final insight = _pickInsight(rec);
    final badgeColor = Theme.of(context).brightness == Brightness.dark
        ? _stressBadgeColor(analysis, cs.primary)
        : AppTheme.urgencyColor(rec.urgency);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(11),
                  child: Image.asset(
                    'assets/images/plants/trigo.jpg',
                    width: 42,
                    height: 42,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        analysis.plantName ?? 'Trigo',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        isDone
                            ? 'Riego registrado'
                            : _stressBadgeText(analysis, rec.urgency),
                        style: TextStyle(
                          color: isDone ? cs.primary : badgeColor,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                if (analysis.plantId != null)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Ver planta',
                    onPressed: () => context.push('/plant/${analysis.plantId}'),
                    icon: const Icon(Icons.chevron_right_rounded, size: 20),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Text(
                  isDone ? 'COMPLETADO' : 'PRÓXIMO RIEGO',
                  style: TextStyle(
                    color: cs.onSurfaceVariant,
                    fontSize: 10,
                    letterSpacing: 1.0,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                Text(
                  dateFmt.format(rec.nextWatering.toLocal()),
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: cs.primaryContainer.withValues(alpha: .35),
                borderRadius: BorderRadius.circular(13),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _CareMetric(
                      icon: Icons.water_drop_outlined,
                      value: '${rec.waterAmountMl} ml',
                      label: 'Agua por riego',
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _CareMetric(
                      icon: Icons.schedule_rounded,
                      value:
                          '${NumberFormat('0.#', 'es').format(rec.frequencyDays)} días',
                      label: 'Entre riegos',
                    ),
                  ),
                ],
              ),
            ),
            if (insight != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Text(
                  insight,
                  style: TextStyle(
                    color: cs.onSurfaceVariant,
                    height: 1.38,
                    fontSize: 12.5,
                  ),
                ),
              )
            else
              const SizedBox(height: 10),
            Row(
              children: [
                if (analysis.plantId != null) ...[
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 38),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      textStyle: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    onPressed: () => context.push(
                      '/plant/${analysis.plantId}/analyze',
                      extra: {
                        'name': analysis.plantName ?? 'Trigo',
                        'species': analysis.species ?? 'trigo',
                      },
                    ),
                    icon: const Icon(Icons.photo_camera_outlined, size: 16),
                    label: const Text('Foto'),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 38),
                      textStyle: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    onPressed: () async {
                      HapticFeedback.lightImpact();
                      await OfflineSyncService.instance
                          .toggleRecommendationCompleted(rec.id);
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            isDone
                                ? 'Riego marcado como pendiente'
                                : 'Riego registrado',
                          ),
                          action: SnackBarAction(
                            label: 'Deshacer',
                            onPressed: () => OfflineSyncService.instance
                                .toggleRecommendationCompleted(rec.id),
                          ),
                        ),
                      );
                    },
                    icon: Icon(
                      isDone ? Icons.undo_rounded : Icons.check_rounded,
                      size: 17,
                    ),
                    label: Text(isDone ? 'Pendiente' : 'Registrar riego'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CareMetric extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  const _CareMetric(
      {required this.icon, required this.value, required this.label});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, color: cs.primary, size: 22),
      const SizedBox(width: 10),
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(value,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        Text(label, style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12)),
      ]),
    ]);
  }
}

class _SummaryKpiCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color accent;

  const _SummaryKpiCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 12),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
              color: Theme.of(context)
                  .colorScheme
                  .outlineVariant
                  .withValues(alpha: .4)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: accent, size: 19),
            const SizedBox(height: 6),
            Text(
              value,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: accent,
              ),
            ),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}

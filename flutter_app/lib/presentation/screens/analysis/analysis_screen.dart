import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/repositories/analysis_repository.dart';
import '../../../modules/smart_camera/widgets/capture_assessment_card.dart';
import '../../../modules/smart_camera/widgets/smart_live_camera_view.dart';
import '../../widgets/health_gauge_widget.dart';
import '../../widgets/offline_status_banner.dart';
import '../../widgets/recommendation_card_widget.dart';
import 'cubit/analysis_cubit.dart';
import 'cubit/analysis_state.dart';

class AnalysisScreen extends StatelessWidget {
  final int plantId;
  final String plantName;
  final String species;
  final SmartCameraCapturePayload? initialCapture;

  const AnalysisScreen({
    super.key,
    required this.plantId,
    required this.plantName,
    this.species = 'trigo',
    this.initialCapture,
  });

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => AnalysisCubit(
        AnalysisRepository(),
        species: species,
        preCapturedPayload: initialCapture,
      ),
      child: _AnalysisView(
        plantId: plantId,
        plantName: plantName,
        species: species,
      ),
    );
  }
}

class _AnalysisView extends StatelessWidget {
  final int plantId;
  final String plantName;
  final String species;

  const _AnalysisView({
    required this.plantId,
    required this.plantName,
    required this.species,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return BlocConsumer<AnalysisCubit, AnalysisState>(
      listener: (ctx, state) {
        if (state is AnalysisError) {
          ScaffoldMessenger.of(ctx).showSnackBar(
            SnackBar(content: Text(state.message), backgroundColor: cs.error),
          );
        }
        if (state is AnalysisQueuedOffline) {
          ScaffoldMessenger.of(ctx).showSnackBar(
            const SnackBar(
              content: Text(
                'Sin conexión: foto guardada. Se analizará automáticamente cuando vuelvas a tener internet.',
              ),
              duration: Duration(seconds: 4),
            ),
          );
        }
      },
      builder: (ctx, state) {
        // En el estado inicial abrimos DIRECTAMENTE la cámara inteligente en vivo
        // con seguimiento de objeto y recomendaciones superpuestas en pantalla.
        if (state is AnalysisInitial) {
          return Scaffold(
            backgroundColor: Colors.black,
            body: SmartLiveCameraView(
              species: species,
              topHeaderOverlay: Row(
                children: [
                  Material(
                    color: Colors.black.withValues(alpha: 0.58),
                    shape: const CircleBorder(),
                    child: IconButton(
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.arrow_back, color: Colors.white),
                      onPressed: () => ctx.pop(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.58),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        'Analizando: $plantName',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              onPickFromGallery: () =>
                  ctx.read<AnalysisCubit>().pickFromGallery(),
              onCaptured: (payload) =>
                  ctx.read<AnalysisCubit>().acceptLiveSmartCapture(payload),
            ),
          );
        }

        return Scaffold(
          appBar: AppBar(title: Text('Cámara IA · $plantName')),
          body: Column(
            children: [
              const OfflineStatusBanner(),
              Expanded(
                child: Builder(
                  builder: (innerCtx) {
                    if (state is AnalysisEvaluatingCapture) {
                      return const Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CircularProgressIndicator(),
                            SizedBox(height: 14),
                            Text('Evaluando geometría respecto al objeto...'),
                          ],
                        ),
                      );
                    }
                    if (state is AnalysisImageSelected) {
                      return _SmartImagePreview(
                        state: state,
                        plantId: plantId,
                        plantName: plantName,
                      );
                    }
                    if (state is AnalysisLoading) {
                      return const Center(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              CircularProgressIndicator(),
                              SizedBox(height: 16),
                              Text(
                                'Analizando imagen en el servidor...',
                                style: TextStyle(fontWeight: FontWeight.w600),
                              ),
                              SizedBox(height: 6),
                              Text(
                                'Si no hay conexión, la foto se guardará para analizarse al recuperar internet.',
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      );
                    }
                    if (state is AnalysisQueuedOffline) {
                      return _QueuedOfflineView(
                        state: state,
                        onDone: () => ctx.pop(true),
                        onRetry: () => ctx.read<AnalysisCubit>().reset(),
                      );
                    }
                    if (state is AnalysisSuccess) {
                      return _ResultView(
                        state: state,
                        onDone: () => ctx.pop(true),
                        onRetry: () => ctx.read<AnalysisCubit>().reset(),
                      );
                    }
                    if (state is AnalysisError) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.error_outline,
                                size: 48,
                                color: cs.error,
                              ),
                              const SizedBox(height: 12),
                              Text(state.message, textAlign: TextAlign.center),
                              const SizedBox(height: 16),
                              FilledButton(
                                onPressed: () =>
                                    ctx.read<AnalysisCubit>().reset(),
                                child: const Text('Volver a la cámara en vivo'),
                              ),
                            ],
                          ),
                        ),
                      );
                    }
                    return const SizedBox.shrink();
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SmartImagePreview extends StatelessWidget {
  final AnalysisImageSelected state;
  final int plantId;
  final String plantName;

  const _SmartImagePreview({
    required this.state,
    required this.plantId,
    required this.plantName,
  });

  @override
  Widget build(BuildContext context) {
    final assessment = state.captureAssessment;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 280),
              child: Image.memory(state.imageBytes, fit: BoxFit.cover),
            ),
          ),
          const SizedBox(height: 12),
          CaptureAssessmentCard(assessment: assessment),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => context.read<AnalysisCubit>().analyze(
              plantId: plantId,
              plantName: plantName,
            ),
            icon: const Icon(Icons.auto_awesome_rounded),
            label: const Text('Analizar con IA'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => context.read<AnalysisCubit>().reset(),
            icon: const Icon(Icons.cameraswitch_outlined),
            label: const Text('Tomar otra foto'),
          ),
        ],
      ),
    );
  }
}

class _ResultView extends StatelessWidget {
  final AnalysisSuccess state;
  final VoidCallback onDone;
  final VoidCallback onRetry;

  const _ResultView({
    required this.state,
    required this.onDone,
    required this.onRetry,
  });

  static String _shortSpecies(String raw) {
    final idx = raw.indexOf(' (');
    return idx > 0 ? raw.substring(0, idx) : raw;
  }

  static String _simpleStressLabel(String? level, double prob) {
    if (level != null) {
      return switch (level) {
        'OM' => 'Humedad óptima',
        'LD' => 'Estrés leve',
        'MD' => 'Estrés moderado',
        'SD' => 'Necesita riego pronto',
        'ED' => 'Riego urgente',
        _ => 'Estrés ${(prob * 100).toStringAsFixed(0)}%',
      };
    }
    if (prob >= 0.7) return 'Riego urgente';
    if (prob >= 0.4) return 'Necesita atención';
    return 'Hidratación adecuada';
  }

  static Color _stressColor(String? level, double prob) {
    if (level != null) {
      return switch (level) {
        'OM' => const Color(0xFF2E7D32),
        'LD' => const Color(0xFF689F38),
        'MD' => const Color(0xFFF9A825),
        'SD' => const Color(0xFFEF6C00),
        'ED' => const Color(0xFFC62828),
        _ => const Color(0xFF546E7A),
      };
    }
    if (prob >= 0.7) return const Color(0xFFC62828);
    if (prob >= 0.4) return const Color(0xFFF9A825);
    return const Color(0xFF2E7D32);
  }

  @override
  Widget build(BuildContext context) {
    final analysis = state.analysis;
    final cs = Theme.of(context).colorScheme;
    final statusLabel =
        AppConstants.healthStatusLabels[analysis.healthStatus] ??
        analysis.healthStatus;
    final healthColor = AppTheme.healthColor(analysis.healthStatus);
    final stressLabel = _simpleStressLabel(
      analysis.stressLevel,
      analysis.hydricStressProbability,
    );
    final stressColor = _stressColor(
      analysis.stressLevel,
      analysis.hydricStressProbability,
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (state.queuedOffline)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF3E0),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: const Color(0xFFEF6C00).withValues(alpha: 0.5),
                ),
              ),
              child: const Row(
                children: [
                  Icon(Icons.cloud_upload_outlined, color: Color(0xFFE65100)),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Guardado localmente. Se sincronizará cuando vuelva la conexión.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: Color(0xFF4E342E),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),

          // 1. Resumen principal (claro y directo)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.memory(
                          state.imageBytes,
                          width: 84,
                          height: 84,
                          fit: BoxFit.cover,
                        ),
                      ),
                      const SizedBox(width: 12),
                      HealthGaugeWidget(
                        score: analysis.healthScore,
                        status: analysis.healthStatus,
                        size: 76,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _StatBadge('Salud: $statusLabel', healthColor),
                            const SizedBox(height: 6),
                            _StatBadge('💧 $stressLabel', stressColor),
                            if (analysis.detectedSpecies != null) ...[
                              const SizedBox(height: 6),
                              Text(
                                '🌿 ${_shortSpecies(analysis.detectedSpecies!)}',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(fontWeight: FontWeight.w600),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (analysis.farmosLogId != null) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Icon(
                          Icons.cloud_done_rounded,
                          size: 16,
                          color: cs.primary,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Respaldado en la nube',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: cs.primary,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),

          // 2. Acción principal de riego
          if (analysis.recommendation != null) ...[
            RecommendationCardWidget(recommendation: analysis.recommendation!),
            const SizedBox(height: 10),
          ],

          // 3. Detalles técnicos (colapsados para no saturar la vista)
          Card(
            child: Theme(
              data: Theme.of(
                context,
              ).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                leading: Icon(Icons.analytics_outlined, color: cs.primary),
                title: const Text(
                  'Ver más detalles',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
                subtitle: Text(
                  'Color foliar y observaciones',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                children: [
                  _ColorRow(
                    '🟢 Verde (sano)',
                    analysis.greenCoverage,
                    const Color(0xFF388E3C),
                  ),
                  const SizedBox(height: 6),
                  _ColorRow(
                    '🟡 Amarillo (estrés)',
                    analysis.yellowCoverage,
                    const Color(0xFFF9A825),
                  ),
                  const SizedBox(height: 6),
                  _ColorRow(
                    '🟤 Marrón (daño)',
                    analysis.brownCoverage,
                    const Color(0xFF8D6E63),
                  ),
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Hojas est.: ${analysis.estimatedLeafCount} · '
                      'Estrés: ${(analysis.hydricStressProbability * 100).toStringAsFixed(0)}% · '
                      'Tiempo: ${state.inferenceMs} ms',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                  if (analysis.captureAssessment != null) ...[
                    const SizedBox(height: 10),
                    CaptureAssessmentCard(
                      assessment: analysis.captureAssessment!,
                      compact: true,
                    ),
                  ],
                  if (analysis.notes.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    const Divider(),
                    const SizedBox(height: 6),
                    ...analysis.notes.map(
                      (n) => Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('• '),
                            Expanded(
                              child: Text(
                                n,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: onDone,
            icon: const Icon(Icons.check_circle_outline),
            label: const Text('Listo'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.camera_alt_outlined),
            label: const Text('Tomar otra foto'),
          ),
        ],
      ),
    );
  }
}

class _StatBadge extends StatelessWidget {
  final String label;
  final Color color;
  const _StatBadge(this.label, this.color);

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(6),
      border: Border.all(color: color.withValues(alpha: 0.4)),
    ),
    child: Text(
      label,
      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: color),
    ),
  );
}

class _ColorRow extends StatelessWidget {
  final String label;
  final double percent;
  final Color color;
  const _ColorRow(this.label, this.percent, this.color);

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 132,
          child: Text(label, style: Theme.of(context).textTheme.bodySmall),
        ),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: (percent / 100).clamp(0.0, 1.0),
              minHeight: 10,
              backgroundColor: color.withValues(alpha: 0.12),
              valueColor: AlwaysStoppedAnimation(color),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          '${percent.toStringAsFixed(1)}%',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}

/// Pantalla clara cuando no hay internet: no entrega diagnóstico falso offline,
/// confirma que la foto quedó guardada y que se analizará al volver la conexión.
class _QueuedOfflineView extends StatelessWidget {
  final AnalysisQueuedOffline state;
  final VoidCallback onDone;
  final VoidCallback onRetry;

  const _QueuedOfflineView({
    required this.state,
    required this.onDone,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 28),
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 240),
            child: Image.memory(
              state.imageBytes,
              width: double.infinity,
              fit: BoxFit.cover,
            ),
          ),
        ),
        const SizedBox(height: 18),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE65100).withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.cloud_off_rounded,
                    size: 28,
                    color: Color(0xFFFFB74D),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Análisis pendiente de conexión',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'No se ha generado un diagnóstico porque no hay conexión a internet en este momento.\n\n'
                  'Tu foto de ${state.plantName} quedó guardada en el historial y, cuando vuelvas a tener conexión, '
                  'se enviará automáticamente al servidor para realizar el análisis correspondiente.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: cs.onSurfaceVariant,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: onDone,
          icon: const Icon(Icons.check_rounded),
          label: const Text('Entendido'),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: onRetry,
          icon: const Icon(Icons.camera_alt_outlined),
          label: const Text('Tomar otra foto'),
        ),
      ],
    );
  }
}

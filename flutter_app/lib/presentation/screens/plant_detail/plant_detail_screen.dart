import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/config/app_config.dart';
import '../../../core/config/app_settings_controller.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/offline/local_binary_storage.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/models/plant_model.dart';
import '../../../data/repositories/plant_repository.dart';
import '../../../modules/smart_camera/widgets/capture_assessment_card.dart';
import '../../widgets/health_gauge_widget.dart';
import '../../widgets/offline_status_banner.dart';
import '../../widgets/recommendation_card_widget.dart';

class PlantDetailScreen extends StatefulWidget {
  final int plantId;
  const PlantDetailScreen({super.key, required this.plantId});

  @override
  State<PlantDetailScreen> createState() => _PlantDetailScreenState();
}

class _PlantDetailScreenState extends State<PlantDetailScreen> {
  final _repo = PlantRepository();
  late Future<Plant> _future;

  @override
  void initState() {
    super.initState();
    _future = _repo.getPlant(widget.plantId);
  }

  void _refresh() => setState(() => _future = _repo.getPlant(widget.plantId));

  void _openGalleryViewer(
    BuildContext context,
    String plantName,
    List<PlantImage> images,
    int initialIndex,
  ) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => _PlantImageGalleryViewer(
          plantName: plantName,
          images: images,
          initialIndex: initialIndex,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fmt = DateFormat('dd/MM/yyyy HH:mm');

    return Scaffold(
      body: Column(
        children: [
          const OfflineStatusBanner(),
          Expanded(
            child: FutureBuilder<Plant>(
              future: _future,
              builder: (context, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snap.hasError) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'No se pudo cargar el detalle: ${snap.error}',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  );
                }
                final plant = snap.data!;
                final speciesImg = AppConfig.speciesImageAssets[plant.species];
                final speciesLabel =
                    AppConstants.speciesLabels[plant.species] ?? plant.species;

                final images = [...plant.images]
                  ..sort((a, b) => b.capturedAt.compareTo(a.capturedAt));

                final latestWithRec = images
                    .map((e) => e.analysis)
                    .where((a) => a?.recommendation != null)
                    .firstOrNull;

                return CustomScrollView(
                  slivers: [
                    SliverAppBar.large(
                      title: Text(plant.name),
                      actions: [
                        IconButton(
                          icon: const Icon(Icons.camera_enhance_rounded),
                          tooltip: 'Capturar con Cámara Inteligente',
                          onPressed: () async {
                            final done = await context.push<bool>(
                              '/plant/${plant.id}/analyze',
                              extra: {
                                'name': plant.name,
                                'species': plant.species,
                              },
                            );
                            if (done == true && mounted) _refresh();
                          },
                        ),
                      ],
                    ),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(14),
                                  child: speciesImg != null
                                      ? Image.asset(
                                          speciesImg,
                                          width: 64,
                                          height: 64,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, __, ___) =>
                                              Container(
                                                width: 64,
                                                height: 64,
                                                color: cs.primaryContainer,
                                                child: Icon(
                                                  Icons.eco_rounded,
                                                  color: cs.primary,
                                                  size: 32,
                                                ),
                                              ),
                                        )
                                      : Container(
                                          width: 64,
                                          height: 64,
                                          color: cs.primaryContainer,
                                          child: Icon(
                                            Icons.eco_rounded,
                                            color: cs.primary,
                                            size: 32,
                                          ),
                                        ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Text(
                                            speciesLabel,
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleMedium
                                                ?.copyWith(
                                                  color: cs.primary,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                          ),
                                          if (plant.isPendingSync) ...[
                                            const SizedBox(width: 8),
                                            const _Badge(
                                              'Pendiente de envío',
                                              Color(0xFFE65100),
                                            ),
                                          ],
                                        ],
                                      ),
                                      if (plant.location != null)
                                        Text(
                                          plant.location!,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall
                                              ?.copyWith(color: cs.outline),
                                        ),
                                      Text(
                                        'Registrada: ${DateFormat('dd/MM/yyyy').format(plant.createdAt)}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(color: cs.outline),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            if (plant.description != null) ...[
                              const SizedBox(height: 12),
                              Text(
                                plant.description!,
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                            ],
                            const SizedBox(height: 16),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton.icon(
                                onPressed: () async {
                                  final done = await context.push<bool>(
                                    '/plant/${plant.id}/analyze',
                                    extra: {
                                      'name': plant.name,
                                      'species': plant.species,
                                    },
                                  );
                                  if (done == true && mounted) _refresh();
                                },
                                icon: const Icon(Icons.camera_enhance_rounded),
                                label: const Text('Nueva Lectura Inteligente'),
                              ),
                            ),

                            if (latestWithRec?.recommendation != null) ...[
                              const SizedBox(height: 16),
                              RecommendationCardWidget(
                                recommendation: latestWithRec!.recommendation!,
                              ),
                            ],

                            const SizedBox(height: 20),
                            const Divider(),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Icon(
                                  Icons.photo_library_outlined,
                                  size: 19,
                                  color: cs.primary,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Historial de imágenes (${images.length})',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(fontWeight: FontWeight.bold),
                                  ),
                                ),
                                if (images.isNotEmpty)
                                  Text(
                                    'Toca para ampliar',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(color: cs.onSurfaceVariant),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            if (images.isNotEmpty) ...[
                              SizedBox(
                                height: 146,
                                child: ListView.separated(
                                  scrollDirection: Axis.horizontal,
                                  itemCount: images.length,
                                  separatorBuilder: (_, __) =>
                                      const SizedBox(width: 10),
                                  itemBuilder: (ctx, idx) {
                                    final item = images[idx];
                                    final score = item.analysis?.healthScore;
                                    final statusColor = item.analysis != null
                                        ? AppTheme.healthColor(
                                            item.analysis!.healthStatus,
                                          )
                                        : cs.primary;
                                    return GestureDetector(
                                      onTap: () => _openGalleryViewer(
                                        context,
                                        plant.name,
                                        images,
                                        idx,
                                      ),
                                      child: Container(
                                        width: 118,
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(
                                            16,
                                          ),
                                          border: Border.all(
                                            color: statusColor.withValues(
                                              alpha: 0.45,
                                            ),
                                            width: 1.2,
                                          ),
                                        ),
                                        clipBehavior: Clip.antiAlias,
                                        child: Stack(
                                          fit: StackFit.expand,
                                          children: [
                                            _PlantHistoryPhoto(image: item),
                                            Positioned.fill(
                                              child: DecoratedBox(
                                                decoration: BoxDecoration(
                                                  gradient: LinearGradient(
                                                    begin: Alignment.topCenter,
                                                    end: Alignment.bottomCenter,
                                                    colors: [
                                                      Colors.transparent,
                                                      Colors.black.withValues(
                                                        alpha: 0.78,
                                                      ),
                                                    ],
                                                    stops: const [0.48, 1.0],
                                                  ),
                                                ),
                                              ),
                                            ),
                                            if (score != null)
                                              Positioned(
                                                top: 6,
                                                right: 6,
                                                child: Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 6,
                                                        vertical: 2,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color: Colors.black
                                                        .withValues(
                                                          alpha: 0.68,
                                                        ),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          8,
                                                        ),
                                                    border: Border.all(
                                                      color: statusColor
                                                          .withValues(
                                                            alpha: 0.7,
                                                          ),
                                                    ),
                                                  ),
                                                  child: Text(
                                                    '${score.toStringAsFixed(0)}%',
                                                    style: TextStyle(
                                                      color: statusColor,
                                                      fontSize: 10.5,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            Positioned(
                                              left: 8,
                                              right: 8,
                                              bottom: 7,
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Text(
                                                    DateFormat(
                                                      'dd/MM · HH:mm',
                                                    ).format(
                                                      item.capturedAt.toLocal(),
                                                    ),
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 10.5,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                                  ),
                                                  if (item.isPendingSync)
                                                    const Text(
                                                      'Pendiente',
                                                      style: TextStyle(
                                                        color: Color(
                                                          0xFFFFB74D,
                                                        ),
                                                        fontSize: 9.5,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                      ),
                                                    ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                              const SizedBox(height: 18),
                            ],
                            Text(
                              'Historial de Análisis (${images.where((e) => e.analysis != null).length})',
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                            if (images.isEmpty)
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 28),
                                child: Center(
                                  child: Column(
                                    children: [
                                      Text(
                                        '📷',
                                        style: TextStyle(fontSize: 44),
                                      ),
                                      SizedBox(height: 10),
                                      Text(
                                        'Sin análisis todavía.\nUsa "Nueva Lectura Inteligente" arriba (incluso sin red).',
                                        textAlign: TextAlign.center,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    SliverList.builder(
                      itemCount: images.length,
                      itemBuilder: (ctx, i) {
                        final img = images[i];
                        final analysis = img.analysis;
                        if (analysis == null) return const SizedBox.shrink();

                        final healthColor = AppTheme.healthColor(
                          analysis.healthStatus,
                        );
                        final statusLabel =
                            AppConstants.healthStatusLabels[analysis
                                .healthStatus] ??
                            analysis.healthStatus;
                        final stageLabel =
                            AppConstants.growthStageLabels[analysis
                                .growthStage] ??
                            analysis.growthStage;

                        return Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 6,
                          ),
                          child: Card(
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      GestureDetector(
                                        onTap: () => _openGalleryViewer(
                                          context,
                                          plant.name,
                                          images,
                                          i,
                                        ),
                                        child: ClipRRect(
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                          child: SizedBox(
                                            width: 62,
                                            height: 62,
                                            child: _PlantHistoryPhoto(
                                              image: img,
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      HealthGaugeWidget(
                                        score: analysis.healthScore,
                                        status: analysis.healthStatus,
                                        size: 62,
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Wrap(
                                              spacing: 6,
                                              runSpacing: 4,
                                              children: [
                                                _Badge(
                                                  statusLabel,
                                                  healthColor,
                                                ),
                                                _Badge(
                                                  stageLabel,
                                                  cs.secondary,
                                                ),
                                                if (img.isPendingSync ||
                                                    analysis.isPendingSync)
                                                  const _Badge(
                                                    'Cola offline',
                                                    Color(0xFFE65100),
                                                  ),
                                              ],
                                            ),
                                            const SizedBox(height: 6),
                                            Text(
                                              fmt.format(
                                                analysis.analyzedAt.toLocal(),
                                              ),
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .bodySmall
                                                  ?.copyWith(color: cs.outline),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  _ColorBar(
                                    'Verde',
                                    analysis.greenCoverage,
                                    const Color(0xFF388E3C),
                                  ),
                                  const SizedBox(height: 4),
                                  _ColorBar(
                                    'Amarillo',
                                    analysis.yellowCoverage,
                                    const Color(0xFFF9A825),
                                  ),
                                  const SizedBox(height: 4),
                                  _ColorBar(
                                    'Marrón',
                                    analysis.brownCoverage,
                                    const Color(0xFF8D6E63),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    '🍃 Hojas est.: ${analysis.estimatedLeafCount}  •  💧 Estrés: ${(analysis.hydricStressProbability * 100).toStringAsFixed(0)}%',
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(color: cs.onSurfaceVariant),
                                  ),
                                  if (analysis.captureAssessment != null) ...[
                                    const SizedBox(height: 8),
                                    CaptureAssessmentCard(
                                      assessment: analysis.captureAssessment!,
                                      compact: true,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                    const SliverPadding(padding: EdgeInsets.only(bottom: 40)),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final String label;
  final Color color;
  const _Badge(this.label, this.color);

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

class _ColorBar extends StatelessWidget {
  final String label;
  final double percent;
  final Color color;

  const _ColorBar(this.label, this.percent, this.color);

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 62,
          child: Text(label, style: Theme.of(context).textTheme.bodySmall),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: (percent / 100).clamp(0.0, 1.0),
              minHeight: 8,
              backgroundColor: color.withValues(alpha: 0.15),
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

/// Renderiza una foto histórica de la planta desde almacenamiento local offline
/// (`localImageKey`) o desde el servidor (`/uploads/<filename>`).
class _PlantHistoryPhoto extends StatelessWidget {
  final PlantImage image;
  final BoxFit fit;

  const _PlantHistoryPhoto({required this.image, this.fit = BoxFit.cover});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    Widget placeholder({IconData icon = Icons.photo_outlined}) => Container(
      color: cs.surfaceContainerHighest,
      alignment: Alignment.center,
      child: Icon(icon, color: cs.onSurfaceVariant, size: 24),
    );

    if (image.localImageKey != null && image.localImageKey!.isNotEmpty) {
      return FutureBuilder<Uint8List?>(
        future: LocalBinaryStorage.instance.readBytes(image.localImageKey!),
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return Container(
              color: cs.surfaceContainerHighest,
              alignment: Alignment.center,
              child: const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            );
          }
          final bytes = snap.data;
          if (bytes != null && bytes.isNotEmpty) {
            return Image.memory(
              bytes,
              fit: fit,
              errorBuilder: (_, __, ___) =>
                  placeholder(icon: Icons.broken_image_outlined),
            );
          }
          return _buildNetworkImage(cs, placeholder);
        },
      );
    }

    return _buildNetworkImage(cs, placeholder);
  }

  Widget _buildNetworkImage(
    ColorScheme cs,
    Widget Function({IconData icon}) placeholder,
  ) {
    final relPath = image.resolvedImagePath;
    if (relPath.isEmpty) {
      return placeholder();
    }
    final url = relPath.startsWith('http://') || relPath.startsWith('https://')
        ? relPath
        : '${AppSettingsController.instance.serverBaseUrl}$relPath';
    return Image.network(
      url,
      fit: fit,
      headers: const {'ngrok-skip-browser-warning': 'true'},
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        return Container(
          color: cs.surfaceContainerHighest,
          alignment: Alignment.center,
          child: const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        );
      },
      errorBuilder: (_, __, ___) =>
          placeholder(icon: Icons.broken_image_outlined),
    );
  }
}

/// Visor a pantalla completa con zoom y navegación por todo el historial fotográfico.
class _PlantImageGalleryViewer extends StatefulWidget {
  final String plantName;
  final List<PlantImage> images;
  final int initialIndex;

  const _PlantImageGalleryViewer({
    required this.plantName,
    required this.images,
    required this.initialIndex,
  });

  @override
  State<_PlantImageGalleryViewer> createState() =>
      _PlantImageGalleryViewerState();
}

class _PlantImageGalleryViewerState extends State<_PlantImageGalleryViewer> {
  late final PageController _pageCtrl;
  late int _currentIndex;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex.clamp(0, widget.images.length - 1);
    _pageCtrl = PageController(initialPage: _currentIndex);
  }

  @override
  void dispose() {
    _pageCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fmt = DateFormat('dd/MM/yyyy · HH:mm');
    final current = widget.images[_currentIndex];
    final analysis = current.analysis;
    final statusColor = analysis != null
        ? AppTheme.healthColor(analysis.healthStatus)
        : cs.primary;
    final statusLabel = analysis != null
        ? (AppConstants.healthStatusLabels[analysis.healthStatus] ??
              analysis.healthStatus)
        : 'Sin análisis';

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black.withValues(alpha: 0.85),
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.plantName,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            Text(
              'Foto ${_currentIndex + 1} de ${widget.images.length}',
              style: TextStyle(
                fontSize: 12,
                color: Colors.white.withValues(alpha: 0.7),
              ),
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: PageView.builder(
              controller: _pageCtrl,
              itemCount: widget.images.length,
              onPageChanged: (idx) => setState(() => _currentIndex = idx),
              itemBuilder: (context, idx) => InteractiveViewer(
                minScale: 1.0,
                maxScale: 4.0,
                child: Center(
                  child: _PlantHistoryPhoto(
                    image: widget.images[idx],
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            ),
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 22),
            decoration: BoxDecoration(
              color: const Color(0xFF101A15),
              border: Border(
                top: BorderSide(
                  color: cs.outlineVariant.withValues(alpha: 0.45),
                ),
              ),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      _Badge(statusLabel, statusColor),
                      if (analysis != null) ...[
                        const SizedBox(width: 8),
                        _Badge(
                          'Salud ${analysis.healthScore.toStringAsFixed(0)}%',
                          statusColor,
                        ),
                      ],
                      if (current.isPendingSync) ...[
                        const SizedBox(width: 8),
                        const _Badge('Pendiente', Color(0xFFE65100)),
                      ],
                      const Spacer(),
                      Text(
                        fmt.format(current.capturedAt.toLocal()),
                        style: TextStyle(
                          color: cs.onSurfaceVariant,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                  if (analysis != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      'Estrés hídrico: ${(analysis.hydricStressProbability * 100).toStringAsFixed(0)}%'
                      '${analysis.recommendation != null ? '  ·  Riego sugerido: ${analysis.recommendation!.waterAmountMl} ml' : ''}',
                      style: TextStyle(
                        color: cs.onSurface,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

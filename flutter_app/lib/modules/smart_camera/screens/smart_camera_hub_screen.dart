import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/config/app_config.dart';
import '../../../core/offline/offline_sync_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/validation/image_file_validator.dart';
import '../../../data/models/plant_model.dart';
import '../../../presentation/screens/home/cubit/home_cubit.dart';
import '../services/image_inclination_analyzer.dart';
import '../widgets/smart_live_camera_view.dart';

/// Pestaña Cámara IA: visor en vivo con selector desplegable anclado arriba
/// y actualización inmediata al registrar nuevas plantas.
class SmartCameraHubScreen extends StatefulWidget {
  final bool isActive;

  const SmartCameraHubScreen({super.key, this.isActive = false});

  @override
  State<SmartCameraHubScreen> createState() => _SmartCameraHubScreenState();
}

class _SmartCameraHubScreenState extends State<SmartCameraHubScreen> {
  int? _selectedPlantId;
  bool _selectorOpen = false;
  final ImagePicker _picker = ImagePicker();

  Future<void> _addNewPlant() async {
    setState(() => _selectorOpen = false);
    final beforeIds = OfflineSyncService.instance
        .getCachedPlantSummaries()
        .map((p) => p.id)
        .toSet();
    final created = await context.push<bool>('/add-plant');
    if (!mounted) return;
    if (created == true) {
      await context.read<HomeCubit>().loadPlants(silent: true);
      final updated = OfflineSyncService.instance.getCachedPlantSummaries();
      final newest = updated
          .where((p) => !beforeIds.contains(p.id))
          .firstOrNull;
      if (newest != null && mounted) {
        setState(() => _selectedPlantId = newest.id);
      }
    }
  }

  Future<void> _pickGalleryForPlant(PlantSummary plant) async {
    setState(() => _selectorOpen = false);
    final picked = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: AppConfig.captureJpegQuality,
      maxWidth: AppConfig.captureMaxDimension,
      maxHeight: AppConfig.captureMaxDimension,
    );
    if (picked == null || !mounted) return;
    final bytes = await picked.readAsBytes();
    final validation = await ImageFileValidator.validateForPlantAnalysis(
      bytes,
      fileName: picked.name,
    );
    if (!mounted) return;
    if (!validation.isValid) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            validation.errorMessage ?? 'El archivo seleccionado no es válido.',
          ),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
      return;
    }
    final assessment = await const ImageInclinationAnalyzer().evaluateImage(
      imageBytes: bytes,
      species: plant.species,
    );
    if (!mounted) return;

    final done = await context.push<bool>(
      '/plant/${plant.id}/analyze',
      extra: {
        'name': plant.name,
        'species': plant.species,
        'capture': SmartCameraCapturePayload(
          imageBytes: bytes,
          fileName: picked.name.isNotEmpty ? picked.name : 'gallery.jpg',
          assessment: assessment,
        ),
      },
    );
    if (done == true && mounted) {
      context.read<HomeCubit>().loadPlants(silent: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isActive) {
      return const SizedBox.shrink();
    }

    final cs = Theme.of(context).colorScheme;

    return ListenableBuilder(
      listenable: OfflineSyncService.instance,
      builder: (context, _) {
        final plants = OfflineSyncService.instance.getCachedPlantSummaries();

        if (plants.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.camera_enhance_rounded, size: 58),
                  const SizedBox(height: 14),
                  Text(
                    'Registra primero una planta',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Crea tu primera planta de trigo para analizar su estado hídrico con la cámara.',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    onPressed: _addNewPlant,
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Registrar planta ahora'),
                  ),
                ],
              ),
            ),
          );
        }

        final selectedPlant = plants.firstWhere(
          (p) => p.id == _selectedPlantId,
          orElse: () => plants.first,
        );
        _selectedPlantId = selectedPlant.id;

        return SmartLiveCameraView(
          species: selectedPlant.species,
          topHeaderOverlay: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Píldora superior de planta activa
              Material(
                color: const Color(0xFF141A22).withValues(alpha: 0.86),
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => setState(() => _selectorOpen = !_selectorOpen),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: _selectorOpen
                            ? cs.primary.withValues(alpha: 0.8)
                            : Colors.white.withValues(alpha: 0.16),
                      ),
                    ),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.asset(
                            'assets/images/plants/trigo.jpg',
                            width: 30,
                            height: 30,
                            fit: BoxFit.cover,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                selectedPlant.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                ),
                              ),
                              Text(
                                selectedPlant.location ?? 'Trigo',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white60,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                        AnimatedRotation(
                          turns: _selectorOpen ? 0.5 : 0.0,
                          duration: const Duration(milliseconds: 200),
                          child: const Icon(
                            Icons.keyboard_arrow_down_rounded,
                            color: Colors.white70,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 4),
                        InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: _addNewPlant,
                          child: Container(
                            padding: const EdgeInsets.all(5),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.12),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.add_rounded,
                              color: Colors.white,
                              size: 18,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // Menú desplegable suave anclado JUSTO debajo de la píldora superior
              AnimatedSize(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: _selectorOpen
                    ? Container(
                        margin: const EdgeInsets.only(top: 6),
                        constraints: const BoxConstraints(maxHeight: 240),
                        decoration: BoxDecoration(
                          color: const Color(0xFF151B24).withValues(alpha: 0.95),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.14),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.45),
                              blurRadius: 16,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: ListView.separated(
                            shrinkWrap: true,
                            padding: const EdgeInsets.all(8),
                            itemCount: plants.length + 1,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 4),
                            itemBuilder: (_, idx) {
                              if (idx == plants.length) {
                                return InkWell(
                                  borderRadius: BorderRadius.circular(12),
                                  onTap: _addNewPlant,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 9,
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          Icons.add_circle_outline_rounded,
                                          size: 18,
                                          color: cs.primary,
                                        ),
                                        const SizedBox(width: 10),
                                        Text(
                                          'Registrar nueva planta',
                                          style: TextStyle(
                                            color: cs.primary,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              }

                              final p = plants[idx];
                              final isSel = p.id == selectedPlant.id;
                              final healthColor = p.latestHealthStatus != null
                                  ? AppTheme.healthColor(p.latestHealthStatus!)
                                  : const Color(0xFF6EE7A0);
                              return InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: () => setState(() {
                                  _selectedPlantId = p.id;
                                  _selectorOpen = false;
                                }),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isSel
                                        ? cs.primary.withValues(alpha: 0.16)
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Row(
                                    children: [
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(8),
                                        child: Image.asset(
                                          'assets/images/plants/trigo.jpg',
                                          width: 34,
                                          height: 34,
                                          fit: BoxFit.cover,
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              p.name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontWeight: FontWeight.w700,
                                                fontSize: 13,
                                              ),
                                            ),
                                            Text(
                                              p.location ?? 'Trigo',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: Color(0xFFA0A8B8),
                                                fontSize: 11,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (p.latestHealthScore != null) ...[
                                        Text(
                                          '${p.latestHealthScore!.toStringAsFixed(0)}%',
                                          style: TextStyle(
                                            color: healthColor,
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                      ],
                                      Icon(
                                        isSel
                                            ? Icons.check_circle_rounded
                                            : Icons.circle_outlined,
                                        size: 18,
                                        color: isSel
                                            ? const Color(0xFF6EE7A0)
                                            : Colors.white24,
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
          onPickFromGallery: () => _pickGalleryForPlant(selectedPlant),
          onCaptured: (payload) async {
            final done = await context.push<bool>(
              '/plant/${selectedPlant.id}/analyze',
              extra: {
                'name': selectedPlant.name,
                'species': selectedPlant.species,
                'capture': payload,
              },
            );
            if (done == true && mounted) {
              context.read<HomeCubit>().loadPlants(silent: true);
            }
          },
        );
      },
    );
  }
}

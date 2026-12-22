import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/config/app_config.dart';
import '../../../core/constants/app_constants.dart';
import '../../../data/models/plant_model.dart';
import '../../../data/repositories/plant_repository.dart';
import '../../../modules/nursery_map/nursery_layout_controller.dart';
import '../../../modules/nursery_map/nursery_map_widget.dart';
import '../../widgets/offline_status_banner.dart';

class PlantFormScreen extends StatefulWidget {
  final double? initialMapX;
  final double? initialMapY;
  final String? initialLocation;

  const PlantFormScreen({
    super.key,
    this.initialMapX,
    this.initialMapY,
    this.initialLocation,
  });

  @override
  State<PlantFormScreen> createState() => _PlantFormScreenState();
}

class _PlantFormScreenState extends State<PlantFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _locationCtrl = TextEditingController();
  String _selectedSpecies = 'trigo';
  bool _loading = false;

  Offset? _selectedMapPoint;
  List<PlantSummary> _existingPlants = const [];

  final _repo = PlantRepository();

  @override
  void initState() {
    super.initState();
    _existingPlants = _repo.getCachedPlants();
    if (widget.initialMapX != null && widget.initialMapY != null) {
      _selectedMapPoint = Offset(widget.initialMapX!, widget.initialMapY!);
      _locationCtrl.text =
          widget.initialLocation ??
          NurseryLayoutController.instance.zoneLabelFor(
            widget.initialMapX!,
            widget.initialMapY!,
          );
    } else if (widget.initialLocation != null) {
      _locationCtrl.text = widget.initialLocation!;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _locationCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      final res = await _repo.createPlantResilient(
        name: _nameCtrl.text.trim(),
        species: _selectedSpecies,
        description: _descCtrl.text.trim().isEmpty
            ? null
            : _descCtrl.text.trim(),
        location: _locationCtrl.text.trim().isEmpty
            ? null
            : _locationCtrl.text.trim(),
        mapX: _selectedMapPoint?.dx,
        mapY: _selectedMapPoint?.dy,
      );
      if (!mounted) return;
      if (res.savedOffline) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Planta registrada sin conexión. Se sincronizará automáticamente.',
            ),
            duration: Duration(seconds: 4),
          ),
        );
      }
      context.pop(true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Registrar Planta')),
      body: Column(
        children: [
          const OfflineStatusBanner(),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '1. Tipo de planta',
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 112,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: AppConstants.speciesLabels.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 10),
                        itemBuilder: (_, idx) {
                          final entry = AppConstants.speciesLabels.entries
                              .elementAt(idx);
                          final selected = _selectedSpecies == entry.key;
                          final imgPath =
                              AppConfig.speciesImageAssets[entry.key];

                          return GestureDetector(
                            onTap: () =>
                                setState(() => _selectedSpecies = entry.key),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 220),
                              curve: Curves.easeOutCubic,
                              width: 96,
                              decoration: BoxDecoration(
                                color: selected
                                    ? cs.primaryContainer
                                    : cs.surfaceContainerLowest,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: selected
                                      ? cs.primary
                                      : cs.outlineVariant,
                                  width: selected ? 2.2 : 1,
                                ),
                              ),
                              child: Column(
                                children: [
                                  Expanded(
                                    child: ClipRRect(
                                      borderRadius: const BorderRadius.vertical(
                                        top: Radius.circular(12),
                                      ),
                                      child: imgPath != null
                                          ? Image.asset(
                                              imgPath,
                                              width: double.infinity,
                                              fit: BoxFit.cover,
                                              errorBuilder: (_, __, ___) =>
                                                  Icon(
                                                    Icons.eco_rounded,
                                                    color: cs.primary,
                                                  ),
                                            )
                                          : Icon(
                                              Icons.eco_rounded,
                                              color: cs.primary,
                                            ),
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 5,
                                      horizontal: 4,
                                    ),
                                    child: Text(
                                      entry.value,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: selected
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                        color: selected
                                            ? cs.onPrimaryContainer
                                            : cs.onSurface,
                                      ),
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
                    TextFormField(
                      controller: _nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Nombre o código de la planta *',
                        hintText: 'Ej: Trigo Sector A1',
                        prefixIcon: Icon(Icons.local_florist_outlined),
                      ),
                      validator: (v) => v == null || v.trim().isEmpty
                          ? 'Campo requerido'
                          : null,
                      textCapitalization: TextCapitalization.words,
                    ),
                    const SizedBox(height: 20),

                    // Selector visual en el mapa interactivo del vivero
                    Row(
                      children: [
                        Icon(
                          Icons.map_outlined,
                          size: 18,
                          color: cs.primary,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            '2. Ubícala en el mapa del vivero',
                            style: Theme.of(context).textTheme.labelLarge
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                        ),
                        if (_selectedMapPoint != null)
                          TextButton(
                            onPressed: () => setState(() {
                              _selectedMapPoint = null;
                            }),
                            child: const Text('Quitar pin'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    NurseryMapWidget(
                      plants: _existingPlants,
                      pickerMode: true,
                      selectedPoint: _selectedMapPoint,
                      height: 250,
                      onSpotSelected: (nx, ny, zoneLabel) {
                        setState(() {
                          _selectedMapPoint = Offset(nx, ny);
                          _locationCtrl.text = zoneLabel;
                        });
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _locationCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Sector / Ubicación',
                        hintText: 'Toca el mapa arriba o escribe el sector',
                        prefixIcon: Icon(Icons.location_on_outlined),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: _descCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Notas (opcional)',
                        prefixIcon: Icon(Icons.notes_outlined),
                        alignLabelWithHint: true,
                      ),
                      maxLines: 2,
                    ),
                    const SizedBox(height: 24),
                    FilledButton.icon(
                      onPressed: _loading ? null : _submit,
                      icon: _loading
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.check_rounded),
                      label: const Text('Guardar Planta'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

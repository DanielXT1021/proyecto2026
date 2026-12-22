import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/config/app_config.dart';
import '../../../data/models/plant_model.dart';
import '../../../modules/nursery_map/nursery_layout_controller.dart';
import '../../../modules/nursery_map/nursery_map_widget.dart';
import '../../widgets/health_gauge_widget.dart';
import '../../widgets/plant_card_widget.dart';
import 'cubit/home_cubit.dart';
import 'cubit/home_state.dart';

/// Dashboard moderno "Mi Vivero Hoy":
/// - Hero animado con salud global del vivero y métricas rápidas.
/// - Alertas urgentes del día.
/// - Tarjetas visuales personalizables por zona (+ Nueva zona).
/// - Listado limpio de plantas + vista secundaria de Mapa Interactivo.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _mapKey = GlobalKey<NurseryMapWidgetState>();
  final _layout = NurseryLayoutController.instance;
  final _searchCtrl = TextEditingController();

  bool _showMapView = false;
  bool _editTerrain = false;
  bool _searchOpen = false;
  String? _selectedZoneFilter;

  int? _selectedPlantId;
  Offset? _pendingSpot;
  String? _pendingZoneLabel;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Buenos días · Tu vivero hoy';
    if (hour < 19) return 'Buenas tardes · Tu vivero hoy';
    return 'Buenas noches · Tu vivero hoy';
  }

  Future<void> _openPlantDetail(
      BuildContext context, PlantSummary plant) async {
    await context.push('/plant/${plant.id}');
    if (context.mounted) {
      context.read<HomeCubit>().loadPlants(silent: true);
    }
  }

  Future<void> _openQuickAnalyze(
    BuildContext context,
    PlantSummary plant,
  ) async {
    final done = await context.push<bool>(
      '/plant/${plant.id}/analyze',
      extra: {'name': plant.name, 'species': plant.species},
    );
    if (done == true && context.mounted) {
      context.read<HomeCubit>().loadPlants(silent: true);
    }
  }

  Future<void> _openAddPlant(
    BuildContext context, {
    double? mapX,
    double? mapY,
    String? location,
  }) async {
    final created = await context.push<bool>(
      '/add-plant',
      extra: (mapX != null && mapY != null)
          ? {'map_x': mapX, 'map_y': mapY, 'location': location}
          : (location != null ? {'location': location} : null),
    );
    if (!context.mounted) return;
    setState(() {
      _pendingSpot = null;
      _pendingZoneLabel = null;
    });
    if (created == true) {
      context.read<HomeCubit>().loadPlants();
    }
  }

  Future<void> _openZoneDialog({CustomNurseryZone? existing}) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    NurseryZoneType selectedType =
        existing?.type ?? NurseryZoneType.invernadero;

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title:
              Text(existing == null ? 'Nueva zona del vivero' : 'Editar zona'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: nameCtrl,
                  autofocus: true,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Nombre del sector',
                    hintText: 'Ej: Invernadero 1, Patio, Carpa Norte',
                    prefixIcon: Icon(Icons.edit_location_alt_outlined),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Tipo de zona',
                  style: Theme.of(ctx).textTheme.labelMedium,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: NurseryZoneType.values.map((t) {
                    final active = selectedType == t;
                    return ChoiceChip(
                      avatar: Icon(t.icon, size: 16, color: t.color),
                      label: Text(t.label),
                      selected: active,
                      selectedColor: t.color.withValues(alpha: 0.25),
                      onSelected: (_) => setDialogState(() => selectedType = t),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
          actions: [
            if (existing != null)
              TextButton(
                onPressed: () {
                  if (_selectedZoneFilter == existing.name) {
                    setState(() => _selectedZoneFilter = null);
                  }
                  _layout.removeZone(existing.id);
                  Navigator.pop(dialogCtx);
                },
                style: TextButton.styleFrom(
                  foregroundColor: Theme.of(ctx).colorScheme.error,
                ),
                child: const Text('Eliminar'),
              ),
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () {
                final cleanName = nameCtrl.text.trim();
                if (cleanName.isEmpty) return;
                if (existing == null) {
                  _layout.addZone(name: cleanName, type: selectedType);
                } else {
                  _layout.updateZone(
                    existing.id,
                    name: cleanName,
                    type: selectedType,
                  );
                }
                Navigator.pop(dialogCtx);
              },
              child: Text(existing == null ? 'Crear zona' : 'Guardar'),
            ),
          ],
        ),
      ),
    );
    nameCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return BlocBuilder<HomeCubit, HomeState>(
      builder: (context, state) {
        if (state is HomeLoading || state is HomeInitial) {
          return const Center(child: CircularProgressIndicator());
        }
        if (state is HomeError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.error_outline, size: 48, color: cs.error),
                  const SizedBox(height: 12),
                  Text(state.message, textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: () => context.read<HomeCubit>().loadPlants(),
                    icon: const Icon(Icons.refresh),
                    label: const Text('Reintentar'),
                  ),
                ],
              ),
            ),
          );
        }
        if (state is HomeLoaded) {
          return ListenableBuilder(
            listenable: _layout,
            builder: (context, _) {
              final allPlants = state.plants;
              final baseFiltered = state.filteredPlants;
              final visiblePlants = _selectedZoneFilter == null
                  ? baseFiltered
                  : baseFiltered
                      .where(
                        (p) => (p.location ?? '').toLowerCase().contains(
                              _selectedZoneFilter!.toLowerCase(),
                            ),
                      )
                      .toList();

              return AnimatedSwitcher(
                duration: const Duration(milliseconds: 280),
                child: _showMapView
                    ? _buildSecondaryMapView(context, visiblePlants)
                    : _buildDashboardView(
                        context,
                        state,
                        allPlants,
                        visiblePlants,
                      ),
              );
            },
          );
        }
        return const SizedBox.shrink();
      },
    );
  }

  Widget _buildDashboardView(
    BuildContext context,
    HomeLoaded state,
    List<PlantSummary> allPlants,
    List<PlantSummary> visiblePlants,
  ) {
    final cs = Theme.of(context).colorScheme;
    final analyzed =
        allPlants.where((p) => p.latestHealthScore != null).toList();
    final avgScore = analyzed.isEmpty
        ? 0.0
        : analyzed.fold<double>(0, (sum, p) => sum + p.latestHealthScore!) /
            analyzed.length;
    final avgStatus = avgScore >= 80
        ? 'excellent'
        : avgScore >= 62
            ? 'good'
            : avgScore >= 42
                ? 'moderate'
                : avgScore >= 22
                    ? 'stressed'
                    : 'critical';
    final urgentCount = allPlants
        .where((p) =>
            p.latestHealthStatus == 'critical' ||
            p.latestHealthStatus == 'stressed')
        .length;
    final healthyCount = allPlants
        .where((p) =>
            p.latestHealthStatus == 'excellent' ||
            p.latestHealthStatus == 'good')
        .length;

    return Scaffold(
      key: const ValueKey('home_dashboard_view'),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openAddPlant(context, location: _selectedZoneFilter),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Nueva planta'),
      ),
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: () => context.read<HomeCubit>().loadPlants(),
          child: CustomScrollView(
            key: const PageStorageKey('plants_scroll'),
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 16, 24),
                  child: Row(children: [
                    Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          Text(AppConfig.appName,
                              style: Theme.of(context)
                                  .textTheme
                                  .headlineSmall
                                  ?.copyWith(
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -.7)),
                          const SizedBox(height: 4),
                          Text(_greeting(),
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(color: cs.onSurfaceVariant)),
                        ])),
                    IconButton(
                        tooltip:
                            _searchOpen ? 'Cerrar búsqueda' : 'Buscar planta',
                        onPressed: () => setState(() {
                              _searchOpen = !_searchOpen;
                              if (!_searchOpen) {
                                _searchCtrl.clear();
                                context.read<HomeCubit>().setSearchQuery('');
                              }
                            }),
                        icon: Icon(_searchOpen
                            ? Icons.close_rounded
                            : Icons.search_rounded)),
                  ]),
                ),
              ),
              if (_searchOpen)
                SliverToBoxAdapter(
                    child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                  child: TextField(
                      controller: _searchCtrl,
                      autofocus: true,
                      onChanged: context.read<HomeCubit>().setSearchQuery,
                      decoration: const InputDecoration(
                          hintText: 'Buscar planta o sector',
                          prefixIcon: Icon(Icons.search_rounded))),
                )),
              SliverToBoxAdapter(
                  child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: _ViveroHeroCard(
                    totalPlants: allPlants.length,
                    analyzedCount: analyzed.length,
                    avgScore: avgScore,
                    avgStatus: avgStatus,
                    urgentCount: urgentCount,
                    healthyCount: healthyCount),
              )),
              SliverToBoxAdapter(
                  child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
                child: Row(children: [
                  Expanded(
                      child: Text('Mis zonas',
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700))),
                  TextButton.icon(
                      onPressed: () => setState(() {
                            _showMapView = true;
                            _editTerrain = false;
                          }),
                      icon: const Icon(Icons.map_outlined, size: 18),
                      label: const Text('Ver mapa')),
                ]),
              )),
              SliverToBoxAdapter(
                  child: SizedBox(
                height:
                    156 + (MediaQuery.textScalerOf(context).scale(14) - 14) * 3,
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  scrollDirection: Axis.horizontal,
                  itemCount: _layout.zones.length + 1,
                  separatorBuilder: (_, __) => const SizedBox(width: 12),
                  itemBuilder: (_, i) {
                    if (i == _layout.zones.length) {
                      return _AddZoneCard(onTap: () => _openZoneDialog());
                    }
                    final zone = _layout.zones[i];
                    return _ZoneVisualCard(
                        zone: zone,
                        plantCount: allPlants
                            .where((p) =>
                                (p.location ?? '').toLowerCase() ==
                                zone.name.toLowerCase())
                            .length,
                        selected: _selectedZoneFilter == zone.name,
                        onTap: () => setState(() => _selectedZoneFilter =
                            _selectedZoneFilter == zone.name
                                ? null
                                : zone.name),
                        onLongPress: () => _openZoneDialog(existing: zone));
                  },
                ),
              )),
              SliverToBoxAdapter(
                  child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 28, 20, 12),
                child: Row(children: [
                  Expanded(
                      child: Text('Mis plantas · ${visiblePlants.length}',
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700))),
                  if (_selectedZoneFilter != null)
                    TextButton(
                        onPressed: () =>
                            setState(() => _selectedZoneFilter = null),
                        child: const Text('Ver todas')),
                ]),
              )),
              if (visiblePlants.isEmpty)
                SliverToBoxAdapter(
                    child: Padding(
                  padding: const EdgeInsets.fromLTRB(32, 36, 32, 112),
                  child: Column(children: [
                    Icon(Icons.spa_outlined, size: 44, color: cs.primary),
                    const SizedBox(height: 16),
                    Text(
                        allPlants.isEmpty
                            ? 'Empieza con tu primera planta'
                            : 'No encontramos plantas',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 8),
                    Text(
                        allPlants.isEmpty
                            ? 'Regístrala y toma una foto para conocer su estado.'
                            : 'Prueba otra búsqueda o cambia la zona seleccionada.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: cs.onSurfaceVariant)),
                  ]),
                ))
              else
                SliverPadding(
                  padding: const EdgeInsets.only(bottom: 100),
                  sliver: SliverList.builder(
                      itemCount: visiblePlants.length,
                      itemBuilder: (_, i) {
                        final plant = visiblePlants[i];
                        return PlantCardWidget(
                            key: ValueKey(plant.id),
                            plant: plant,
                            onTap: () => _openPlantDetail(context, plant),
                            onQuickAnalyze: () =>
                                _openQuickAnalyze(context, plant),
                            onDelete: () =>
                                _confirmDelete(context, plant.id, plant.name));
                      }),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSecondaryMapView(
      BuildContext context, List<PlantSummary> visiblePlants) {
    final cs = Theme.of(context).colorScheme;
    final selectedPlant =
        visiblePlants.where((p) => p.id == _selectedPlantId).firstOrNull ??
            visiblePlants.firstOrNull;
    return PopScope(
      key: const ValueKey('home_secondary_map_view'),
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          setState(() {
            _showMapView = false;
            _editTerrain = false;
          });
        }
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'Volver al resumen',
            onPressed: () => setState(() {
              _showMapView = false;
              _editTerrain = false;
            }),
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          titleSpacing: 0,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Mapa del vivero',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              Text(
                _editTerrain
                    ? 'Arrastra o redimensiona tus zonas'
                    : 'Toca un pin o un punto libre',
                style: TextStyle(
                  color: cs.onSurfaceVariant,
                  fontSize: 12,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: 'Centrar mapa',
              onPressed: () => _mapKey.currentState?.resetZoom(),
              icon: Icon(
                Icons.my_location_rounded,
                color: cs.primary,
                size: 21,
              ),
            ),
            const SizedBox(width: 4),
          ],
        ),
        body: Column(
          children: [
            // 1. Mapa a ancho y alto completo del cuerpo
            Expanded(
              child: NurseryMapWidget(
                key: _mapKey,
                fullBleed: true,
                plants: visiblePlants,
                externalEditMode: _editTerrain,
                selectedPlantId: selectedPlant?.id,
                selectedPoint: _pendingSpot,
                onPlantTap: (p) => setState(() {
                  _selectedPlantId = p.id;
                  _pendingSpot = null;
                  _pendingZoneLabel = null;
                }),
                onSpotSelected: (nx, ny, zone) => setState(() {
                  _pendingSpot = Offset(nx, ny);
                  _pendingZoneLabel = zone;
                }),
              ),
            ),

            // 2. Panel inferior integrado con el mismo tono de la app
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              decoration: BoxDecoration(
                color: Theme.of(context).scaffoldBackgroundColor,
                border: Border(
                  top: BorderSide(
                    color: cs.outlineVariant.withValues(alpha: 0.45),
                  ),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                    if (_pendingSpot != null)
                      Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: cs.primary.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              Icons.add_location_alt_rounded,
                              color: cs.primary,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _pendingZoneLabel ?? 'Punto seleccionado',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                  ),
                                ),
                                Text(
                                  'Ubicar una nueva planta aquí',
                                  style: TextStyle(
                                    color: cs.onSurfaceVariant,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          FilledButton(
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 38),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                            ),
                            onPressed: () => _openAddPlant(
                              context,
                              mapX: _pendingSpot!.dx,
                              mapY: _pendingSpot!.dy,
                              location: _pendingZoneLabel,
                            ),
                            child: const Text('Agregar'),
                          ),
                        ],
                      )
                    else if (selectedPlant != null)
                      InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => _openPlantDetail(context, selectedPlant),
                        child: Row(
                          children: [
                            Container(
                              width: 46,
                              height: 46,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: cs.primary.withValues(alpha: 0.35),
                                  width: 1.2,
                                ),
                              ),
                              child: ClipOval(
                                child: Image.asset(
                                  'assets/images/plants/trigo.jpg',
                                  width: 46,
                                  height: 46,
                                  fit: BoxFit.cover,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          selectedPlant.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w700,
                                            fontSize: 14.5,
                                          ),
                                        ),
                                      ),
                                      if (selectedPlant.latestHealthScore !=
                                          null) ...[
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 7,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(
                                              0xFF6EE7A0,
                                            ).withValues(alpha: 0.16),
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                          ),
                                          child: Text(
                                            '${selectedPlant.latestHealthScore!.toStringAsFixed(0)}%',
                                            style: const TextStyle(
                                              color: Color(0xFF6EE7A0),
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    selectedPlant.location ?? 'Sin zona',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: cs.onSurfaceVariant,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              Icons.chevron_right_rounded,
                              color: cs.onSurfaceVariant,
                            ),
                          ],
                        ),
                      )
                    else
                      Text(
                        'Toca el mapa para ubicar tu primera planta',
                        style: TextStyle(
                          color: cs.onSurfaceVariant,
                          fontSize: 12.5,
                        ),
                      ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: cs.onSurface,
                              side: BorderSide(
                                color: cs.outlineVariant,
                              ),
                              minimumSize: const Size(0, 40),
                            ),
                            onPressed: () => _openZoneDialog(),
                            icon: const Icon(Icons.add_rounded, size: 17),
                            label: const Text('Nueva zona'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton.tonalIcon(
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 40),
                              backgroundColor: _editTerrain
                                  ? cs.primary
                                  : cs.primaryContainer,
                              foregroundColor: _editTerrain
                                  ? cs.onPrimary
                                  : cs.onPrimaryContainer,
                            ),
                            onPressed: () => setState(() {
                              _editTerrain = !_editTerrain;
                              _pendingSpot = null;
                              _mapKey.currentState?.resetZoom();
                            }),
                            icon: Icon(
                              _editTerrain
                                  ? Icons.check_rounded
                                  : Icons.edit_outlined,
                              size: 17,
                            ),
                            label: Text(
                              _editTerrain ? 'Guardar' : 'Editar mapa',
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _confirmDelete(BuildContext context, int id, String name) {
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Eliminar planta'),
        content: Text('¿Eliminar "$name"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () async {
              Navigator.pop(dialogCtx);
              await context.read<HomeCubit>().deletePlant(id);
            },
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
  }
}

class _ViveroHeroCard extends StatelessWidget {
  final int totalPlants;
  final int analyzedCount;
  final double avgScore;
  final String avgStatus;
  final int urgentCount;
  final int healthyCount;

  const _ViveroHeroCard({
    required this.totalPlants,
    required this.analyzedCount,
    required this.avgScore,
    required this.avgStatus,
    required this.urgentCount,
    required this.healthyCount,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final headline = totalPlants == 0
        ? 'Tu vivero empieza aquí'
        : analyzedCount == 0
            ? 'Conoce cómo están tus plantas'
            : urgentCount > 0 || avgScore < 42
                ? 'Hay plantas que necesitan atención'
                : avgStatus == 'moderate'
                    ? 'Tu vivero necesita cuidados'
                    : 'Tus plantas van bien';
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
          color: cs.primaryContainer.withValues(alpha: .55),
          borderRadius: BorderRadius.circular(24)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('TU VIVERO HOY',
            style: TextStyle(
                color: cs.primary,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.6)),
        const SizedBox(height: 18),
        Row(children: [
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(headline,
                    style: Theme.of(context)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700, height: 1.2)),
                const SizedBox(height: 8),
                Text(
                    analyzedCount == 0
                        ? 'Una foto es el primer paso para cuidarlas mejor.'
                        : '$analyzedCount de $totalPlants plantas evaluadas',
                    style: TextStyle(color: cs.onSurfaceVariant, height: 1.4)),
              ])),
          const SizedBox(width: 16),
          if (analyzedCount > 0)
            HealthGaugeWidget(score: avgScore, status: avgStatus, size: 78)
          else
            Icon(Icons.spa_outlined, size: 48, color: cs.primary),
        ]),
        const SizedBox(height: 20),
        Wrap(spacing: 20, runSpacing: 8, children: [
          Text('$totalPlants plantas',
              style:
                  TextStyle(color: cs.onSurface, fontWeight: FontWeight.w600)),
          Text('$healthyCount en buen estado',
              style: TextStyle(color: cs.onSurfaceVariant)),
        ]),
      ]),
    );
  }
}

class _ZoneVisualCard extends StatelessWidget {
  final CustomNurseryZone zone;
  final int plantCount;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  const _ZoneVisualCard({
    required this.zone,
    required this.plantCount,
    required this.selected,
    required this.onTap,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SizedBox(
        width: 172,
        child: Material(
          color: selected ? cs.primaryContainer : cs.surface,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(
                  color: selected
                      ? cs.primary
                      : cs.outlineVariant.withValues(alpha: .5))),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
              onTap: onTap,
              onLongPress: onLongPress,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 14),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Icon(zone.type.icon, color: cs.primary),
                        const Spacer(),
                        IconButton(
                            tooltip: 'Editar ${zone.name}',
                            onPressed: onLongPress,
                            icon:
                                const Icon(Icons.more_horiz_rounded, size: 20))
                      ]),
                      const Spacer(),
                      Text(zone.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 16)),
                      const SizedBox(height: 4),
                      Text('$plantCount plantas',
                          style: TextStyle(
                              color: cs.onSurfaceVariant, fontSize: 13)),
                      Text(zone.type.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: cs.onSurfaceVariant, fontSize: 12)),
                    ]),
              )),
        ));
  }
}

class _AddZoneCard extends StatelessWidget {
  final VoidCallback onTap;
  const _AddZoneCard({required this.onTap});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SizedBox(
        width: 132,
        child: Material(
          color: cs.surface,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: cs.outlineVariant.withValues(alpha: .5))),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
              onTap: onTap,
              child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CircleAvatar(
                        backgroundColor: cs.primaryContainer,
                        child: Icon(Icons.add_rounded,
                            color: cs.onPrimaryContainer)),
                    const SizedBox(height: 12),
                    Text('Nueva zona',
                        style: TextStyle(
                            color: cs.primary, fontWeight: FontWeight.w600)),
                  ])),
        ));
  }
}

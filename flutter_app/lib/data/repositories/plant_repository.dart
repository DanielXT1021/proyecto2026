import '../../core/network/api_client.dart';
import '../../core/offline/offline_sync_service.dart';
import '../models/plant_model.dart';

class PlantSaveResult {
  final PlantSummary plant;
  final bool savedOffline;

  const PlantSaveResult({required this.plant, required this.savedOffline});
}

/// Repositorio resiliente Offline-First de plantas.
/// - Devuelve datos desde servidor y actualiza caché local para lecturas instantáneas.
/// - Si no hay conexión o el servidor no responde, opera transparentemente sobre
///   la base local y encola los cambios para sincronización diferida.
class PlantRepository {
  final _dio = ApiClient().dio;
  final _sync = OfflineSyncService.instance;

  List<PlantSummary> getCachedPlants() => _sync.getCachedPlantSummaries();

  Future<List<PlantSummary>> getPlants({bool refreshDetails = true}) async {
    try {
      final res = await _dio.get('/plants/');
      _sync.markNetworkSuccess();

      final remoteList = (res.data as List)
          .map((e) => PlantSummary.fromJson(e as Map<String, dynamic>))
          .toList();

      await _sync.replaceServerSummaries(remoteList);

      // Hidratar detalles en segundo plano para poblar el módulo de Recomendaciones y modo offline
      if (refreshDetails) {
        _hydrateDetailsInBackground(remoteList);
      }

      return _sync.getCachedPlantSummaries();
    } catch (_) {
      _sync.markNetworkFailure();
      return _sync.getCachedPlantSummaries();
    }
  }

  void _hydrateDetailsInBackground(List<PlantSummary> plants) {
    Future<void>(() async {
      for (final p in plants.take(15)) {
        if (p.imageCount == 0 && _sync.getCachedPlantDetail(p.id) != null) {
          continue;
        }
        try {
          final res = await _dio.get('/plants/${p.id}');
          final detail = Plant.fromJson(res.data as Map<String, dynamic>);
          await _sync.savePlantDetailCache(detail);
        } catch (_) {
          break;
        }
      }
    });
  }

  Future<Plant> getPlant(int id) async {
    final resolvedId = _sync.resolvePlantId(id);
    if (resolvedId < 0) {
      final local = _sync.getCachedPlantDetail(resolvedId);
      if (local != null) return local;
      throw Exception('Planta local pendiente de sincronización no encontrada.');
    }

    try {
      final res = await _dio.get('/plants/$resolvedId');
      _sync.markNetworkSuccess();
      final remotePlant = Plant.fromJson(res.data as Map<String, dynamic>);

      // Combinar capturas locales aún pendientes de subir para esta planta
      final cached = _sync.getCachedPlantDetail(resolvedId);
      final pendingLocalImages = cached?.images
              .where((img) => img.isPendingSync)
              .toList() ??
          const [];

      final merged = remotePlant.copyWith(
        images: [...pendingLocalImages, ...remotePlant.images],
        isPendingSync: pendingLocalImages.isNotEmpty,
      );

      await _sync.savePlantDetailCache(merged);
      return merged;
    } catch (_) {
      _sync.markNetworkFailure();
      final cached = _sync.getCachedPlantDetail(resolvedId);
      if (cached != null) return cached;
      rethrow;
    }
  }

  Future<PlantSaveResult> createPlantResilient({
    required String name,
    required String species,
    String? description,
    String? location,
    double? mapX,
    double? mapY,
  }) async {
    if (_sync.isOnline) {
      try {
        final res = await _dio.post(
          '/plants/',
          data: {
            'name': name,
            'species': species,
            if (description != null) 'description': description,
            if (location != null) 'location': location,
            if (mapX != null) 'map_x': mapX,
            if (mapY != null) 'map_y': mapY,
          },
        );
        _sync.markNetworkSuccess();
        final created = Plant.fromJson(res.data as Map<String, dynamic>);
        await _sync.savePlantDetailCache(created);
        return PlantSaveResult(plant: created.toSummary(), savedOffline: false);
      } catch (_) {
        _sync.markNetworkFailure();
      }
    }

    final offlineSummary = await _sync.enqueueOfflinePlantCreation(
      name: name,
      species: species,
      description: description,
      location: location,
      mapX: mapX,
      mapY: mapY,
    );
    return PlantSaveResult(plant: offlineSummary, savedOffline: true);
  }

  Future<PlantSummary> createPlant({
    required String name,
    required String species,
    String? description,
    String? location,
  }) async {
    final result = await createPlantResilient(
      name: name,
      species: species,
      description: description,
      location: location,
    );
    return result.plant;
  }

  Future<bool> deletePlant(int id) async {
    final resolvedId = _sync.resolvePlantId(id);
    if (resolvedId > 0 && _sync.isOnline) {
      try {
        await _dio.delete('/plants/$resolvedId');
        _sync.markNetworkSuccess();
        await _sync.removePlantLocallyAndQueueIfNeeded(
          resolvedId,
          enqueueRemoteDelete: false,
        );
        return false; // eliminado en línea inmediatamente
      } catch (_) {
        _sync.markNetworkFailure();
      }
    }

    await _sync.removePlantLocallyAndQueueIfNeeded(
      resolvedId,
      enqueueRemoteDelete: resolvedId > 0,
    );
    return true; // encolado sin conexión
  }
}

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/offline/offline_sync_service.dart';
import '../../../../data/repositories/plant_repository.dart';
import 'home_state.dart';

/// Cubit optimizado con patrón Stale-While-Revalidate (SWR):
/// 1. Muestra al instante la caché local en memoria (<10 ms) para evitar esperas.
/// 2. Revalida en segundo plano contra el servidor si hay red disponible.
/// 3. Escucha `OfflineSyncService` para actualizar la lista tras sincronizaciones.
class HomeCubit extends Cubit<HomeState> {
  final PlantRepository _repository;

  HomeCubit(this._repository) : super(HomeInitial()) {
    OfflineSyncService.instance.addListener(_onSyncStoreChanged);
  }

  void _onSyncStoreChanged() {
    if (isClosed) return;
    final cached = _repository.getCachedPlants();
    final cur = state;
    if (cur is HomeLoaded) {
      emit(cur.copyWith(plants: cached));
    } else if (cached.isNotEmpty) {
      emit(HomeLoaded(cached));
    }
  }

  Future<void> loadPlants({bool silent = false}) async {
    final cached = _repository.getCachedPlants();
    final cur = state;

    if (cached.isNotEmpty) {
      if (cur is HomeLoaded) {
        emit(cur.copyWith(plants: cached, isRefreshing: !silent));
      } else {
        emit(HomeLoaded(cached, isRefreshing: !silent));
      }
    } else if (!silent) {
      emit(HomeLoading());
    }

    try {
      final plants = await _repository.getPlants();
      if (isClosed) return;
      final latest = state;
      if (latest is HomeLoaded) {
        emit(latest.copyWith(plants: plants, isRefreshing: false));
      } else {
        emit(HomeLoaded(plants));
      }
    } catch (e) {
      if (isClosed) return;
      if (cached.isNotEmpty) {
        emit(HomeLoaded(cached));
      } else {
        emit(HomeError('Error al cargar plantas: $e'));
      }
    }
  }

  void setSearchQuery(String query) {
    final cur = state;
    if (cur is HomeLoaded) {
      emit(cur.copyWith(searchQuery: query));
    }
  }

  void setSpeciesFilter(String? species) {
    final cur = state;
    if (cur is HomeLoaded) {
      if (species == null || cur.selectedSpecies == species) {
        emit(cur.copyWith(clearSpecies: true));
      } else {
        emit(cur.copyWith(selectedSpecies: species));
      }
    }
  }

  Future<bool> deletePlant(int id) async {
    final queuedOffline = await _repository.deletePlant(id);
    await loadPlants(silent: true);
    return queuedOffline;
  }

  @override
  Future<void> close() {
    OfflineSyncService.instance.removeListener(_onSyncStoreChanged);
    return super.close();
  }
}

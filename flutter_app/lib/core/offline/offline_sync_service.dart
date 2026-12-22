import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../data/models/analysis_model.dart';
import '../../data/models/plant_model.dart';
import '../ai/ai_transfer_dtos.dart';
import '../ai/plant_ai_provider.dart';
import '../config/app_config.dart';
import '../config/app_settings_controller.dart';
import '../network/api_client.dart';
import 'browser_network_bridge.dart';
import 'local_binary_storage.dart';

enum SyncOperationType { createPlant, analyzeCapture, deletePlant }

class PendingSyncOperation {
  final String id;
  final SyncOperationType type;
  final Map<String, dynamic> payload;
  final DateTime createdAt;
  final int retryCount;
  final String? lastError;

  const PendingSyncOperation({
    required this.id,
    required this.type,
    required this.payload,
    required this.createdAt,
    this.retryCount = 0,
    this.lastError,
  });

  PendingSyncOperation copyWith({int? retryCount, String? lastError}) =>
      PendingSyncOperation(
        id: id,
        type: type,
        payload: payload,
        createdAt: createdAt,
        retryCount: retryCount ?? this.retryCount,
        lastError: lastError ?? this.lastError,
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type.name,
    'payload': payload,
    'created_at': createdAt.toIso8601String(),
    'retry_count': retryCount,
    if (lastError != null) 'last_error': lastError,
  };

  factory PendingSyncOperation.fromJson(Map<String, dynamic> json) =>
      PendingSyncOperation(
        id: json['id'] as String,
        type: SyncOperationType.values.firstWhere(
          (e) => e.name == json['type'],
          orElse: () => SyncOperationType.createPlant,
        ),
        payload: Map<String, dynamic>.from(json['payload'] as Map),
        createdAt: DateTime.parse(json['created_at'] as String),
        retryCount: json['retry_count'] as int? ?? 0,
        lastError: json['last_error'] as String?,
      );
}

/// Motor central resiliente Offline-First.
/// - Mantiene caché local de plantas, detalles, recomendaciones y capturas.
/// - Detecta estado Online/Offline real y notifica a toda la UI.
/// - Encola operaciones tomadas en campo sin conexión y las sincroniza en orden
///   FIFO automáticamente cuando vuelve la conectividad.
class OfflineSyncService extends ChangeNotifier {
  static final OfflineSyncService instance = OfflineSyncService._();
  OfflineSyncService._();

  static const _kPlantsSummaryCache = 'offline.plants_summary_v2';
  static const _kPlantDetailsPrefix = 'offline.plant_detail_v2_';
  static const _kPendingQueue = 'offline.pending_queue_v2';
  static const _kCompletedRecs = 'offline.completed_recommendations_v2';
  static const _kIdRemap = 'offline.temp_to_server_id_map_v2';

  final _uuid = const Uuid();
  SharedPreferences? _prefs;
  Timer? _periodicTimer;

  bool _isOnline = true;
  bool _isSyncing = false;
  DateTime? _lastSyncedAt;
  String? _lastSyncBannerMessage;

  final List<PendingSyncOperation> _queue = [];
  final Map<int, Plant> _plantDetailMemoryCache = {};
  List<PlantSummary> _summaryMemoryCache = [];
  Set<int> _completedRecommendationIds = {};
  Map<String, int> _tempIdToServerId = {};

  bool get isOnline => _isOnline;
  bool get isSyncing => _isSyncing;
  DateTime? get lastSyncedAt => _lastSyncedAt;
  String? get lastSyncBannerMessage => _lastSyncBannerMessage;
  int get pendingCount => _queue.length;
  List<PendingSyncOperation> get pendingOperations =>
      List.unmodifiable(_queue);

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    _loadFromDisk();

    _isOnline = BrowserNetworkBridge.instance.isBrowserOnline;
    BrowserNetworkBridge.instance.listenConnectivityChanges((online) {
      _setOnline(online);
      if (online && AppSettingsController.instance.autoSyncEnabled) {
        unawaited(syncPendingOperations());
      }
    });

    // Verificación inicial no bloqueante
    unawaited(_probeAndSyncIfNeeded());

    _periodicTimer?.cancel();
    _periodicTimer = Timer.periodic(AppConfig.autoSyncInterval, (_) {
      unawaited(_probeAndSyncIfNeeded());
    });
  }

  void _loadFromDisk() {
    try {
      final rawSummaries = _prefs?.getString(_kPlantsSummaryCache);
      if (rawSummaries != null) {
        final decoded = jsonDecode(rawSummaries) as List;
        _summaryMemoryCache = decoded
            .map((e) => PlantSummary.fromJson(e as Map<String, dynamic>))
            .toList();
      }
    } catch (_) {}

    try {
      final rawQueue = _prefs?.getString(_kPendingQueue);
      if (rawQueue != null) {
        final decoded = jsonDecode(rawQueue) as List;
        _queue
          ..clear()
          ..addAll(
            decoded.map(
              (e) => PendingSyncOperation.fromJson(e as Map<String, dynamic>),
            ),
          );
      }
    } catch (_) {}

    try {
      final rawDone = _prefs?.getStringList(_kCompletedRecs) ?? const [];
      _completedRecommendationIds = rawDone
          .map((e) => int.tryParse(e))
          .whereType<int>()
          .toSet();
    } catch (_) {}

    try {
      final rawRemap = _prefs?.getString(_kIdRemap);
      if (rawRemap != null) {
        final map = jsonDecode(rawRemap) as Map<String, dynamic>;
        _tempIdToServerId = map.map((k, v) => MapEntry(k, (v as num).toInt()));
      }
    } catch (_) {}
  }

  Future<void> _persistQueue() async {
    await _prefs?.setString(
      _kPendingQueue,
      jsonEncode(_queue.map((e) => e.toJson()).toList()),
    );
    notifyListeners();
  }

  Future<void> _persistSummaries() async {
    await _prefs?.setString(
      _kPlantsSummaryCache,
      jsonEncode(_summaryMemoryCache.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> savePlantDetailCache(Plant plant) async {
    _plantDetailMemoryCache[plant.id] = plant;
    await _prefs?.setString(
      '$_kPlantDetailsPrefix${plant.id}',
      jsonEncode(plant.toJson()),
    );
    _upsertSummaryFromPlant(plant);
    await _persistSummaries();
    notifyListeners();
  }

  Plant? getCachedPlantDetail(int id) {
    final resolvedId = resolvePlantId(id);
    if (_plantDetailMemoryCache.containsKey(resolvedId)) {
      return _plantDetailMemoryCache[resolvedId];
    }
    final raw = _prefs?.getString('$_kPlantDetailsPrefix$resolvedId');
    if (raw != null) {
      try {
        final plant = Plant.fromJson(jsonDecode(raw) as Map<String, dynamic>);
        _plantDetailMemoryCache[resolvedId] = plant;
        return plant;
      } catch (_) {}
    }
    return null;
  }

  List<PlantSummary> getCachedPlantSummaries() =>
      List.unmodifiable(_summaryMemoryCache);

  Future<void> replaceServerSummaries(List<PlantSummary> remoteList) async {
    // Conservar plantas locales aún pendientes de creación (id < 0)
    final localOnly = _summaryMemoryCache.where((p) => p.id < 0).toList();
    final merged = <PlantSummary>[...localOnly];

    for (final remote in remoteList) {
      final pendingOpsForPlant = _queue
          .where(
            (op) =>
                op.type == SyncOperationType.analyzeCapture &&
                resolvePlantId(op.payload['plant_id'] as int) == remote.id,
          )
          .length;

      merged.add(
        remote.copyWith(
          imageCount: remote.imageCount + pendingOpsForPlant,
          isPendingSync: pendingOpsForPlant > 0,
          pendingOperationsCount: pendingOpsForPlant,
        ),
      );
    }

    _summaryMemoryCache = merged;
    await _persistSummaries();
    notifyListeners();
  }

  int resolvePlantId(int id) => _tempIdToServerId[id.toString()] ?? id;

  void _setOnline(bool value) {
    if (_isOnline != value) {
      _isOnline = value;
      notifyListeners();
    }
  }

  void markNetworkFailure() => _setOnline(false);
  void markNetworkSuccess() => _setOnline(true);

  Future<bool> checkConnectionNow() async {
    if (!BrowserNetworkBridge.instance.isBrowserOnline) {
      _setOnline(false);
      return false;
    }
    final ok = await ApiClient().pingHealth();
    _setOnline(ok);
    return ok;
  }

  Future<void> _probeAndSyncIfNeeded() async {
    final reachable = await checkConnectionNow();
    if (reachable &&
        _queue.isNotEmpty &&
        AppSettingsController.instance.autoSyncEnabled) {
      await syncPendingOperations();
    }
  }

  /// Registra una planta localmente cuando no hay conexión y encola su creación.
  Future<PlantSummary> enqueueOfflinePlantCreation({
    required String name,
    required String species,
    String? description,
    String? location,
    double? mapX,
    double? mapY,
  }) async {
    final now = DateTime.now();
    final tempId = -(now.millisecondsSinceEpoch % 1000000000);
    final localUuid = _uuid.v4();

    final localPlant = Plant(
      id: tempId,
      name: name,
      species: species,
      description: description,
      location: location,
      mapX: mapX,
      mapY: mapY,
      createdAt: now,
      images: const [],
      isPendingSync: true,
      localTempId: localUuid,
    );

    await savePlantDetailCache(localPlant);

    _queue.add(
      PendingSyncOperation(
        id: localUuid,
        type: SyncOperationType.createPlant,
        createdAt: now,
        payload: {
          'temp_id': tempId,
          'name': name,
          'species': species,
          'description': description,
          'location': location,
          if (mapX != null) 'map_x': mapX,
          if (mapY != null) 'map_y': mapY,
          'created_at': now.toIso8601String(),
        },
      ),
    );
    await _persistQueue();
    return localPlant.toSummary();
  }

  /// Guarda una captura localmente (sin emitir un diagnóstico falso offline)
  /// y la encola para enviarse al servidor IA cuando vuelva la conexión.
  Future<void> enqueueOfflineCaptureAnalysis({
    required int plantId,
    required String plantName,
    required String species,
    required Uint8List imageBytes,
    required String fileName,
    PlantAnalysis? preliminaryAnalysis,
    CameraCaptureAssessment? telemetry,
  }) async {
    final opId = _uuid.v4();
    final blobKey = 'capture_$opId';
    await LocalBinaryStorage.instance.saveBytes(blobKey, imageBytes);

    final now = DateTime.now();
    final existingPlant =
        getCachedPlantDetail(plantId) ??
        Plant(
          id: plantId,
          name: plantName,
          species: species,
          createdAt: now,
          isPendingSync: plantId < 0,
        );

    final newPlantImage = PlantImage(
      id: -now.millisecondsSinceEpoch,
      imageFilename: fileName,
      capturedAt: now,
      source: 'offline_smart_camera',
      localImageKey: blobKey,
      isPendingSync: true,
      analysis: preliminaryAnalysis?.copyWith(
        isPendingSync: true,
        plantId: plantId,
        plantName: plantName,
        species: species,
      ),
    );

    final updatedPlant = existingPlant.copyWith(
      images: [newPlantImage, ...existingPlant.images],
    );
    await savePlantDetailCache(updatedPlant);

    _queue.add(
      PendingSyncOperation(
        id: opId,
        type: SyncOperationType.analyzeCapture,
        createdAt: now,
        payload: {
          'plant_id': plantId,
          'plant_name': plantName,
          'species': species,
          'blob_key': blobKey,
          'file_name': fileName,
          'captured_at': now.toIso8601String(),
          if (telemetry != null) 'telemetry': telemetry.toJson(),
        },
      ),
    );
    await _persistQueue();
  }

  /// Encola o aplica eliminación de planta de manera resiliente.
  Future<void> removePlantLocallyAndQueueIfNeeded(
    int plantId, {
    required bool enqueueRemoteDelete,
  }) async {
    _summaryMemoryCache.removeWhere((p) => p.id == plantId);
    _plantDetailMemoryCache.remove(plantId);
    await _prefs?.remove('$_kPlantDetailsPrefix$plantId');
    await _persistSummaries();

    // Si era una planta creada solo localmente (id < 0), basta con quitar sus tareas en cola
    if (plantId < 0) {
      _queue.removeWhere(
        (op) =>
            (op.type == SyncOperationType.createPlant &&
                op.payload['temp_id'] == plantId) ||
            (op.type == SyncOperationType.analyzeCapture &&
                op.payload['plant_id'] == plantId),
      );
      await _persistQueue();
      return;
    }

    if (enqueueRemoteDelete) {
      _queue.add(
        PendingSyncOperation(
          id: _uuid.v4(),
          type: SyncOperationType.deletePlant,
          createdAt: DateTime.now(),
          payload: {'plant_id': plantId},
        ),
      );
      await _persistQueue();
    } else {
      notifyListeners();
    }
  }

  /// Sincroniza en orden FIFO todas las operaciones tomadas sin conexión.
  Future<int> syncPendingOperations() async {
    if (_isSyncing || _queue.isEmpty) return 0;

    final online = await checkConnectionNow();
    if (!online) return 0;

    _isSyncing = true;
    _lastSyncBannerMessage = null;
    notifyListeners();

    int syncedCount = 0;
    final dio = ApiClient().dio;

    try {
      final snapshot = List<PendingSyncOperation>.from(_queue);
      for (final op in snapshot) {
        try {
          switch (op.type) {
            case SyncOperationType.createPlant:
              final tempId = op.payload['temp_id'] as int;
              final res = await dio.post(
                '/plants/',
                data: {
                  'name': op.payload['name'],
                  'species': op.payload['species'],
                  if (op.payload['description'] != null)
                    'description': op.payload['description'],
                  if (op.payload['location'] != null)
                    'location': op.payload['location'],
                  if (op.payload['map_x'] != null) 'map_x': op.payload['map_x'],
                  if (op.payload['map_y'] != null) 'map_y': op.payload['map_y'],
                },
              );
              final serverPlant = Plant.fromJson(
                res.data as Map<String, dynamic>,
              );
              _tempIdToServerId[tempId.toString()] = serverPlant.id;
              await _prefs?.setString(_kIdRemap, jsonEncode(_tempIdToServerId));

              // Limpiar entrada temporal negativa y guardar la oficial
              _summaryMemoryCache.removeWhere((p) => p.id == tempId);
              _plantDetailMemoryCache.remove(tempId);
              await _prefs?.remove('$_kPlantDetailsPrefix$tempId');
              await savePlantDetailCache(serverPlant);

              _queue.removeWhere((item) => item.id == op.id);
              syncedCount++;

            case SyncOperationType.analyzeCapture:
              final rawPlantId = op.payload['plant_id'] as int;
              final targetPlantId = resolvePlantId(rawPlantId);
              if (targetPlantId <= 0) {
                // La planta padre aún no pudo sincronizarse
                continue;
              }
              final blobKey = op.payload['blob_key'] as String;
              final bytes = await LocalBinaryStorage.instance.readBytes(blobKey);
              if (bytes == null) {
                // Si el binario ya no existe, limpiar operación huérfana
                _queue.removeWhere((item) => item.id == op.id);
                continue;
              }

              final telemetryJson =
                  op.payload['telemetry'] as Map<String, dynamic>?;
              final dto = AIAnalysisTransferRequestDto(
                transferId: op.id,
                plantId: targetPlantId,
                plantName: op.payload['plant_name'] as String? ?? 'Planta',
                species: op.payload['species'] as String? ?? 'trigo',
                imageBytes: bytes,
                fileName: op.payload['file_name'] as String? ?? 'sync.jpg',
                source: 'mobile_deferred_sync',
                capturedAt: DateTime.parse(op.payload['captured_at'] as String),
                captureTelemetry: telemetryJson != null
                    ? CameraCaptureAssessment.fromJson(telemetryJson)
                    : null,
              );

              final response = await ModularAIService.instance.primaryProvider
                  .analyze(dto);

              // Refrescar detalle oficial de la planta
              try {
                final plantRes = await dio.get('/plants/$targetPlantId');
                final refreshed = Plant.fromJson(
                  plantRes.data as Map<String, dynamic>,
                );
                await savePlantDetailCache(refreshed);
              } catch (_) {
                final cached = getCachedPlantDetail(targetPlantId);
                if (cached != null) {
                  final cleanedImages = cached.images
                      .where((img) => img.localImageKey != blobKey)
                      .toList();
                  await savePlantDetailCache(
                    cached.copyWith(
                      images: [
                        PlantImage(
                          id: response.analysis.imageId,
                          imageFilename: dto.fileName,
                          capturedAt: dto.capturedAt,
                          source: 'mobile_synced',
                          analysis: response.analysis,
                        ),
                        ...cleanedImages,
                      ],
                    ),
                  );
                }
              }

              await LocalBinaryStorage.instance.deleteBytes(blobKey);
              _queue.removeWhere((item) => item.id == op.id);
              syncedCount++;

            case SyncOperationType.deletePlant:
              final pid = resolvePlantId(op.payload['plant_id'] as int);
              if (pid > 0) {
                try {
                  await dio.delete('/plants/$pid');
                } catch (_) {}
              }
              _queue.removeWhere((item) => item.id == op.id);
              syncedCount++;
          }
        } catch (err) {
          final idx = _queue.indexWhere((item) => item.id == op.id);
          if (idx != -1) {
            final nextRetry = _queue[idx].retryCount + 1;
            if (nextRetry > AppConfig.maxSyncRetries) {
              _queue[idx] = _queue[idx].copyWith(
                retryCount: nextRetry,
                lastError: 'Reintento pospuesto: $err',
              );
            } else {
              _queue[idx] = _queue[idx].copyWith(
                retryCount: nextRetry,
                lastError: '$err',
              );
            }
          }
          markNetworkFailure();
          break;
        }
      }

      if (syncedCount > 0) {
        _lastSyncedAt = DateTime.now();
        _lastSyncBannerMessage =
            'Se sincronizaron $syncedCount registro(s) pendientes con éxito.';
      }
      await _persistQueue();
      await _persistSummaries();
    } finally {
      _isSyncing = false;
      notifyListeners();
    }

    return syncedCount;
  }

  void clearBannerMessage() {
    _lastSyncBannerMessage = null;
    notifyListeners();
  }

  // ── Gestión de estado de Recomendaciones y Riegos aplicados (Online/Offline) ─
  bool isRecommendationCompleted(int recommendationId) =>
      _completedRecommendationIds.contains(recommendationId);

  Future<void> toggleRecommendationCompleted(int recommendationId) async {
    if (_completedRecommendationIds.contains(recommendationId)) {
      _completedRecommendationIds.remove(recommendationId);
    } else {
      _completedRecommendationIds.add(recommendationId);
    }
    await _prefs?.setStringList(
      _kCompletedRecs,
      _completedRecommendationIds.map((e) => e.toString()).toList(),
    );
    notifyListeners();
  }

  /// Reúne todas las recomendaciones más recientes de las plantas en caché
  /// (tanto sincronizadas como tomadas offline) para el nuevo módulo dedicado.
  List<PlantAnalysis> getAllActivePlantAnalysesWithRecommendations() {
    final results = <PlantAnalysis>[];
    for (final summary in _summaryMemoryCache) {
      final detail = getCachedPlantDetail(summary.id);
      if (detail == null || detail.images.isEmpty) continue;

      final sortedImgs = [...detail.images]
        ..sort((a, b) => b.capturedAt.compareTo(a.capturedAt));
      for (final img in sortedImgs) {
        final analysis = img.analysis;
        if (analysis != null && analysis.recommendation != null) {
          final done = isRecommendationCompleted(analysis.recommendation!.id);
          results.add(
            analysis.copyWith(
              plantId: detail.id,
              plantName: detail.name,
              species: detail.species,
              isPendingSync: detail.isPendingSync || img.isPendingSync,
              recommendation: analysis.recommendation!.copyWith(
                isCompleted: done,
              ),
            ),
          );
          break; // Última recomendación vigente por planta
        }
      }
    }

    int urgencyRank(String u) => switch (u) {
      'immediate' => 0,
      'soon' => 1,
      'normal' => 2,
      _ => 3,
    };

    results.sort((a, b) {
      final aDone = a.recommendation?.isCompleted ?? false;
      final bDone = b.recommendation?.isCompleted ?? false;
      if (aDone != bDone) return aDone ? 1 : -1;
      final rA = urgencyRank(a.recommendation?.urgency ?? 'normal');
      final rB = urgencyRank(b.recommendation?.urgency ?? 'normal');
      if (rA != rB) return rA.compareTo(rB);
      return a.healthScore.compareTo(b.healthScore);
    });

    return results;
  }

  void _upsertSummaryFromPlant(Plant plant) {
    final summary = plant.toSummary();
    final idx = _summaryMemoryCache.indexWhere((p) => p.id == plant.id);
    if (idx >= 0) {
      _summaryMemoryCache[idx] = summary;
    } else {
      _summaryMemoryCache = [summary, ..._summaryMemoryCache];
    }
  }

  @override
  void dispose() {
    _periodicTimer?.cancel();
    super.dispose();
  }
}

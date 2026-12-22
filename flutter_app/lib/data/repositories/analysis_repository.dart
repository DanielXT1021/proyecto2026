import 'dart:typed_data';

import 'package:uuid/uuid.dart';

import '../../core/ai/ai_transfer_dtos.dart';
import '../../core/ai/plant_ai_provider.dart';
import '../../core/config/app_config.dart';
import '../../core/config/app_settings_controller.dart';
import '../../core/network/api_client.dart';
import '../../core/offline/offline_sync_service.dart';
import '../models/analysis_model.dart';
import '../models/plant_model.dart';

class AnalysisSubmissionResult {
  final PlantAnalysis analysis;
  final bool queuedForSync;
  final String providerLabel;
  final int inferenceMs;

  const AnalysisSubmissionResult({
    required this.analysis,
    required this.queuedForSync,
    required this.providerLabel,
    required this.inferenceMs,
  });
}

/// Repositorio modular de análisis que opera íntegramente mediante DTOs de
/// transferencia (`AIAnalysisTransferRequestDto`) y soporta ejecución sin conexión
/// con encolado automático para envío cuando regrese internet.
class AnalysisRepository {
  final _dio = ApiClient().dio;
  final _sync = OfflineSyncService.instance;
  final _uuid = const Uuid();

  Future<AnalysisSubmissionResult> analyzeCapture({
    required int plantId,
    required String plantName,
    required String species,
    required Uint8List imageBytes,
    required String fileName,
    CameraCaptureAssessment? captureTelemetry,
    String source = 'mobile_smart_camera',
  }) async {
    final resolvedPlantId = _sync.resolvePlantId(plantId);
    final transferDto = AIAnalysisTransferRequestDto(
      transferId: _uuid.v4(),
      plantId: resolvedPlantId,
      plantName: plantName,
      species: species,
      imageBytes: imageBytes,
      fileName: fileName,
      source: source,
      capturedAt: DateTime.now(),
      captureTelemetry: captureTelemetry,
    );

    final response = await ModularAIService.instance.executeTransfer(
      transferDto,
      isCurrentlyOnline: _sync.isOnline,
      allowOfflineFallback: true,
    );

    final isLocalOnlySetting =
        AppSettingsController.instance.aiMode == AIProviderMode.localOnly;

    if (response.isOfflineFallback) {
      if (!isLocalOnlySetting) {
        _sync.markNetworkFailure();
        await _sync.enqueueOfflineCaptureAnalysis(
          plantId: resolvedPlantId,
          plantName: plantName,
          species: species,
          imageBytes: imageBytes,
          fileName: fileName,
          preliminaryAnalysis: response.analysis,
          telemetry: captureTelemetry,
        );
      }

      return AnalysisSubmissionResult(
        analysis: response.analysis,
        queuedForSync: !isLocalOnlySetting,
        providerLabel: response.modelIdentifier,
        inferenceMs: response.inferenceTimeMs,
      );
    }

    _sync.markNetworkSuccess();

    // Actualizar caché local de la planta tras análisis remoto exitoso
    try {
      final plantRes = await _dio.get('/plants/$resolvedPlantId');
      final raw = plantRes.data as Map<String, dynamic>;
      // Conservar telemetría de cámara en el último análisis cacheado
      await _sync.savePlantDetailCache(
        _attachTelemetryToLatest(raw, response.analysis),
      );
    } catch (_) {}

    return AnalysisSubmissionResult(
      analysis: response.analysis,
      queuedForSync: false,
      providerLabel: response.modelIdentifier,
      inferenceMs: response.inferenceTimeMs,
    );
  }

  Future<List<PlantAnalysis>> getPlantHistory(int plantId) async {
    final resolved = _sync.resolvePlantId(plantId);
    if (resolved > 0 && _sync.isOnline) {
      try {
        final res = await _dio.get('/analysis/plant/$resolved');
        _sync.markNetworkSuccess();
        return (res.data as List)
            .map((e) => PlantAnalysis.fromJson(e as Map<String, dynamic>))
            .toList();
      } catch (_) {
        _sync.markNetworkFailure();
      }
    }

    final cached = _sync.getCachedPlantDetail(resolved);
    if (cached == null) return const [];
    return cached.images
        .map((img) => img.analysis)
        .whereType<PlantAnalysis>()
        .toList();
  }

  Plant _attachTelemetryToLatest(
    Map<String, dynamic> plantJson,
    PlantAnalysis enriched,
  ) {
    final images = (plantJson['images'] as List? ?? []).map((rawImg) {
      final map = Map<String, dynamic>.from(rawImg as Map);
      if (map['id'] == enriched.imageId && enriched.captureAssessment != null) {
        final analysisMap = Map<String, dynamic>.from(
          (map['analysis'] as Map?) ?? {},
        );
        analysisMap['capture_assessment'] =
            enriched.captureAssessment!.toJson();
        analysisMap['model_source'] = enriched.modelSource;
        map['analysis'] = analysisMap;
      }
      return map;
    }).toList();

    final copy = Map<String, dynamic>.from(plantJson);
    copy['images'] = images;
    return Plant.fromJson(copy);
  }
}

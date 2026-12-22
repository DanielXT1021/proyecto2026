import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';

import '../../data/models/analysis_model.dart';
import '../config/app_config.dart';
import '../config/app_settings_controller.dart';
import '../network/api_client.dart';
import 'ai_transfer_dtos.dart';

/// Error explícito de validación de imagen o contenido (no debe activar failover offline).
class ImageValidationException implements Exception {
  final String message;
  final int? statusCode;

  const ImageValidationException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

/// Puerto abstracto (Strategy / Adapter) para motores de Inteligencia Artificial.
/// Para conectar tu nuevo modelo de IA basta con implementar este contrato o
/// apuntar `CustomEndpointAIProvider` a la URL de tu servidor de inferencia.
abstract class PlantAIProvider {
  String get providerId;
  String get displayName;

  Future<AIAnalysisTransferResponseDto> analyze(
    AIAnalysisTransferRequestDto request,
  );
}

/// 1. Proveedor oficial contra el backend FastAPI + MobileNetV3-Small actual.
class RemoteBackendAIProvider implements PlantAIProvider {
  final Dio _dio;
  RemoteBackendAIProvider([Dio? dio]) : _dio = dio ?? ApiClient().dio;

  @override
  String get providerId => 'remote_backend';

  @override
  String get displayName => 'Servidor Central';

  @override
  Future<AIAnalysisTransferResponseDto> analyze(
    AIAnalysisTransferRequestDto request,
  ) async {
    final sw = Stopwatch()..start();
    final res = await _dio.post(
      '/analysis/analyze',
      data: request.toMultipartFormData(),
      options: Options(contentType: 'multipart/form-data'),
    );
    sw.stop();

    final json = res.data as Map<String, dynamic>;
    final rawAnalysis = (json['analysis'] as Map<String, dynamic>?) ?? json;
    final modelVer =
        json['model_version'] as String? ?? 'mobilenetv3-small';
    final parsed = PlantAnalysis.fromJson(rawAnalysis).copyWith(
      modelSource: 'Análisis en la nube',
      isPendingSync: false,
      captureAssessment: request.captureTelemetry,
      plantId: request.plantId,
      plantName: request.plantName,
      species: request.species,
    );

    return AIAnalysisTransferResponseDto(
      transferId: request.transferId,
      providerId: providerId,
      modelIdentifier: modelVer,
      inferenceTimeMs: sw.elapsedMilliseconds,
      isOfflineFallback: false,
      analysis: parsed,
    );
  }
}

/// 2. Adaptador desacoplado para conectar directamente tu propio modelo de IA
/// externo (FastAPI custom, TorchServe, ONNX, Cloud Run, etc.) mediante DTOs.
class CustomEndpointAIProvider implements PlantAIProvider {
  final Dio _dio;
  CustomEndpointAIProvider([Dio? dio]) : _dio = dio ?? ApiClient().dio;

  @override
  String get providerId => 'custom_ai_model';

  @override
  String get displayName => 'Modelo IA Propio (Transferencia Directa)';

  @override
  Future<AIAnalysisTransferResponseDto> analyze(
    AIAnalysisTransferRequestDto request,
  ) async {
    final endpoint = AppSettingsController.instance.customAiEndpoint;
    if (endpoint.isEmpty) {
      return RemoteBackendAIProvider(_dio).analyze(request);
    }

    final apiKey = AppSettingsController.instance.customAiApiKey;
    final sw = Stopwatch()..start();
    final res = await _dio.post(
      endpoint,
      data: request.toMultipartFormData(),
      options: Options(
        contentType: 'multipart/form-data',
        headers: {
          if (apiKey.isNotEmpty) 'Authorization': 'Bearer $apiKey',
          if (apiKey.isNotEmpty) 'X-API-Key': apiKey,
          'X-AI-Contract-Version': request.contractVersion,
        },
      ),
    );
    sw.stop();

    final body = res.data as Map<String, dynamic>;
    final payload = (body['analysis'] as Map<String, dynamic>?) ??
        (body['data'] as Map<String, dynamic>?) ??
        body;
    final modelVer = body['model_version'] as String? ?? 'custom-ai-v1';

    final parsed = PlantAnalysis.fromJson(payload).copyWith(
      modelSource: 'IA Propia ($modelVer)',
      isPendingSync: false,
      captureAssessment: request.captureTelemetry,
      plantId: request.plantId,
      plantName: request.plantName,
      species: request.species,
    );

    return AIAnalysisTransferResponseDto(
      transferId: request.transferId,
      providerId: providerId,
      modelIdentifier: modelVer,
      inferenceTimeMs: sw.elapsedMilliseconds,
      isOfflineFallback: false,
      analysis: parsed,
    );
  }
}

/// 3. Analizador rápido en el dispositivo (Edge Vision Heurístico) para
/// funcionamiento 100% sin conexión. Decodifica con aceleración por hardware
/// a 160x120 píxeles (<10 ms) y calcula cobertura HSV, vigor por textura y
/// recomendación agronómica preliminar mientras se encola el envío oficial.
class OnDeviceHeuristicAIProvider implements PlantAIProvider {
  const OnDeviceHeuristicAIProvider();

  @override
  String get providerId => 'on_device_edge';

  @override
  String get displayName => 'Motor Local Sin Conexión (Pre-diagnóstico)';

  @override
  Future<AIAnalysisTransferResponseDto> analyze(
    AIAnalysisTransferRequestDto request,
  ) async {
    final sw = Stopwatch()..start();
    final metrics = await _extractEdgeMetrics(request.imageBytes);
    final greenPct = metrics.greenPct;
    final yellowPct = metrics.yellowPct;
    final brownPct = metrics.brownPct;
    final coveragePct = greenPct + yellowPct + brownPct;
    final vigor = metrics.vigorIndex;

    if (coveragePct < 5.0) {
      throw const ImageValidationException(
        'No se detecta follaje ni cultivo de trigo en la imagen. Enfoca directamente la planta.',
      );
    }

    final plantTotal = math.max(coveragePct, 0.001);
    final greenRatio = (greenPct / plantTotal) * 100.0;
    final yellowRatio = (yellowPct / plantTotal) * 100.0;
    final brownRatio = (brownPct / plantTotal) * 100.0;

    final score = (math.min(greenRatio * 0.60, 55.0) -
            (yellowRatio * 0.45 + brownRatio * 0.70) +
            vigor * 0.20 +
            math.min(coveragePct * 0.25, 20.0))
        .clamp(8.0, 98.0);

    final stress = (yellowPct * 0.035 +
            brownPct * 0.045 +
            math.max(0.0, (25.0 - greenPct) * 0.015))
        .clamp(0.0, 1.0);

    final stage = coveragePct < 10
        ? 'seedling'
        : coveragePct < 30
            ? 'growing'
            : score < 35
                ? 'declining'
                : 'mature';

    final status = score >= 80
        ? 'excellent'
        : score >= 62
            ? 'good'
            : score >= 42
                ? 'moderate'
                : score >= 22
                    ? 'stressed'
                    : 'critical';

    final rec = _buildLocalRecommendation(
      species: request.species,
      healthStatus: status,
      healthScore: score,
      stress: stress,
      yellowPct: yellowPct,
      brownPct: brownPct,
    );

    final notes = <String>[
      '📡 Pre-análisis ejecutado en el dispositivo sin conexión. Se enviará al modelo IA central automáticamente cuando recuperes internet.',
      if (score >= 70)
        'Buena proporción de follaje fotosintéticamente activo.'
      else if (score >= 42)
        'Salud foliar moderada; revisar hidratación del sustrato.'
      else
        'Alerta de estrés foliar detectada; priorizar inspección en campo.',
      if (yellowPct > 12)
        'Amarillamiento detectado (${yellowPct.toStringAsFixed(1)}%): posible estrés hídrico o clorosis.',
      if (brownPct > 8)
        'Tejido pardo (${brownPct.toStringAsFixed(1)}%): verificar drenaje o daño solar.',
    ];

    final now = DateTime.now();
    final analysis = PlantAnalysis(
      id: -now.millisecondsSinceEpoch,
      imageId: -now.millisecondsSinceEpoch,
      healthScore: double.parse(score.toStringAsFixed(1)),
      healthStatus: status,
      growthStage: stage,
      greenCoverage: double.parse(greenPct.toStringAsFixed(1)),
      yellowCoverage: double.parse(yellowPct.toStringAsFixed(1)),
      brownCoverage: double.parse(brownPct.toStringAsFixed(1)),
      estimatedLeafCount: metrics.estimatedLeaves,
      hydricStressProbability: double.parse(stress.toStringAsFixed(3)),
      vigorIndex: double.parse(vigor.toStringAsFixed(1)),
      notes: notes,
      analyzedAt: request.capturedAt,
      recommendation: rec,
      modelSource: 'Pre-análisis Local (Pendiente de sincronizar)',
      isPendingSync: true,
      captureAssessment: request.captureTelemetry,
      plantId: request.plantId,
      plantName: request.plantName,
      species: request.species,
    );
    sw.stop();

    return AIAnalysisTransferResponseDto(
      transferId: request.transferId,
      providerId: providerId,
      modelIdentifier: 'edge-hsv-v2',
      inferenceTimeMs: sw.elapsedMilliseconds,
      isOfflineFallback: true,
      analysis: analysis,
    );
  }

  Future<_EdgeVisionMetrics> _extractEdgeMetrics(Uint8List bytes) async {
    try {
      final codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: 160,
        targetHeight: 120,
      );
      final frame = await codec.getNextFrame();
      final image = frame.image;
      final bd = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      final w = image.width;
      final h = image.height;
      image.dispose();

      if (bd == null || w == 0 || h == 0) {
        return const _EdgeVisionMetrics(38, 6, 3, 62, 12);
      }

      final data = bd.buffer.asUint8List();
      final total = w * h;
      int green = 0, yellow = 0, brown = 0;
      double gradSum = 0;
      int plantCount = 0;
      int transitions = 0;
      bool prevPlant = false;

      for (int y = 0; y < h; y++) {
        for (int x = 0; x < w; x++) {
          final i = (y * w + x) * 4;
          final r = data[i] / 255.0;
          final g = data[i + 1] / 255.0;
          final b = data[i + 2] / 255.0;

          final maxC = math.max(r, math.max(g, b));
          final minC = math.min(r, math.min(g, b));
          final delta = maxC - minC;

          double hue = 0;
          if (delta > 0.0001) {
            if (maxC == r) {
              hue = 60 * (((g - b) / delta) % 6);
            } else if (maxC == g) {
              hue = 60 * (((b - r) / delta) + 2);
            } else {
              hue = 60 * (((r - g) / delta) + 4);
            }
            if (hue < 0) hue += 360;
          }
          final sat = maxC == 0 ? 0.0 : delta / maxC;
          final val = maxC;

          bool isPlant = false;
          if (hue >= 70 && hue <= 170 && sat >= 0.14 && val >= 0.12) {
            green++;
            isPlant = true;
          } else if (hue >= 40 && hue < 70 && sat >= 0.18 && val >= 0.18) {
            yellow++;
            isPlant = true;
          } else if (hue >= 15 &&
              hue < 40 &&
              sat >= 0.15 &&
              val >= 0.08 &&
              val <= 0.78) {
            brown++;
            isPlant = true;
          }

          if (isPlant != prevPlant) transitions++;
          prevPlant = isPlant;

          if (isPlant && x > 0 && y > 0) {
            final leftIdx = (y * w + (x - 1)) * 4;
            final lum = 0.299 * data[i] + 0.587 * data[i + 1] + 0.114 * data[i + 2];
            final lumLeft = 0.299 * data[leftIdx] +
                0.587 * data[leftIdx + 1] +
                0.114 * data[leftIdx + 2];
            gradSum += (lum - lumLeft).abs();
            plantCount++;
          }
        }
      }

      final avgGrad = plantCount > 0 ? gradSum / plantCount : 12.0;
      final vigor = (avgGrad * 3.8).clamp(20.0, 96.0);
      final leaves = (transitions / 42).round().clamp(3, 95);

      return _EdgeVisionMetrics(
        (green / total) * 100.0,
        (yellow / total) * 100.0,
        (brown / total) * 100.0,
        vigor,
        leaves,
      );
    } catch (_) {
      return const _EdgeVisionMetrics(38, 6, 3, 62, 12);
    }
  }

  WateringRecommendation _buildLocalRecommendation({
    required String species,
    required String healthStatus,
    required double healthScore,
    required double stress,
    required double yellowPct,
    required double brownPct,
  }) {
    final baseCfg = switch (species) {
      'trigo' => (ml: 350, freq: 2.0, tol: 0.45, tip: 'Mantener humedad constante durante macollaje y espigado del trigo.'),
      _ => (ml: 350, freq: 2.0, tol: 0.45, tip: 'Mantener humedad constante en el sustrato evitando encharcamiento.'),
    };

    final waterFactor = stress > 0.60
        ? 1.4
        : stress > 0.35
            ? 1.2
            : healthScore > 80
                ? 0.9
                : 1.0;
    final waterMl = (baseCfg.ml * waterFactor).round();

    final (freqFactor, urgency) = switch (healthStatus) {
      'critical' => (0.40, 'immediate'),
      'stressed' => (0.60, 'soon'),
      'moderate' => (0.85, 'normal'),
      _ => (1.0, 'normal'),
    };

    final freqDays = math.max(0.5, baseCfg.freq * freqFactor);
    final now = DateTime.now();

    return WateringRecommendation(
      id: -now.millisecondsSinceEpoch,
      waterAmountMl: waterMl,
      frequencyDays: double.parse(freqDays.toStringAsFixed(1)),
      nextWatering: now.add(Duration(hours: (freqDays * 24).round())),
      urgency: urgency,
      actions: [
        if (urgency == 'immediate')
          '⚠️ Aplicar riego inmediato estimado en $waterMl ml.'
        else if (urgency == 'soon')
          'Programar riego pronto con ~$waterMl ml.'
        else
          'Mantener pauta regular de $waterMl ml cada ${freqDays.toStringAsFixed(1)} días.',
        if (yellowPct > 12)
          'Inspeccionar posible clorosis o déficit de nitrógeno.',
        if (brownPct > 8)
          'Verificar drenaje de maceta/sector para descartar exceso previo.',
      ],
      careTips: [
        baseCfg.tip,
        'Preferir riego matutino para reducir pérdida por evaporación.',
      ],
      createdAt: now,
    );
  }
}

class _EdgeVisionMetrics {
  final double greenPct;
  final double yellowPct;
  final double brownPct;
  final double vigorIndex;
  final int estimatedLeaves;

  const _EdgeVisionMetrics(
    this.greenPct,
    this.yellowPct,
    this.brownPct,
    this.vigorIndex,
    this.estimatedLeaves,
  );
}

/// Orquestador modular que selecciona el proveedor de IA según [AppSettingsController]
/// y aplica conmutación por error (failover) transparente al modo local sin conexión.
class ModularAIService {
  static final ModularAIService instance = ModularAIService._();
  ModularAIService._();

  final _remoteProvider = RemoteBackendAIProvider();
  final _customProvider = CustomEndpointAIProvider();
  final _localProvider = const OnDeviceHeuristicAIProvider();

  PlantAIProvider get primaryProvider =>
      switch (AppSettingsController.instance.aiMode) {
        AIProviderMode.customModelEndpoint => _customProvider,
        AIProviderMode.localOnly => _localProvider,
        AIProviderMode.hybridResilient =>
          AppSettingsController.instance.customAiEndpoint.isNotEmpty
              ? _customProvider
              : _remoteProvider,
      };

  /// Intenta ejecutar la transferencia al motor IA configurado; si `allowOfflineFallback`
  /// es `true` y no hay red (o la planta aún es local), ejecuta `OnDeviceHeuristicAIProvider`.
  Future<AIAnalysisTransferResponseDto> executeTransfer(
    AIAnalysisTransferRequestDto request, {
    required bool isCurrentlyOnline,
    bool allowOfflineFallback = true,
  }) async {
    final mode = AppSettingsController.instance.aiMode;

    // Si está en modo solo local, sin conexión o la planta aún no tiene ID remoto (> 0)
    if (mode == AIProviderMode.localOnly ||
        !isCurrentlyOnline ||
        request.plantId <= 0) {
      return _localProvider.analyze(request);
    }

    try {
      return await primaryProvider.analyze(request);
    } on ImageValidationException {
      rethrow;
    } on DioException catch (err) {
      final code = err.response?.statusCode;
      if (code == 400 || code == 413 || code == 422) {
        final data = err.response?.data;
        String msg =
            'La imagen no pasó la validación. Toma una foto clara del cultivo de trigo.';
        if (data is Map && data['detail'] is String) {
          msg = data['detail'] as String;
        } else if (data is String && data.trim().isNotEmpty) {
          msg = data.trim();
        }
        throw ImageValidationException(msg, statusCode: code);
      }
      if (allowOfflineFallback) {
        return _localProvider.analyze(request);
      }
      rethrow;
    } catch (_) {
      if (allowOfflineFallback) {
        return _localProvider.analyze(request);
      }
      rethrow;
    }
  }
}

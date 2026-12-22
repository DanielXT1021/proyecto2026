import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../data/models/analysis_model.dart';
import '../config/app_config.dart';

/// ============================================================================
/// CONTRATOS DE TRANSFERENCIA DE DATOS (DTOs) PARA EL MOTOR DE IA MODULAR
/// ============================================================================
/// Diseñados para desacoplar completamente la interfaz móvil/PWA de cualquier
/// motor de inferencia (FastAPI actual, microservicio PyTorch/MobileNetV3,
/// TensorFlow Serving, ONNX Runtime o inferencia local en el borde).

class AIAnalysisTransferRequestDto {
  final String transferId;
  final String contractVersion;
  final int plantId;
  final String plantName;
  final String species;
  final Uint8List imageBytes;
  final String fileName;
  final String source;
  final DateTime capturedAt;
  final CameraCaptureAssessment? captureTelemetry;

  const AIAnalysisTransferRequestDto({
    required this.transferId,
    this.contractVersion = AppConfig.aiTransferContractVersion,
    required this.plantId,
    required this.plantName,
    required this.species,
    required this.imageBytes,
    required this.fileName,
    this.source = 'mobile_smart_camera',
    required this.capturedAt,
    this.captureTelemetry,
  });

  /// Metadatos estructurados JSON enviados junto a la imagen para que tu futuro
  /// modelo de IA aproveche especie, inclinación de cámara y calidad óptica.
  Map<String, dynamic> toMetadataJson() => {
    'transfer_id': transferId,
    'contract_version': contractVersion,
    'plant_id': plantId,
    'plant_name': plantName,
    'species': species,
    'source': source,
    'captured_at': capturedAt.toUtc().toIso8601String(),
    if (captureTelemetry != null) 'camera_telemetry': captureTelemetry!.toJson(),
  };

  /// Construye un `FormData` estándar multiparte compatible tanto con el backend
  /// FastAPI actual como con pasarelas de inferencia de visión computacional.
  FormData toMultipartFormData() {
    final safeName = fileName.isNotEmpty ? fileName : 'capture_$transferId.jpg';
    return FormData.fromMap({
      'file': MultipartFile.fromBytes(
        imageBytes,
        filename: safeName,
      ),
      'plant_id': plantId.toString(),
      'species': species,
      'source': source,
      'camera_telemetry': jsonEncode(captureTelemetry?.toJson() ?? {}),
      'transfer_metadata': jsonEncode(toMetadataJson()),
    });
  }
}

class AIAnalysisTransferResponseDto {
  final String transferId;
  final String providerId;
  final String modelIdentifier;
  final int inferenceTimeMs;
  final bool isOfflineFallback;
  final PlantAnalysis analysis;

  const AIAnalysisTransferResponseDto({
    required this.transferId,
    required this.providerId,
    required this.modelIdentifier,
    required this.inferenceTimeMs,
    required this.isOfflineFallback,
    required this.analysis,
  });
}

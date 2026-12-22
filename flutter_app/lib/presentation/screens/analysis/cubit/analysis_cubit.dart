import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/ai/plant_ai_provider.dart';
import '../../../../core/config/app_config.dart';
import '../../../../core/validation/image_file_validator.dart';
import '../../../../data/repositories/analysis_repository.dart';
import '../../../../modules/smart_camera/sensors/tilt_sensor_bridge.dart';
import '../../../../modules/smart_camera/services/image_inclination_analyzer.dart';
import '../../../../modules/smart_camera/widgets/smart_live_camera_view.dart';
import 'analysis_state.dart';

class AnalysisCubit extends Cubit<AnalysisState> {
  final AnalysisRepository _repository;
  final String species;
  final ImagePicker _picker = ImagePicker();
  final ImageInclinationAnalyzer _inclinationAnalyzer =
      const ImageInclinationAnalyzer();
  late final TiltSensorBridge _sensorBridge;
  StreamSubscription<DeviceTiltReading>? _tiltSub;

  DeviceTiltReading _latestTilt = const DeviceTiltReading(
    pitchDegrees: 50,
    rollDegrees: 0,
    hasHardwareSensor: false,
  );

  AnalysisCubit(
    this._repository, {
    required this.species,
    SmartCameraCapturePayload? preCapturedPayload,
  }) : super(
         preCapturedPayload != null
             ? AnalysisImageSelected(
                 imageBytes: preCapturedPayload.imageBytes,
                 fileName: preCapturedPayload.fileName,
                 captureAssessment: preCapturedPayload.assessment,
               )
             : AnalysisInitial(
                 tiltReading: DeviceTiltReading(
                   pitchDegrees: AppConfig.tiltRuleForSpecies(
                     species,
                   ).optimalPitchDeg,
                   rollDegrees: 0,
                   hasHardwareSensor: false,
                 ),
               ),
       ) {
    _latestTilt = state.tiltReading;
    _sensorBridge = TiltSensorBridge.create();
    _tiltSub = _sensorBridge.readings.listen((reading) {
      if (isClosed) return;
      _latestTilt = reading;
    });
  }

  /// Recibe directamente la captura y telemetría referenciada al objeto
  /// provenientes del visor inteligente en vivo [SmartLiveCameraView].
  void acceptLiveSmartCapture(SmartCameraCapturePayload payload) {
    if (isClosed) return;
    emit(
      AnalysisImageSelected(
        imageBytes: payload.imageBytes,
        fileName: payload.fileName,
        captureAssessment: payload.assessment,
        tiltReading: _latestTilt,
      ),
    );
  }

  Future<void> pickFromGallery() async {
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: AppConfig.captureJpegQuality,
        maxWidth: AppConfig.captureMaxDimension,
        maxHeight: AppConfig.captureMaxDimension,
      );
      if (picked == null || isClosed) return;

      emit(AnalysisEvaluatingCapture(tiltReading: _latestTilt));
      final bytes = await picked.readAsBytes();
      final validation = await ImageFileValidator.validateForPlantAnalysis(
        bytes,
        fileName: picked.name,
      );
      if (!validation.isValid) {
        if (!isClosed) {
          emit(
            AnalysisError(
              validation.errorMessage ??
                  'El archivo seleccionado no es una imagen válida.',
              tiltReading: _latestTilt,
            ),
          );
        }
        return;
      }
      final assessment = await _inclinationAnalyzer.evaluateImage(
        imageBytes: bytes,
        species: species,
      );

      if (isClosed) return;
      emit(
        AnalysisImageSelected(
          imageBytes: bytes,
          fileName: picked.name.isNotEmpty ? picked.name : 'gallery.jpg',
          captureAssessment: assessment,
          tiltReading: _latestTilt,
        ),
      );
    } catch (e) {
      if (!isClosed) {
        emit(
          AnalysisError(
            'No se pudo cargar la imagen desde galería: $e',
            tiltReading: _latestTilt,
          ),
        );
      }
    }
  }

  Future<void> analyze({
    required int plantId,
    required String plantName,
  }) async {
    final current = state;
    if (current is! AnalysisImageSelected) return;

    emit(
      AnalysisLoading(
        imageBytes: current.imageBytes,
        captureAssessment: current.captureAssessment,
        tiltReading: _latestTilt,
      ),
    );

    try {
      final preCheck = await ImageFileValidator.validateForPlantAnalysis(
        current.imageBytes,
        fileName: current.fileName,
      );
      if (!preCheck.isValid) {
        if (!isClosed) {
          emit(
            AnalysisError(
              preCheck.errorMessage ??
                  'La imagen no contiene una planta válida para analizar.',
              tiltReading: _latestTilt,
            ),
          );
        }
        return;
      }

      final res = await _repository.analyzeCapture(
        plantId: plantId,
        plantName: plantName,
        species: species,
        imageBytes: current.imageBytes,
        fileName: current.fileName,
        captureTelemetry: current.captureAssessment,
      );

      if (isClosed) return;
      if (res.queuedForSync || res.analysis == null) {
        emit(
          AnalysisQueuedOffline(
            imageBytes: current.imageBytes,
            plantName: plantName,
            message:
                'Sin conexión a internet. Tu foto quedó guardada y cuando vuelvas a tener conexión se realizará el análisis correspondiente.',
            tiltReading: _latestTilt,
          ),
        );
        return;
      }

      emit(
        AnalysisSuccess(
          analysis: res.analysis!,
          imageBytes: current.imageBytes,
          queuedOffline: false,
          providerLabel: res.providerLabel,
          inferenceMs: res.inferenceMs,
          tiltReading: _latestTilt,
        ),
      );
    } on ImageValidationException catch (e) {
      if (!isClosed) {
        emit(
          AnalysisError(
            e.message,
            tiltReading: _latestTilt,
          ),
        );
      }
    } catch (e) {
      if (!isClosed) {
        emit(
          AnalysisError(
            'Error al procesar la imagen: $e',
            tiltReading: _latestTilt,
          ),
        );
      }
    }
  }

  void reset() => emit(AnalysisInitial(tiltReading: _latestTilt));

  @override
  Future<void> close() {
    _tiltSub?.cancel();
    _sensorBridge.dispose();
    return super.close();
  }
}

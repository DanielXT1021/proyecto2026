import 'dart:typed_data';

import 'package:equatable/equatable.dart';

import '../../../../data/models/analysis_model.dart';
import '../../../../modules/smart_camera/sensors/tilt_sensor_bridge.dart';

abstract class AnalysisState extends Equatable {
  final DeviceTiltReading tiltReading;

  const AnalysisState({
    this.tiltReading = const DeviceTiltReading(
      pitchDegrees: 50,
      rollDegrees: 0,
      hasHardwareSensor: false,
    ),
  });

  @override
  List<Object?> get props => [
    tiltReading.pitchDegrees,
    tiltReading.rollDegrees,
    tiltReading.hasHardwareSensor,
  ];
}

class AnalysisInitial extends AnalysisState {
  const AnalysisInitial({super.tiltReading});
}

class AnalysisEvaluatingCapture extends AnalysisState {
  const AnalysisEvaluatingCapture({super.tiltReading});
}

class AnalysisImageSelected extends AnalysisState {
  final Uint8List imageBytes;
  final String fileName;
  final CameraCaptureAssessment captureAssessment;

  const AnalysisImageSelected({
    required this.imageBytes,
    required this.fileName,
    required this.captureAssessment,
    super.tiltReading,
  });

  @override
  List<Object?> get props => [
    ...super.props,
    imageBytes.length,
    fileName,
    captureAssessment.qualityScore,
    captureAssessment.pitchDegrees,
  ];
}

class AnalysisLoading extends AnalysisState {
  final Uint8List imageBytes;
  final CameraCaptureAssessment captureAssessment;

  const AnalysisLoading({
    required this.imageBytes,
    required this.captureAssessment,
    super.tiltReading,
  });
}

class AnalysisSuccess extends AnalysisState {
  final PlantAnalysis analysis;
  final Uint8List imageBytes;
  final bool queuedOffline;
  final String providerLabel;
  final int inferenceMs;

  const AnalysisSuccess({
    required this.analysis,
    required this.imageBytes,
    required this.queuedOffline,
    required this.providerLabel,
    required this.inferenceMs,
    super.tiltReading,
  });

  @override
  List<Object?> get props => [
    ...super.props,
    analysis,
    queuedOffline,
    providerLabel,
    inferenceMs,
  ];
}

class AnalysisQueuedOffline extends AnalysisState {
  final Uint8List imageBytes;
  final String plantName;
  final String message;

  const AnalysisQueuedOffline({
    required this.imageBytes,
    required this.plantName,
    required this.message,
    super.tiltReading,
  });

  @override
  List<Object?> get props => [...super.props, imageBytes.length, plantName, message];
}

class AnalysisError extends AnalysisState {
  final String message;
  const AnalysisError(this.message, {super.tiltReading});

  @override
  List<Object?> get props => [...super.props, message];
}

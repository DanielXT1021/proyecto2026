import 'dart:async';

import 'tilt_sensor_stub.dart'
    if (dart.library.io) 'tilt_sensor_io.dart'
    if (dart.library.js_interop) 'tilt_sensor_web.dart';

class DeviceTiltReading {
  /// Ángulo vertical de captura: 0° frontal/horizontal, 90° cenital desde arriba.
  final double pitchDegrees;

  /// Desviación lateral del horizonte: 0° perfectamente nivelado.
  final double rollDegrees;

  /// `true` si proviene de acelerómetro/giroscopio físico del móvil.
  final bool hasHardwareSensor;

  const DeviceTiltReading({
    required this.pitchDegrees,
    required this.rollDegrees,
    required this.hasHardwareSensor,
  });
}

abstract class TiltSensorBridge {
  static TiltSensorBridge create() => createTiltSensorBridge();

  Stream<DeviceTiltReading> get readings;
  void dispose();
}

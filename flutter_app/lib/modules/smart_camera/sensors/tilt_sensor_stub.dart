import 'dart:async';

import 'tilt_sensor_bridge.dart';

TiltSensorBridge createTiltSensorBridge() => _StubTiltBridge();

class _StubTiltBridge implements TiltSensorBridge {
  @override
  Stream<DeviceTiltReading> get readings => Stream.value(
    const DeviceTiltReading(
      pitchDegrees: 50,
      rollDegrees: 0,
      hasHardwareSensor: false,
    ),
  );

  @override
  void dispose() {}
}

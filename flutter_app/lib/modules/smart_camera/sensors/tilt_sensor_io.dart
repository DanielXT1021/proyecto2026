import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import 'tilt_sensor_bridge.dart';

TiltSensorBridge createTiltSensorBridge() => _IoTiltBridge();

class _IoTiltBridge implements TiltSensorBridge {
  static const _channel = EventChannel('app.agrovision/device_tilt');
  final _ctrl = StreamController<DeviceTiltReading>.broadcast();
  StreamSubscription<dynamic>? _sub;

  _IoTiltBridge() {
    if (!Platform.isAndroid && !Platform.isIOS) {
      Future.microtask(() {
        if (!_ctrl.isClosed) {
          _ctrl.add(
            const DeviceTiltReading(
              pitchDegrees: 50,
              rollDegrees: 0,
              hasHardwareSensor: false,
            ),
          );
        }
      });
      return;
    }

    _sub = _channel.receiveBroadcastStream().listen(
      (event) {
        if (_ctrl.isClosed) return;
        if (event is Map) {
          final available = event['available'] == true;
          final pitch = (event['pitch'] as num?)?.toDouble() ?? 50.0;
          final roll = (event['roll'] as num?)?.toDouble() ?? 0.0;
          _ctrl.add(
            DeviceTiltReading(
              pitchDegrees: pitch,
              rollDegrees: roll,
              hasHardwareSensor: available,
            ),
          );
        }
      },
      onError: (_) {
        if (!_ctrl.isClosed) {
          _ctrl.add(
            const DeviceTiltReading(
              pitchDegrees: 50,
              rollDegrees: 0,
              hasHardwareSensor: false,
            ),
          );
        }
      },
    );
  }

  @override
  Stream<DeviceTiltReading> get readings => _ctrl.stream;

  @override
  void dispose() {
    _sub?.cancel();
    _ctrl.close();
  }
}

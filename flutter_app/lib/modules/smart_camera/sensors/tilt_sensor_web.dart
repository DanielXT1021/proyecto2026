import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'tilt_sensor_bridge.dart';

TiltSensorBridge createTiltSensorBridge() => _WebTiltBridge();

class _WebTiltBridge implements TiltSensorBridge {
  final _ctrl = StreamController<DeviceTiltReading>.broadcast();
  double _smoothPitch = 50.0;
  double _smoothRoll = 0.0;
  bool _receivedRealEvent = false;

  _WebTiltBridge() {
    Future.microtask(() {
      if (!_ctrl.isClosed && !_receivedRealEvent) {
        _ctrl.add(
          const DeviceTiltReading(
            pitchDegrees: 50,
            rollDegrees: 0,
            hasHardwareSensor: false,
          ),
        );
      }
    });

    web.window.addEventListener(
      'deviceorientation',
      ((web.Event rawEvent) {
        if (_ctrl.isClosed) return;
        final ev = rawEvent as web.DeviceOrientationEvent;
        final beta = ev.beta;
        final gamma = ev.gamma;
        if (beta == null && gamma == null) return;

        _receivedRealEvent = true;
        final rawPitch = (90.0 - (beta ?? 40.0).abs()).clamp(0.0, 90.0);
        final rawRoll = (gamma ?? 0.0).clamp(-60.0, 60.0);

        _smoothPitch = _smoothPitch * 0.75 + rawPitch * 0.25;
        _smoothRoll = _smoothRoll * 0.75 + rawRoll * 0.25;

        _ctrl.add(
          DeviceTiltReading(
            pitchDegrees: _smoothPitch,
            rollDegrees: _smoothRoll,
            hasHardwareSensor: true,
          ),
        );
      }).toJS,
    );
  }

  @override
  Stream<DeviceTiltReading> get readings => _ctrl.stream;

  @override
  void dispose() {
    _ctrl.close();
  }
}

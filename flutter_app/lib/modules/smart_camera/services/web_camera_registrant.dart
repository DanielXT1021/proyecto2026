import 'web_camera_registrant_stub.dart'
    if (dart.library.js_interop) 'web_camera_registrant_web.dart';

/// Garantiza que `camera_web` quede registrado como implementación activa de
/// `CameraPlatform.instance` en builds de Flutter Web / PWA.
void ensureWebCameraPluginRegistered() => registerWebCameraPlugin();

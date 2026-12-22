import 'package:camera_web/camera_web.dart';
import 'package:flutter_web_plugins/flutter_web_plugins.dart';

void registerWebCameraPlugin() {
  CameraPlugin.registerWith(webPluginRegistrar);
}

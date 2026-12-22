import 'dart:typed_data';

import 'web_video_sampler_stub.dart'
    if (dart.library.js_interop) 'web_video_sampler_web.dart';

/// Muestreador ligero de fotogramas RGBA (64x48) desde el elemento `<video>`
/// cuando la cámara en vivo corre en navegador móvil (PWA).
abstract class WebVideoSampler {
  static WebVideoSampler create() => createWebVideoSampler();

  Uint8List? sampleRgba64x48();
  void dispose();
}

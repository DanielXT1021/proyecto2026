import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'web_video_sampler.dart';

WebVideoSampler createWebVideoSampler() => _BrowserVideoSampler();

class _BrowserVideoSampler implements WebVideoSampler {
  web.HTMLCanvasElement? _canvas;
  web.CanvasRenderingContext2D? _ctx;

  @override
  Uint8List? sampleRgba64x48() {
    try {
      final videoEl =
          web.document.querySelector('video') as web.HTMLVideoElement?;
      if (videoEl == null || videoEl.readyState < 2 || videoEl.videoWidth == 0) {
        return null;
      }

      _canvas ??= (web.document.createElement('canvas') as web.HTMLCanvasElement)
        ..width = 64
        ..height = 48;
      _ctx ??= _canvas!.getContext('2d') as web.CanvasRenderingContext2D?;
      if (_ctx == null) return null;

      _ctx!.drawImage(videoEl, 0, 0, 64, 48);
      final imgData = _ctx!.getImageData(0, 0, 64, 48);
      return imgData.data.toDart.buffer.asUint8List();
    } catch (_) {
      return null;
    }
  }

  @override
  void dispose() {
    _canvas = null;
    _ctx = null;
  }
}

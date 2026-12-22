import 'dart:typed_data';

import 'web_video_sampler.dart';

WebVideoSampler createWebVideoSampler() => _StubVideoSampler();

class _StubVideoSampler implements WebVideoSampler {
  @override
  Uint8List? sampleRgba64x48() => null;

  @override
  void dispose() {}
}

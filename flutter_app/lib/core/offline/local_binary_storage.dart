import 'dart:typed_data';

import 'local_binary_storage_stub.dart'
    if (dart.library.io) 'local_binary_storage_io.dart'
    if (dart.library.js_interop) 'local_binary_storage_web.dart';

/// Almacenamiento binario multiplataforma (Android/iOS/Desktop en sistema de
/// archivos + Web/PWA en almacenamiento persistente del navegador) para guardar
/// capturas tomadas sin conexión sin depender directamente de `dart:io`.
abstract class LocalBinaryStorage {
  static LocalBinaryStorage get instance => createLocalBinaryStorage();

  Future<void> saveBytes(String key, Uint8List bytes);
  Future<Uint8List?> readBytes(String key);
  Future<void> deleteBytes(String key);
}

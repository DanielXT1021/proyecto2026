import 'dart:typed_data';

import 'local_binary_storage.dart';

LocalBinaryStorage createLocalBinaryStorage() => _MemoryBinaryStorage();

class _MemoryBinaryStorage implements LocalBinaryStorage {
  static final Map<String, Uint8List> _mem = {};

  @override
  Future<void> saveBytes(String key, Uint8List bytes) async {
    _mem[key] = bytes;
  }

  @override
  Future<Uint8List?> readBytes(String key) async => _mem[key];

  @override
  Future<void> deleteBytes(String key) async {
    _mem.remove(key);
  }
}

import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import 'local_binary_storage.dart';

LocalBinaryStorage createLocalBinaryStorage() => _IoBinaryStorage();

class _IoBinaryStorage implements LocalBinaryStorage {
  Directory? _cachedDir;

  Future<Directory> _dir() async {
    if (_cachedDir != null) return _cachedDir!;
    final base = await getApplicationDocumentsDirectory();
    final folder = Directory('${base.path}/agrovision_offline_blobs');
    if (!await folder.exists()) {
      await folder.create(recursive: true);
    }
    _cachedDir = folder;
    return folder;
  }

  String _sanitize(String key) =>
      key.replaceAll(RegExp(r'[^a-zA-Z0-9_\-.]'), '_');

  @override
  Future<void> saveBytes(String key, Uint8List bytes) async {
    final folder = await _dir();
    final file = File('${folder.path}/${_sanitize(key)}.bin');
    await file.writeAsBytes(bytes, flush: true);
  }

  @override
  Future<Uint8List?> readBytes(String key) async {
    try {
      final folder = await _dir();
      final file = File('${folder.path}/${_sanitize(key)}.bin');
      if (await file.exists()) {
        return await file.readAsBytes();
      }
    } catch (_) {}
    return null;
  }

  @override
  Future<void> deleteBytes(String key) async {
    try {
      final folder = await _dir();
      final file = File('${folder.path}/${_sanitize(key)}.bin');
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
  }
}

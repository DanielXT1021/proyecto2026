import 'dart:convert';
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';

import 'local_binary_storage.dart';

LocalBinaryStorage createLocalBinaryStorage() => _WebBinaryStorage();

class _WebBinaryStorage implements LocalBinaryStorage {
  static final Map<String, Uint8List> _ramCache = {};
  static const _prefix = 'offline_blob_';

  @override
  Future<void> saveBytes(String key, Uint8List bytes) async {
    _ramCache[key] = bytes;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('$_prefix$key', base64Encode(bytes));
    } catch (_) {
      // Si se alcanza la cuota de localStorage en el navegador, permanece en RAM
      // durante la sesión actual sin interrumpir la captura en campo.
    }
  }

  @override
  Future<Uint8List?> readBytes(String key) async {
    if (_ramCache.containsKey(key)) return _ramCache[key];
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = prefs.getString('$_prefix$key');
      if (encoded != null && encoded.isNotEmpty) {
        final decoded = base64Decode(encoded);
        _ramCache[key] = decoded;
        return decoded;
      }
    } catch (_) {}
    return null;
  }

  @override
  Future<void> deleteBytes(String key) async {
    _ramCache.remove(key);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('$_prefix$key');
    } catch (_) {}
  }
}

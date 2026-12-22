import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_config.dart';

/// Tamaños de fuente accesibles seleccionables por el usuario en Ajustes.
enum AppFontScale {
  small,
  medium,
  large;

  double get factor => switch (this) {
    AppFontScale.small => 0.88,
    AppFontScale.medium => 0.96,
    AppFontScale.large => 1.14,
  };

  String get label => switch (this) {
    AppFontScale.small => 'Pequeña',
    AppFontScale.medium => 'Mediana',
    AppFontScale.large => 'Grande',
  };
}

/// Controlador reactivo de configuración persistente del usuario.
/// Toma todos sus valores iniciales desde [AppConfig] y permite ajustar en
/// tiempo de ejecución URL del servidor, motor modular de IA, tema y auto-sync.
class AppSettingsController extends ChangeNotifier {
  static final AppSettingsController instance = AppSettingsController._();
  AppSettingsController._();

  static const _kServerUrl = 'settings.server_base_url';
  static const _kCustomAiUrl = 'settings.custom_ai_url';
  static const _kCustomAiApiKey = 'settings.custom_ai_api_key';
  static const _kAiMode = 'settings.ai_provider_mode';
  static const _kThemeMode = 'settings.theme_mode';
  static const _kFontScale = 'settings.font_scale';
  static const _kAutoSync = 'settings.auto_sync_enabled';
  static const _kSmartCameraOverlay = 'settings.smart_camera_overlay';
  static const _kCustomBrandName = 'settings.custom_brand_name';

  SharedPreferences? _prefs;

  String _serverBaseUrl = AppConfig.defaultServerBaseUrl;
  String _customAiEndpoint = AppConfig.defaultCustomAiEndpoint;
  String _customAiApiKey = '';
  AIProviderMode _aiMode = AIProviderMode.hybridResilient;
  ThemeMode _themeMode = ThemeMode.dark;
  AppFontScale _fontScale = AppFontScale.medium;
  bool _autoSyncEnabled = true;
  bool _smartCameraOverlay = true;
  String _brandNameOverride = '';

  String get brandName =>
      _brandNameOverride.trim().isNotEmpty ? _brandNameOverride : AppConfig.appName;
  String get brandNameOverride => _brandNameOverride;

  String get serverBaseUrl => _normalizeBaseUrl(_serverBaseUrl);
  String get apiBaseUrl => '$serverBaseUrl${AppConfig.apiPathPrefix}';
  String get uploadsBaseUrl => '$serverBaseUrl${AppConfig.uploadsPathPrefix}';

  String get customAiEndpoint => _customAiEndpoint.trim();
  String get customAiApiKey => _customAiApiKey.trim();
  AIProviderMode get aiMode => _aiMode;
  ThemeMode get themeMode => _themeMode;
  AppFontScale get fontScale => _fontScale;
  double get textScaleFactor => _fontScale.factor;
  bool get autoSyncEnabled => _autoSyncEnabled;
  bool get smartCameraOverlay => _smartCameraOverlay;

  static String _resolveDefaultServerUrl() {
    if (kIsWeb) {
      final uri = Uri.base;
      final host = uri.host;
      if (host.isNotEmpty) {
        if (host == 'localhost' ||
            host == '127.0.0.1' ||
            host.startsWith('192.168.')) {
          return 'http://$host:8000';
        }
        return uri.origin;
      }
    }
    return AppConfig.defaultServerBaseUrl;
  }

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    final savedUrl = _prefs?.getString(_kServerUrl);
    final isStaleUrl =
        savedUrl != null &&
        (savedUrl.contains('1a2c-2803-c600-511b-9d48') ||
            savedUrl.contains('192.168.1.2:8000'));
    if (savedUrl == null || savedUrl.trim().isEmpty || isStaleUrl) {
      _serverBaseUrl = _resolveDefaultServerUrl();
      if (isStaleUrl) {
        await _prefs?.setString(_kServerUrl, _serverBaseUrl);
      }
    } else {
      _serverBaseUrl = savedUrl;
    }
    _customAiEndpoint =
        _prefs?.getString(_kCustomAiUrl) ?? AppConfig.defaultCustomAiEndpoint;
    _customAiApiKey = _prefs?.getString(_kCustomAiApiKey) ?? '';
    _brandNameOverride = _prefs?.getString(_kCustomBrandName) ?? '';

    final modeStr = _prefs?.getString(_kAiMode);
    _aiMode = AIProviderMode.values.firstWhere(
      (m) => m.name == modeStr,
      orElse: () => AIProviderMode.hybridResilient,
    );

    final themeStr = _prefs?.getString(_kThemeMode);
    _themeMode = ThemeMode.values.firstWhere(
      (t) => t.name == themeStr,
      orElse: () => ThemeMode.dark,
    );

    final fontStr = _prefs?.getString(_kFontScale);
    _fontScale = AppFontScale.values.firstWhere(
      (f) => f.name == fontStr,
      orElse: () => AppFontScale.medium,
    );

    _autoSyncEnabled = _prefs?.getBool(_kAutoSync) ?? true;
    _smartCameraOverlay = _prefs?.getBool(_kSmartCameraOverlay) ?? true;
    notifyListeners();
  }

  Future<void> updateServerBaseUrl(String url) async {
    final cleaned = url.trim().isEmpty
        ? _resolveDefaultServerUrl()
        : _normalizeBaseUrl(url);
    _serverBaseUrl = cleaned;
    await _prefs?.setString(_kServerUrl, cleaned);
    notifyListeners();
  }

  Future<void> updateAiConfig({
    AIProviderMode? mode,
    String? customEndpoint,
    String? apiKey,
  }) async {
    if (mode != null) {
      _aiMode = mode;
      await _prefs?.setString(_kAiMode, mode.name);
    }
    if (customEndpoint != null) {
      _customAiEndpoint = customEndpoint.trim();
      await _prefs?.setString(_kCustomAiUrl, _customAiEndpoint);
    }
    if (apiKey != null) {
      _customAiApiKey = apiKey.trim();
      await _prefs?.setString(_kCustomAiApiKey, _customAiApiKey);
    }
    notifyListeners();
  }

  Future<void> updateThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    await _prefs?.setString(_kThemeMode, mode.name);
    notifyListeners();
  }

  Future<void> updateFontScale(AppFontScale scale) async {
    _fontScale = scale;
    await _prefs?.setString(_kFontScale, scale.name);
    notifyListeners();
  }

  Future<void> updateAutoSync(bool enabled) async {
    _autoSyncEnabled = enabled;
    await _prefs?.setBool(_kAutoSync, enabled);
    notifyListeners();
  }

  Future<void> updateSmartCameraOverlay(bool enabled) async {
    _smartCameraOverlay = enabled;
    await _prefs?.setBool(_kSmartCameraOverlay, enabled);
    notifyListeners();
  }

  Future<void> updateBrandNameOverride(String name) async {
    _brandNameOverride = name.trim();
    await _prefs?.setString(_kCustomBrandName, _brandNameOverride);
    notifyListeners();
  }

  Future<void> resetToDefaults() async {
    await _prefs?.remove(_kServerUrl);
    await _prefs?.remove(_kCustomAiUrl);
    await _prefs?.remove(_kCustomAiApiKey);
    await _prefs?.remove(_kAiMode);
    await _prefs?.remove(_kThemeMode);
    await _prefs?.remove(_kAutoSync);
    await _prefs?.remove(_kSmartCameraOverlay);
    await _prefs?.remove(_kCustomBrandName);
    await init();
  }

  String _normalizeBaseUrl(String raw) {
    var trimmed = raw.trim();
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    if (trimmed.endsWith('/api/v1')) {
      trimmed = trimmed.substring(0, trimmed.length - 7);
    }
    return trimmed;
  }
}

import '../config/app_config.dart';
import '../config/app_settings_controller.dart';

/// Fachada de compatibilidad que delega todos los valores al archivo central
/// estandarizado [AppConfig] y [AppSettingsController].
class AppConstants {
  AppConstants._();

  static String get baseUrl => AppSettingsController.instance.apiBaseUrl;
  static String get uploadsUrl => AppSettingsController.instance.uploadsBaseUrl;

  static const Duration connectTimeout = AppConfig.connectTimeout;
  static const Duration receiveTimeout = AppConfig.receiveTimeout;

  static const Map<String, String> speciesLabels = AppConfig.speciesLabels;
  static const Map<String, String> speciesEmojis = AppConfig.speciesEmojis;
  static const Map<String, String> healthStatusLabels =
      AppConfig.healthStatusLabels;
  static const Map<String, String> growthStageLabels =
      AppConfig.growthStageLabels;
  static const Map<String, String> urgencyLabels = AppConfig.urgencyLabels;
}

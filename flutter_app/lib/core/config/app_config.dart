import 'package:flutter/material.dart';

/// ============================================================================
/// ARCHIVO CENTRAL ESTANDARIZADO DE AJUSTES Y MARCA (SINGLE SOURCE OF TRUTH)
/// ============================================================================
/// Cambia aquí el nombre de la aplicación, subtítulo, logo, paleta de colores,
/// URL base del backend, endpoint de tu futuro modelo de IA y umbrales del
/// módulo de cámara inteligente. Toda la app móvil (APK) y PWA toma estos
/// valores automáticamente.
class AppConfig {
  AppConfig._();

  // ── 1. IDENTIDAD DE MARCA (Fácil reemplazo de nombre prototipo y logo) ─────
  /// Nombre principal visible en AppBar, pantallas de inicio, acerca de y avisos.
  static const String appName = 'Agh2info';

  /// Nombre corto para barras compactas o badges.
  static const String appShortName = 'Agh2info';

  /// Lema o subtítulo descriptivo del proyecto.
  static const String appTagline =
      'Monitoreo fitosanitario inteligente y riego asistido';

  /// Versión visible del cliente móvil / PWA.
  static const String appVersion = '2.6.0';

  /// Código interno del proyecto / organización (antes disperso como Agh2info / plantfy / vivero_ia).
  static const String projectCode = 'AGH2-PROTOTYPE';

  /// Ruta del logo oficial en assets. Si el archivo existe se renderiza;
  /// de lo contrario `BrandLogoWidget` dibuja automáticamente el isotipo vectorial.
  static const String logoAssetPath = 'assets/images/logo.png';

  /// Si es `true`, intenta usar `logoAssetPath`; ponlo en `false` para usar
  /// exclusivamente el isotipo vectorial adaptable.
  static const bool useAssetLogo = true;

  // ── 2. PALETA DE COLORES DE MARCA ──────────────────────────────────────────
  static const Color primaryBrandColor = Color(0xFF1B6B3A);
  static const Color secondaryBrandColor = Color(0xFF43A047);
  static const Color accentBrandColor = Color(0xFF00897B);

  // ── 3. RED, SERVIDOR Y RESILIENCIA OFFLINE ─────────────────────────────────
  /// URL base por defecto del backend REST.
  /// Apunta al dominio público HTTPS del proyecto para funcionar en Wi-Fi y datos móviles.
  static const String defaultServerBaseUrl = 'https://proyecto.nimetsu.com';

  static const String apiPathPrefix = '/api/v1';
  static const String uploadsPathPrefix = '/uploads';

  /// Tiempos máximos de espera pensados para conexiones móviles inestables en campo.
  static const Duration connectTimeout = Duration(seconds: 10);
  static const Duration receiveTimeout = Duration(seconds: 25);
  static const Duration healthCheckTimeout = Duration(seconds: 5);

  /// Intervalo de verificación automática de reconexión para vaciar la cola offline.
  static const Duration autoSyncInterval = Duration(seconds: 25);
  static const int maxSyncRetries = 5;

  // ── 4. CONFIGURACIÓN MODULAR DE INTELIGENCIA ARTIFICIAL (TRANSFERENCIAS) ───
  /// Identificador de versión de contrato DTO enviado en cada transferencia.
  static const String aiTransferContractVersion = '2.0-dto';

  /// Endpoint opcional directo para conectar un microservicio externo de IA propio.
  /// Si está vacío, usa el endpoint estándar `/analysis/analyze` del servidor principal.
  static const String defaultCustomAiEndpoint = '';

  /// Dimensiones máximas y compresión de transferencia de imagen para alto rendimiento.
  static const double captureMaxDimension = 1280.0;
  static const int captureJpegQuality = 84;

  // ── 5. PARÁMETROS DEL MÓDULO DE CÁMARA INTELIGENTE E INCLINACIÓN ───────────
  /// Tolerancia máxima de inclinación lateral (horizonte / roll) en grados.
  static const double maxAllowedRollDegrees = 8.0;

  /// Rangos óptimos de inclinación vertical (pitch: 0° = horizontal/frontal, 90° = cenital)
  /// según especie o porte de la planta.
  static const Map<String, TiltRecommendationRule> speciesTiltRules = {
    'trigo': TiltRecommendationRule(
      minPitchDeg: 30,
      optimalPitchDeg: 45,
      maxPitchDeg: 65,
      recommendedDistanceCm: '30 – 55 cm',
      guidanceTitle: 'Ángulo diagonal (30° a 65°)',
      guidanceTip:
          'Apunta a ~45° para captar tanto las hojas superiores como la base del follaje donde inicia el estrés hídrico del trigo.',
    ),
  };

  static TiltRecommendationRule tiltRuleForSpecies(String? species) =>
      speciesTiltRules[species] ?? speciesTiltRules['trigo']!;

  // ── 6. CATÁLOGOS DE DOMINIO ESTANDARIZADOS ─────────────────────────────────
  static const Map<String, String> speciesLabels = {
    'trigo': 'Trigo',
  };

  static const Map<String, String> speciesEmojis = {
    'trigo': '🌾',
  };

  /// Imágenes botánicas reales por especie (usadas en detalle y selector, no en el listado de inicio).
  static const Map<String, String> speciesImageAssets = {
    'trigo': 'assets/images/plants/trigo.jpg',
  };

  static const Map<String, String> healthStatusLabels = {
    'excellent': 'Excelente',
    'good': 'Buena',
    'moderate': 'Moderada',
    'stressed': 'Estresada',
    'critical': 'Crítica',
  };

  static const Map<String, String> growthStageLabels = {
    'seedling': 'Plántula',
    'growing': 'Crecimiento',
    'mature': 'Madurez',
    'declining': 'Senescencia',
  };

  static const Map<String, String> urgencyLabels = {
    'immediate': 'Inmediato',
    'soon': 'Pronto',
    'normal': 'Normal',
    'skip': 'Omitir',
  };

  // ── 7. ADAPTACIÓN MÓVIL Y PWA ──────────────────────────────────────────────
  /// Ancho máximo del contenedor móvil centrado cuando la PWA se abre en pantallas anchas.
  static const double mobileViewportMaxWidth = 520.0;
}

class TiltRecommendationRule {
  final double minPitchDeg;
  final double optimalPitchDeg;
  final double maxPitchDeg;
  final String recommendedDistanceCm;
  final String guidanceTitle;
  final String guidanceTip;

  const TiltRecommendationRule({
    required this.minPitchDeg,
    required this.optimalPitchDeg,
    required this.maxPitchDeg,
    required this.recommendedDistanceCm,
    required this.guidanceTitle,
    required this.guidanceTip,
  });
}

/// Modos de operación del motor modular de Inteligencia Artificial.
enum AIProviderMode {
  /// Intenta transferencia remota al servidor/modelo IA; si no hay conexión,
  /// ejecuta pre-análisis local en el dispositivo y encola el envío oficial.
  hybridResilient,

  /// Conecta con un endpoint dedicado externo de modelo IA (ej. FastAPI/TorchServe/ONNX).
  customModelEndpoint,

  /// Ejecuta únicamente inferencia heurística local en el dispositivo (100% sin red).
  localOnly,
}

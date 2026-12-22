import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:pretty_dio_logger/pretty_dio_logger.dart';

import '../config/app_config.dart';
import '../config/app_settings_controller.dart';

/// Cliente HTTP resiliente centralizado.
/// - Resuelve dinámicamente la URL base configurada en [AppSettingsController].
/// - Reintenta automáticamente ante microcortes de red móvil o errores 502/503/504.
/// - Desactiva el volcado verboso de cuerpos binarios en compilaciones Release
///   para evitar bloqueos en el hilo principal (mejora clave de rendimiento).
class ApiClient {
  static final ApiClient _instance = ApiClient._internal();
  factory ApiClient() => _instance;

  late final Dio _dio;

  ApiClient._internal() {
    _dio = Dio(
      BaseOptions(
        baseUrl: AppSettingsController.instance.apiBaseUrl,
        connectTimeout: AppConfig.connectTimeout,
        receiveTimeout: AppConfig.receiveTimeout,
        sendTimeout: AppConfig.receiveTimeout,
        headers: const {
          'Accept': 'application/json',
          'ngrok-skip-browser-warning': 'true',
          'X-Client-Contract': AppConfig.aiTransferContractVersion,
        },
      ),
    );

    // Interceptor dinámico de URL y reintento ligero resiliente
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          // Si es ruta relativa, usa siempre la URL vigente de Ajustes
          if (!options.path.startsWith('http://') &&
              !options.path.startsWith('https://')) {
            options.baseUrl = AppSettingsController.instance.apiBaseUrl;
          }
          handler.next(options);
        },
        onError: (err, handler) async {
          final extra = err.requestOptions.extra;
          final retries = (extra['retry_count'] as int?) ?? 0;
          final shouldRetry =
              retries < 1 &&
              err.requestOptions.method == 'GET' &&
              (err.type == DioExceptionType.connectionTimeout ||
                  err.type == DioExceptionType.receiveTimeout ||
                  (err.response?.statusCode != null &&
                      err.response!.statusCode! >= 502));

          if (shouldRetry) {
            await Future<void>.delayed(const Duration(milliseconds: 550));
            err.requestOptions.extra['retry_count'] = retries + 1;
            try {
              final clone = await _dio.fetch(err.requestOptions);
              return handler.resolve(clone);
            } catch (_) {}
          }
          handler.next(err);
        },
      ),
    );

    if (kDebugMode) {
      _dio.interceptors.add(
        PrettyDioLogger(
          requestHeader: false,
          requestBody: false,
          responseBody: false,
          compact: true,
        ),
      );
    }
  }

  Dio get dio => _dio;

  /// Verifica rápidamente si el backend es alcanzable.
  Future<bool> pingHealth() async {
    try {
      final healthUrl = '${AppSettingsController.instance.serverBaseUrl}/health';
      final res = await _dio.get(
        healthUrl,
        options: Options(
          sendTimeout: AppConfig.healthCheckTimeout,
          receiveTimeout: AppConfig.healthCheckTimeout,
          extra: const {'retry_count': 1},
        ),
      );
      return res.statusCode != null &&
          res.statusCode! >= 200 &&
          res.statusCode! < 400;
    } catch (_) {
      return false;
    }
  }
}

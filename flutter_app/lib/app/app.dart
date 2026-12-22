import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/config/app_config.dart';
import '../core/config/app_settings_controller.dart';
import '../core/theme/app_theme.dart';
import 'router/app_router.dart';

/// Raíz principal de la aplicación móvil (APK) y PWA.
/// Adapta automáticamente el viewport para comportarse como app móvil nativa
/// tanto en teléfonos como instalada en navegadores móviles/escritorio.
class AgroVisionApp extends StatelessWidget {
  const AgroVisionApp({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = AppSettingsController.instance;

    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) {
        return MaterialApp.router(
          title: settings.brandName,
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: settings.themeMode,
          routerConfig: appRouter,
          builder: (context, child) {
            final media = MediaQuery.of(context);
            final scaledMedia = media.copyWith(
              textScaler: TextScaler.linear(settings.textScaleFactor),
            );
            final dark = Theme.of(context).brightness == Brightness.dark;
            final content = AnnotatedRegion<SystemUiOverlayStyle>(
              value: SystemUiOverlayStyle(
                statusBarColor: Colors.transparent,
                statusBarIconBrightness:
                    dark ? Brightness.light : Brightness.dark,
                statusBarBrightness: dark ? Brightness.dark : Brightness.light,
                systemNavigationBarColor:
                    Theme.of(context).scaffoldBackgroundColor,
                systemNavigationBarIconBrightness:
                    dark ? Brightness.light : Brightness.dark,
              ),
              child: child ?? const SizedBox.shrink(),
            );
            final isWideScreen =
                media.size.width > AppConfig.mobileViewportMaxWidth + 80;

            if (!isWideScreen) {
              return MediaQuery(data: scaledMedia, child: content);
            }

            // En pantallas anchas (ej. PWA abierta en escritorio/tablet horizontal)
            // mantiene proporción ergonómica móvil centrada.
            final bg = Theme.of(context).brightness == Brightness.dark
                ? const Color(0xFF070C09)
                : const Color(0xFFE4ECE6);

            return ColoredBox(
              color: bg,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: AppConfig.mobileViewportMaxWidth,
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.18),
                          blurRadius: 28,
                        ),
                      ],
                    ),
                    child: LayoutBuilder(
                      builder: (context, constraints) => MediaQuery(
                        data: scaledMedia.copyWith(
                          size: Size(
                            constraints.maxWidth,
                            constraints.maxHeight,
                          ),
                        ),
                        child: ClipRect(child: content),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

/// Alias mantenido por retrocompatibilidad.
typedef ViveroIAApp = AgroVisionApp;

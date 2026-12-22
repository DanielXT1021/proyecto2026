import 'package:flutter/material.dart';

import '../../core/config/app_config.dart';

/// Widget estandarizado del logo de la aplicación.
/// Toma la ruta e identidad desde [AppConfig]. Si `assets/images/logo.png` está
/// disponible y `AppConfig.useAssetLogo == true`, lo muestra; si no existe o
/// falla la carga, dibuja un isotipo vectorial de alta nitidez (hoja + retícula IA).
class BrandLogoWidget extends StatelessWidget {
  final double size;
  final bool showText;
  final bool showTagline;

  const BrandLogoWidget({
    super.key,
    this.size = 36,
    this.showText = false,
    this.showTagline = false,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final badge = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppConfig.primaryBrandColor,
            AppConfig.secondaryBrandColor,
            AppConfig.accentBrandColor,
          ],
        ),
        borderRadius: BorderRadius.circular(size * 0.28),
        boxShadow: [
          BoxShadow(
            color: AppConfig.primaryBrandColor.withValues(alpha: 0.25),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: AppConfig.useAssetLogo
          ? Image.asset(
              AppConfig.logoAssetPath,
              width: size,
              height: size,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => _VectorEmblem(size: size),
            )
          : _VectorEmblem(size: size),
    );

    if (!showText) return badge;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        badge,
        const SizedBox(width: 10),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                AppConfig.appName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                ),
              ),
              if (showTagline)
                Text(
                  AppConfig.appTagline,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                    fontSize: 11,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _VectorEmblem extends StatelessWidget {
  final double size;
  const _VectorEmblem({required this.size});

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        Icon(
          Icons.crop_free_rounded,
          color: Colors.white.withValues(alpha: 0.45),
          size: size * 0.76,
        ),
        Icon(
          Icons.eco_rounded,
          color: Colors.white,
          size: size * 0.52,
        ),
      ],
    );
  }
}

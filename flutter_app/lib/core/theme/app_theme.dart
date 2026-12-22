import 'package:flutter/material.dart';

import '../config/app_config.dart';

class AppTheme {
  AppTheme._();

  static ThemeData get light {
    final cs = ColorScheme.fromSeed(
      seedColor: AppConfig.primaryBrandColor,
      secondary: AppConfig.secondaryBrandColor,
      tertiary: AppConfig.accentBrandColor,
      brightness: Brightness.light,
    );
    return _buildTheme(cs);
  }

  static ThemeData get dark {
    const cs = ColorScheme(
      brightness: Brightness.dark,
      primary: Color(0xFF8DD9B5),
      onPrimary: Color(0xFF073825),
      primaryContainer: Color(0xFF244B3B),
      onPrimaryContainer: Color(0xFFB5F1D3),
      secondary: Color(0xFFB6CCBF),
      onSecondary: Color(0xFF0D2618),
      secondaryContainer: Color(0xFF193524),
      onSecondaryContainer: Color(0xFFC8F7DC),
      tertiary: Color(0xFFE87A64),
      onTertiary: Color(0xFF2B100B),
      error: Color(0xFFF08A75),
      onError: Color(0xFF2B100B),
      surface: Color(0xFF1B2521),
      onSurface: Color(0xFFE9F0EB),
      onSurfaceVariant: Color(0xFFA8B8AE),
      outline: Color(0xFF65756B),
      outlineVariant: Color(0xFF34443A),
      surfaceContainerHighest: Color(0xFF2B3830),
      surfaceContainerLowest: Color(0xFF101A15),
    );
    return _buildTheme(cs);
  }

  static ThemeData _buildTheme(ColorScheme cs) {
    final isDark = cs.brightness == Brightness.dark;
    return ThemeData(
      colorScheme: cs,
      useMaterial3: true,
      visualDensity: VisualDensity.standard,
      scaffoldBackgroundColor:
          isDark ? const Color(0xFF101A15) : const Color(0xFFF5F7F2),
      appBarTheme: AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: TextStyle(
            color: cs.onSurface, fontSize: 22, fontWeight: FontWeight.w700),
        backgroundColor:
            isDark ? const Color(0xFF101A15) : const Color(0xFFF5F7F2),
        foregroundColor: cs.onSurface,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: isDark ? const Color(0xFF1B2521) : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: cs.outlineVariant.withValues(alpha: isDark ? 0.55 : 0.55),
          ),
        ),
        margin: EdgeInsets.zero,
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 76,
        elevation: 0,
        backgroundColor: isDark ? const Color(0xFF101A15) : Colors.white,
        indicatorColor: isDark ? const Color(0xFF244B3B) : cs.primaryContainer,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? cs.primary : cs.onSurfaceVariant,
          );
        }),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark
            ? const Color(0xFF1A2720)
            : cs.surfaceContainerHighest.withValues(alpha: 0.35),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: cs.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(
            color: cs.outlineVariant.withValues(alpha: 0.7),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: cs.primary, width: 1.8),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: cs.surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: cs.primaryContainer,
        foregroundColor: cs.onPrimaryContainer,
        elevation: 2,
      ),
      chipTheme: ChipThemeData(
        side: BorderSide.none,
        backgroundColor: cs.surface,
        selectedColor: cs.primaryContainer,
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: ZoomPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        },
      ),
    );
  }

  static Color healthColor(String status) => switch (status) {
        'excellent' => const Color(0xFF1B5E20),
        'good' => const Color(0xFF2E7D32),
        'moderate' => const Color(0xFFF57F17),
        'stressed' => const Color(0xFFE65100),
        'critical' => const Color(0xFFC62828),
        _ => const Color(0xFF607D8B),
      };

  static Color urgencyColor(String urgency) => switch (urgency) {
        'immediate' => const Color(0xFFC62828),
        'soon' => const Color(0xFFEF6C00),
        'normal' => const Color(0xFF2E7D32),
        _ => const Color(0xFF607D8B),
      };
}

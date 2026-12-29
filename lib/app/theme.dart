import 'package:flutter/material.dart';

/// kk音乐盒 设计令牌 —— 清新 · 自然 · 简约
abstract final class AppColors {
  static const moss = Color(0xFF5C8A6A);
  static const mossDeep = Color(0xFF3F6B4F);
  static const mint = Color(0xFF8FC49B);
  static const sand = Color(0xFFD9A15B);
  static const bgLight = Color(0xFFF7F8F4);
  static const textLight = Color(0xFF1E2621);
  static const textSecondaryLight = Color(0xFF6B756E);
  static const outlineLight = Color(0xFFE3E7DF);
  static const bgDark = Color(0xFF12160F);
  static const surfaceDark = Color(0xFF1A211B);
  static const surfaceVariantDark = Color(0xFF242C26);
  static const textDark = Color(0xFFE9EDE7);
  static const textSecondaryDark = Color(0xFF9AA79E);
  static const outlineDark = Color(0xFF2E3830);
}

abstract final class AppRadius {
  static const card = 20.0;
  static const sheet = 28.0;
  static const artwork = 16.0;
  static const chip = 999.0;
}

abstract final class AppSpacing {
  static const page = 20.0;
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 16.0;
  static const lg = 24.0;
  static const xl = 32.0;
}

const _lightScheme = ColorScheme.light(
  primary: AppColors.moss,
  onPrimary: Color(0xFFFFFFFF),
  primaryContainer: Color(0xFFDCE9DE),
  onPrimaryContainer: Color(0xFF1E3A28),
  secondary: Color(0xFF6F7F6A),
  onSecondary: Color(0xFFFFFFFF),
  secondaryContainer: Color(0xFFE4EBE0),
  onSecondaryContainer: Color(0xFF263023),
  tertiary: AppColors.sand,
  onTertiary: Color(0xFFFFFFFF),
  tertiaryContainer: Color(0xFFF6E6D0),
  onTertiaryContainer: Color(0xFF3F2A0F),
  surface: AppColors.bgLight,
  onSurface: AppColors.textLight,
  surfaceContainerLowest: Color(0xFFFFFFFF),
  surfaceContainerLow: Color(0xFFFFFFFF),
  surfaceContainer: Color(0xFFF1F3EC),
  surfaceContainerHigh: Color(0xFFEBEEE6),
  surfaceContainerHighest: Color(0xFFEEF1EA),
  onSurfaceVariant: AppColors.textSecondaryLight,
  outline: Color(0xFFB9C2B6),
  outlineVariant: AppColors.outlineLight,
  inverseSurface: Color(0xFF2A332C),
  onInverseSurface: Color(0xFFF2F5EE),
  inversePrimary: AppColors.mint,
  shadow: Color(0xFF1E2621),
  scrim: Color(0xFF1E2621),
);

const _darkScheme = ColorScheme.dark(
  primary: AppColors.mint,
  onPrimary: Color(0xFF0F2918),
  primaryContainer: Color(0xFF2C3A30),
  onPrimaryContainer: Color(0xFFD8EBDD),
  secondary: Color(0xFFB7C7B2),
  onSecondary: Color(0xFF223021),
  secondaryContainer: Color(0xFF2E3A2C),
  onSecondaryContainer: Color(0xFFD6E3D0),
  tertiary: Color(0xFFE0B071),
  onTertiary: Color(0xFF3A2510),
  tertiaryContainer: Color(0xFF4A341C),
  onTertiaryContainer: Color(0xFFF8E3C4),
  surface: AppColors.bgDark,
  onSurface: AppColors.textDark,
  surfaceContainerLowest: Color(0xFF0D110B),
  surfaceContainerLow: AppColors.surfaceDark,
  surfaceContainer: Color(0xFF1F2620),
  surfaceContainerHigh: Color(0xFF252D26),
  surfaceContainerHighest: AppColors.surfaceVariantDark,
  onSurfaceVariant: AppColors.textSecondaryDark,
  outline: Color(0xFF4A554C),
  outlineVariant: AppColors.outlineDark,
  inverseSurface: Color(0xFFE4E9E0),
  onInverseSurface: Color(0xFF1A211B),
  inversePrimary: AppColors.moss,
  shadow: Color(0xFF000000),
  scrim: Color(0xFF000000),
);

ThemeData buildTheme(Brightness brightness) {
  final isDark = brightness == Brightness.dark;
  final scheme = isDark ? _darkScheme : _lightScheme;

  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    visualDensity: VisualDensity.standard,
  );

  final textTheme = base.textTheme
      .apply(
        bodyColor: scheme.onSurface,
        displayColor: scheme.onSurface,
        fontFamilyFallback: const [
          'HarmonyOS Sans SC',
          'MiSans',
          'Noto Sans CJK SC',
          'PingFang SC',
          'Source Han Sans SC',
        ],
      )
      .copyWith(
        headlineLarge: base.textTheme.headlineLarge?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.5,
        ),
        headlineMedium: base.textTheme.headlineMedium?.copyWith(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
        titleLarge: base.textTheme.titleLarge?.copyWith(
          fontWeight: FontWeight.w600,
        ),
        titleMedium: base.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w600,
        ),
        bodyLarge: base.textTheme.bodyLarge?.copyWith(height: 1.5),
        bodyMedium: base.textTheme.bodyMedium?.copyWith(height: 1.45),
        bodySmall: base.textTheme.bodySmall?.copyWith(height: 1.4),
      );

  return base.copyWith(
    textTheme: textTheme,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: textTheme.titleLarge,
      iconTheme: IconThemeData(color: scheme.onSurface, size: 24),
    ),
    cardTheme: CardThemeData(
      color: scheme.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: scheme.outlineVariant, width: 1),
      ),
    ),
    dividerTheme: DividerThemeData(
      color: scheme.outlineVariant,
      thickness: 1,
      space: 1,
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: scheme.surfaceContainerHighest,
      selectedColor: scheme.primaryContainer,
      labelStyle: textTheme.labelMedium?.copyWith(
        color: scheme.onSurfaceVariant,
        fontWeight: FontWeight.w500,
      ),
      secondaryLabelStyle: textTheme.labelMedium?.copyWith(
        color: scheme.onPrimaryContainer,
        fontWeight: FontWeight.w600,
      ),
      side: BorderSide(color: scheme.outlineVariant, width: 1),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(AppRadius.chip)),
      ),
      showCheckmark: false,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: scheme.primaryContainer,
      height: 68,
      labelTextStyle: WidgetStatePropertyAll(
        textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w600),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 24,
          color: states.contains(WidgetState.selected)
              ? scheme.onPrimaryContainer
              : scheme.onSurfaceVariant,
        ),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      modalBackgroundColor: scheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadius.sheet),
        ),
      ),
      showDragHandle: false,
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: scheme.primary,
      inactiveTrackColor: scheme.surfaceContainerHighest,
      thumbColor: scheme.primary,
      overlayColor: scheme.primary.withValues(alpha: 0.12),
      trackHeight: 4,
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
      overlayShape: const RoundSliderOverlayShape(overlayRadius: 18),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: scheme.inverseSurface,
      contentTextStyle: textTheme.bodyMedium?.copyWith(
        color: scheme.onInverseSurface,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      titleTextStyle: textTheme.titleLarge,
      contentTextStyle: textTheme.bodyMedium,
    ),
    listTileTheme: ListTileThemeData(
      iconColor: scheme.onSurfaceVariant,
      textColor: scheme.onSurface,
    ),
  );
}

import 'package:flutter/material.dart';
import 'package:kk_music/core/settings/settings.dart';

/// kk音乐盒 设计令牌 —— 清新 · 自然 · 简约
/// 一套配色的定义：中文名、种子色、Material 3 动态色变体。
class AppPaletteSpec {
  final String label;
  final Color seed;
  final DynamicSchemeVariant variant;

  const AppPaletteSpec(this.label, this.seed, this.variant);
}

/// 全部可选配色。整体换色只需改种子色，具体色阶由 Material 3 算法生成，
/// 明暗两套均保证可访问的对比度。
const appPalettes = <AppPalette, AppPaletteSpec>{
  AppPalette.mistBlue: AppPaletteSpec(
    '雾蓝',
    Color(0xFF4E7EAE),
    DynamicSchemeVariant.tonalSpot,
  ),
  AppPalette.warmApricot: AppPaletteSpec(
    '暖杏',
    Color(0xFFE3906C),
    DynamicSchemeVariant.tonalSpot,
  ),
  AppPalette.duskViolet: AppPaletteSpec(
    '暮紫',
    Color(0xFF7F6BC7),
    DynamicSchemeVariant.tonalSpot,
  ),
  AppPalette.rose: AppPaletteSpec(
    '玫瑰',
    Color(0xFFC9657A),
    DynamicSchemeVariant.tonalSpot,
  ),
  AppPalette.graphite: AppPaletteSpec(
    '石墨',
    Color(0xFF5E6670),
    DynamicSchemeVariant.neutral,
  ),
  AppPalette.moss: AppPaletteSpec(
    '苔绿',
    Color(0xFF5C8A6A),
    DynamicSchemeVariant.tonalSpot,
  ),
};

AppPaletteSpec paletteSpec(AppPalette palette) =>
    appPalettes[palette] ?? appPalettes[AppPalette.mistBlue]!;

/// 生成某套配色在指定明暗模式下的 Material 3 色板。
ColorScheme buildColorScheme(AppPalette palette, Brightness brightness) {
  final spec = paletteSpec(palette);
  return ColorScheme.fromSeed(
    seedColor: spec.seed,
    brightness: brightness,
    dynamicSchemeVariant: spec.variant,
  );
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

ThemeData buildTheme(
  Brightness brightness, {
  AppPalette palette = AppPalette.mistBlue,
}) {
  final scheme = buildColorScheme(palette, brightness);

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

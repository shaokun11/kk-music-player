import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kk_music/app/theme.dart';
import 'package:kk_music/core/providers.dart';
import 'package:kk_music/core/settings/settings.dart';

String themeModeLabel(AppThemeMode mode) => switch (mode) {
  AppThemeMode.system => '跟随系统',
  AppThemeMode.light => '浅色',
  AppThemeMode.dark => '深色',
};

Future<void> openThemePicker(BuildContext context, WidgetRef ref) async {
  final settings = ref.read(settingsProvider).value ?? const AppSettings();
  final textTheme = Theme.of(context).textTheme;
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('外观', style: textTheme.titleMedium),
            const SizedBox(height: 16),
            Text('配色', style: textTheme.labelMedium),
            const SizedBox(height: 10),
            Row(
              children: [
                for (final palette in AppPalette.values)
                  _PaletteSwatch(
                    palette: palette,
                    selected: settings.palette == palette,
                    onTap: () => ref
                        .read(settingsProvider.notifier)
                        .mutate(
                          (current) => current.copyWith(palette: palette),
                        ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text('模式', style: textTheme.labelMedium),
            for (final mode in AppThemeMode.values)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(themeModeLabel(mode)),
                trailing: settings.themeMode == mode
                    ? Icon(
                        Icons.check_rounded,
                        color: Theme.of(context).colorScheme.primary,
                      )
                    : null,
                onTap: () => ref
                    .read(settingsProvider.notifier)
                    .mutate((current) => current.copyWith(themeMode: mode)),
              ),
            const SizedBox(height: 4),
          ],
        ),
      ),
    ),
  );
}

/// 配色色板：用种子色着色，选中项带描边与对勾。
class _PaletteSwatch extends StatelessWidget {
  final AppPalette palette;
  final bool selected;
  final VoidCallback onTap;

  const _PaletteSwatch({
    required this.palette,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final spec = paletteSpec(palette);
    return Expanded(
      child: Semantics(
        label: spec.label,
        button: true,
        selected: selected,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: spec.seed,
                    shape: BoxShape.circle,
                    border: Border.all(
                      width: selected ? 2.5 : 0,
                      color: selected ? scheme.onSurface : Colors.transparent,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: selected
                      ? const Icon(
                          Icons.check_rounded,
                          size: 20,
                          color: Colors.white,
                        )
                      : null,
                ),
                const SizedBox(height: 6),
                Text(
                  spec.label,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: selected
                        ? scheme.onSurface
                        : scheme.onSurfaceVariant,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

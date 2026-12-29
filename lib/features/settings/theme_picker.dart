import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kk_music/core/providers.dart';
import 'package:kk_music/core/settings/settings.dart';

Future<void> openThemePicker(BuildContext context, WidgetRef ref) async {
  final settings = ref.read(settingsProvider).value ?? const AppSettings();
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '外观',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ),
          for (final mode in AppThemeMode.values)
            ListTile(
              title: Text(switch (mode) {
                AppThemeMode.system => '跟随系统',
                AppThemeMode.light => '浅色',
                AppThemeMode.dark => '深色',
              }),
              trailing: settings.themeMode == mode
                  ? Icon(
                      Icons.check_rounded,
                      color: Theme.of(context).colorScheme.primary,
                    )
                  : null,
              onTap: () {
                ref
                    .read(settingsProvider.notifier)
                    .mutate((current) => current.copyWith(themeMode: mode));
                Navigator.of(sheetContext).pop();
              },
            ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
}
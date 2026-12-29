import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kk_music/app/router.dart';
import 'package:kk_music/app/theme.dart';
import 'package:kk_music/core/providers.dart';
import 'package:kk_music/core/settings/settings.dart';

class KkMusicApp extends ConsumerWidget {
  const KkMusicApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final settings = ref.watch(settingsProvider).value ?? const AppSettings();

    return MaterialApp.router(
      title: 'kk音乐盒',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light, palette: settings.palette),
      darkTheme: buildTheme(Brightness.dark, palette: settings.palette),
      themeMode: switch (settings.themeMode) {
        AppThemeMode.system => ThemeMode.system,
        AppThemeMode.light => ThemeMode.light,
        AppThemeMode.dark => ThemeMode.dark,
      },
      routerConfig: router,
    );
  }
}

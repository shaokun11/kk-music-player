import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

enum AppThemeMode { system, light, dark }

enum RepeatMode { off, all, one }

/// 配色方案 id；中文名与种子色见 app/theme.dart
enum AppPalette { mistBlue, warmApricot, duskViolet, rose, graphite, moss }

class AppSettings {
  final bool autoScanOnStart;
  final int minDurationSeconds;
  final int? maxDurationSeconds;
  final List<String> excludedFolders;
  final List<String> customFolders;

  /// 手动添加的文件夹：不受最短时长与排除文件夹规则限制。
  final List<String> manualFolders;
  final bool scanHiddenFolders;
  final bool onlineLyrics;
  final bool showTranslation;
  final double lyricFontScale;
  final bool pauseOnHeadsetDisconnect;
  final AppThemeMode themeMode;
  final AppPalette palette;

  const AppSettings({
    this.autoScanOnStart = true,
    this.minDurationSeconds = 60,
    this.maxDurationSeconds,
    this.excludedFolders = const [],
    this.customFolders = const [],
    this.manualFolders = const [],
    this.scanHiddenFolders = false,
    this.onlineLyrics = true,
    this.showTranslation = true,
    this.lyricFontScale = 1.0,
    this.pauseOnHeadsetDisconnect = true,
    this.themeMode = AppThemeMode.system,
    this.palette = AppPalette.mistBlue,
  });

  factory AppSettings.fromJson(Map<String, dynamic> json) => AppSettings(
    autoScanOnStart: json['autoScanOnStart'] as bool? ?? true,
    minDurationSeconds: json['minDurationSeconds'] as int? ?? 60,
    maxDurationSeconds: json['maxDurationSeconds'] as int?,
    excludedFolders:
        (json['excludedFolders'] as List<dynamic>?)?.cast<String>() ?? const [],
    customFolders:
        (json['customFolders'] as List<dynamic>?)?.cast<String>() ?? const [],
    manualFolders:
        (json['manualFolders'] as List<dynamic>?)?.cast<String>() ?? const [],
    scanHiddenFolders: json['scanHiddenFolders'] as bool? ?? false,
    onlineLyrics: json['onlineLyrics'] as bool? ?? true,
    showTranslation: json['showTranslation'] as bool? ?? true,
    lyricFontScale: (json['lyricFontScale'] as num?)?.toDouble() ?? 1.0,
    pauseOnHeadsetDisconnect: json['pauseOnHeadsetDisconnect'] as bool? ?? true,
    themeMode: AppThemeMode.values.firstWhere(
      (e) => e.name == json['themeMode'],
      orElse: () => AppThemeMode.system,
    ),
    palette: AppPalette.values.firstWhere(
      (e) => e.name == json['palette'],
      orElse: () => AppPalette.mistBlue,
    ),
  );

  Map<String, dynamic> toJson() => {
    'autoScanOnStart': autoScanOnStart,
    'minDurationSeconds': minDurationSeconds,
    'maxDurationSeconds': maxDurationSeconds,
    'excludedFolders': excludedFolders,
    'customFolders': customFolders,
    'manualFolders': manualFolders,
    'scanHiddenFolders': scanHiddenFolders,
    'onlineLyrics': onlineLyrics,
    'showTranslation': showTranslation,
    'lyricFontScale': lyricFontScale,
    'pauseOnHeadsetDisconnect': pauseOnHeadsetDisconnect,
    'themeMode': themeMode.name,
    'palette': palette.name,
  };

  AppSettings copyWith({
    bool? autoScanOnStart,
    int? minDurationSeconds,
    Object? maxDurationSeconds = _unset,
    List<String>? excludedFolders,
    List<String>? customFolders,
    List<String>? manualFolders,
    bool? scanHiddenFolders,
    bool? onlineLyrics,
    bool? showTranslation,
    double? lyricFontScale,
    bool? pauseOnHeadsetDisconnect,
    AppThemeMode? themeMode,
    AppPalette? palette,
  }) => AppSettings(
    autoScanOnStart: autoScanOnStart ?? this.autoScanOnStart,
    minDurationSeconds: minDurationSeconds ?? this.minDurationSeconds,
    maxDurationSeconds: identical(maxDurationSeconds, _unset)
        ? this.maxDurationSeconds
        : maxDurationSeconds as int?,
    excludedFolders: excludedFolders ?? this.excludedFolders,
    customFolders: customFolders ?? this.customFolders,
    manualFolders: manualFolders ?? this.manualFolders,
    scanHiddenFolders: scanHiddenFolders ?? this.scanHiddenFolders,
    onlineLyrics: onlineLyrics ?? this.onlineLyrics,
    showTranslation: showTranslation ?? this.showTranslation,
    lyricFontScale: lyricFontScale ?? this.lyricFontScale,
    pauseOnHeadsetDisconnect:
        pauseOnHeadsetDisconnect ?? this.pauseOnHeadsetDisconnect,
    themeMode: themeMode ?? this.themeMode,
    palette: palette ?? this.palette,
  );
}

const _unset = Object();

class SettingsRepository {
  static const _key = 'kk_music_settings_v1';

  final SharedPreferences _prefs;

  const SettingsRepository(this._prefs);

  AppSettings load() {
    final raw = _prefs.getString(_key);
    if (raw == null || raw.isEmpty) return const AppSettings();
    try {
      return AppSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const AppSettings();
    }
  }

  Future<void> save(AppSettings settings) =>
      _prefs.setString(_key, jsonEncode(settings.toJson()));
}

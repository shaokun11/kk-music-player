import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kk_music/core/db/database.dart';
import 'package:kk_music/core/platform/media_store_api.dart';
import 'package:kk_music/core/providers.dart';
import 'package:kk_music/core/settings/settings.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ScanState {
  final bool isScanning;
  final int discovered;
  final int saved;
  final int skipped;
  final String? error;
  final DateTime? lastScanAt;
  final bool permissionGranted;

  const ScanState({
    this.isScanning = false,
    this.discovered = 0,
    this.saved = 0,
    this.skipped = 0,
    this.error,
    this.lastScanAt,
    this.permissionGranted = false,
  });

  bool get hasError => error != null;

  ScanState copyWith({
    bool? isScanning,
    int? discovered,
    int? saved,
    int? skipped,
    String? error,
    bool clearError = false,
    DateTime? lastScanAt,
    bool? permissionGranted,
  }) => ScanState(
    isScanning: isScanning ?? this.isScanning,
    discovered: discovered ?? this.discovered,
    saved: saved ?? this.saved,
    skipped: skipped ?? this.skipped,
    error: clearError ? null : (error ?? this.error),
    lastScanAt: lastScanAt ?? this.lastScanAt,
    permissionGranted: permissionGranted ?? this.permissionGranted,
  );
}

class ScanNotifier extends Notifier<ScanState> {
  static const _lastScanKey = 'kk_last_scan_epoch';

  @override
  ScanState build() {
    unawaited(_restore());
    return const ScanState();
  }

  Future<void> _restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final epoch = prefs.getInt(_lastScanKey);
      final granted = await ref.read(mediaStoreProvider).hasPermission();
      final songs = await ref.read(databaseProvider).allSongs();
      state = ScanState(
        lastScanAt: epoch == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(epoch * 1000),
        permissionGranted: granted,
        saved: songs.where((song) => !song.isMissing).length,
      );
    } catch (_) {
      // ignore
    }
  }

  Future<bool> ensurePermission() async {
    final api = ref.read(mediaStoreProvider);
    if (await api.hasPermission()) {
      state = state.copyWith(permissionGranted: true);
      return true;
    }
    await Permission.audio.request();
    if (await api.hasPermission()) {
      state = state.copyWith(permissionGranted: true);
      return true;
    }
    await Permission.storage.request();
    final granted = await api.hasPermission();
    state = state.copyWith(permissionGranted: granted);
    return granted;
  }

  Future<void> requestNotificationPermission() async {
    try {
      await Permission.notification.request();
    } catch (_) {
      // ignore: 部分系统不需要该权限
    }
  }

  Future<void> scanIfNeeded() async {
    final settings = ref.read(settingsProvider).value ?? const AppSettings();
    if (!settings.autoScanOnStart) return;
    if (!await ensurePermission()) return;
    final songs = await ref.read(databaseProvider).allSongs();
    if (songs.where((s) => !s.isMissing).isEmpty) {
      await scan(full: true);
    }
  }

  Future<void> scan({bool full = false}) async {
    if (state.isScanning) return;
    state = state.copyWith(
      isScanning: true,
      clearError: true,
      discovered: 0,
      saved: 0,
      skipped: 0,
    );
    try {
      final granted = await ensurePermission();
      if (!granted) {
        state = state.copyWith(isScanning: false, error: '未获得音乐读取权限');
        return;
      }
      await requestNotificationPermission();

      final settings = ref.read(settingsProvider).value ?? const AppSettings();
      final api = ref.read(mediaStoreProvider);
      final db = ref.read(databaseProvider);

      int since = 0;
      if (!full) {
        final prefs = await SharedPreferences.getInstance();
        since = prefs.getInt(_lastScanKey) ?? 0;
      }

      final minDurationMs = settings.minDurationSeconds * 1000;
      final maxDurationMs = settings.maxDurationSeconds == null
          ? null
          : settings.maxDurationSeconds! * 1000;

      final mediaStoreSongs = await api.scan(
        minDurationMs: minDurationMs,
        sinceModified: since,
      );
      state = state.copyWith(discovered: mediaStoreSongs.length);

      final companions = <SongsCompanion>[];
      final alivePaths = <String>{};
      var skipped = 0;

      for (final song in mediaStoreSongs) {
        if (_shouldSkip(song, settings, maxDurationMs)) {
          skipped++;
          continue;
        }
        alivePaths.add(song.path);
        companions.add(_toCompanion(song));
      }

      for (final folder in settings.customFolders) {
        final treeSongs = await api.scanFolder(folder);
        for (final song in treeSongs) {
          if (_shouldSkip(song, settings, maxDurationMs)) {
            skipped++;
            continue;
          }
          alivePaths.add(song.path);
          companions.add(_toCompanion(song));
        }
      }

      final existing = await db.songsByPaths(
        companions.map((entry) => entry.path.value).toList(),
      );
      final existingByPath = {for (final song in existing) song.path: song};
      final merged = [
        for (final entry in companions)
          _withUserData(entry, existingByPath[entry.path.value]),
      ];

      await db.upsertSongs(merged);
      if (full) {
        await db.markMissingExcept(alivePaths);
      }

      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(
        _lastScanKey,
        DateTime.now().millisecondsSinceEpoch ~/ 1000,
      );

      state = state.copyWith(
        isScanning: false,
        discovered: companions.length + skipped,
        saved: companions.length,
        skipped: skipped,
        lastScanAt: DateTime.now(),
        permissionGranted: true,
      );
    } catch (error) {
      state = state.copyWith(
        isScanning: false,
        error: '扫描失败：${_shortError(error)}',
      );
    }
  }

  bool _shouldSkip(ScannedSong song, AppSettings settings, int? maxDurationMs) {
    if (song.durationMs <= 0) return true;
    if (song.durationMs < settings.minDurationSeconds * 1000) return true;
    if (maxDurationMs != null && song.durationMs > maxDurationMs) return true;
    if (_isExcluded(song.folderPath, settings.excludedFolders)) return true;
    if (!settings.scanHiddenFolders && _hasHiddenSegment(song.folderPath)) {
      return true;
    }
    return false;
  }

  bool _isExcluded(String folderPath, List<String> excludedFolders) {
    if (folderPath.isEmpty) return false;
    final normalized = folderPath.replaceAll('\\', '/');
    for (final rule in excludedFolders) {
      final cleaned = rule.replaceAll('\\', '/');
      if (cleaned.isEmpty) continue;
      if (normalized == cleaned || normalized.startsWith('$cleaned/')) {
        return true;
      }
    }
    return false;
  }

  bool _hasHiddenSegment(String path) {
    if (path.isEmpty) return false;
    return path
        .split(RegExp(r'[\\/]'))
        .where((segment) => segment.isNotEmpty)
        .any((segment) => segment.startsWith('.'));
  }

  String _shortError(Object error) {
    final text = error.toString();
    return text.length > 160 ? '${text.substring(0, 160)}…' : text;
  }

  SongsCompanion _toCompanion(ScannedSong song, {Song? old}) {
    return SongsCompanion.insert(
      path: song.path,
      uri: song.uri,
      title: song.title.trim().isEmpty ? song.path.split('/').last : song.title,
      artist: Value(song.artist),
      album: Value(song.album),
      albumId: Value(song.albumId),
      albumArtist: Value(song.albumArtist),
      track: Value(song.track),
      year: Value(song.year),
      durationMs: Value(song.durationMs),
      sizeBytes: Value(song.sizeBytes),
      mimeType: Value(song.mimeType),
      dateModified: Value(song.dateModified * 1000),
      dateAdded: Value(song.dateAdded * 1000),
      folderPath: Value(song.folderPath),
      source: Value(song.source),
      isFavorite: Value(old?.isFavorite ?? false),
      playCount: Value(old?.playCount ?? 0),
      lastPlayedAt: Value(old?.lastPlayedAt),
      isMissing: const Value(false),
    );
  }

  SongsCompanion _withUserData(SongsCompanion entry, Song? old) {
    if (old == null) return entry;
    return entry.copyWith(
      isFavorite: Value(old.isFavorite),
      playCount: Value(old.playCount),
      lastPlayedAt: Value(old.lastPlayedAt),
    );
  }
}

final scanProvider = NotifierProvider<ScanNotifier, ScanState>(
  ScanNotifier.new,
);

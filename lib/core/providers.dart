import 'dart:async';
import 'dart:typed_data';

import 'package:kk_music/core/audio/audio_handler.dart';
import 'package:kk_music/core/db/database.dart';
import 'package:kk_music/core/platform/media_store_api.dart';
import 'package:kk_music/core/settings/settings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

final audioHandlerProvider = Provider<KkAudioHandler>(
  (ref) => throw UnimplementedError('audioHandlerProvider 必须在 main 中覆盖'),
);

final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('sharedPreferencesProvider 必须在 main 中覆盖'),
);

final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(() => unawaited(db.close()));
  return db;
});

final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => SettingsRepository(ref.watch(sharedPreferencesProvider)),
);

class SettingsNotifier extends AsyncNotifier<AppSettings> {
  @override
  Future<AppSettings> build() => Future.value(
        ref.watch(settingsRepositoryProvider).load(),
      );

  Future<void> mutate(AppSettings Function(AppSettings) mutate) async {
    final current = state.value ?? const AppSettings();
    final next = mutate(current);
    state = AsyncData(next);
    await ref.read(settingsRepositoryProvider).save(next);
  }
}

final settingsProvider =
    AsyncNotifierProvider<SettingsNotifier, AppSettings>(SettingsNotifier.new);

final mediaStoreProvider = Provider<MediaStoreApi>((ref) => MediaStoreApi());

class ArtworkCache {
  final MediaStoreApi api;
  final Map<String, Uint8List> _cache = {};
  final Map<String, Future<Uint8List?>> _inFlight = {};
  final List<String> _order = [];

  static const int maxEntries = 160;

  ArtworkCache(this.api);

  Future<Uint8List?> get(String key, String uri) async {
    final hit = _cache[key];
    if (hit != null) {
      _order
        ..remove(key)
        ..add(key);
      return hit;
    }
    final pending = _inFlight[key];
    if (pending != null) return pending;

    final future = () async {
      final bytes = await api.artwork(uri);
      if (bytes != null && bytes.isNotEmpty) {
        if (_cache.length >= maxEntries && _order.isNotEmpty) {
          final evicted = _order.removeAt(0);
          _cache.remove(evicted);
        }
        _cache[key] = bytes;
        _order.add(key);
      }
      return bytes;
    }();

    _inFlight[key] = future;
    try {
      return await future;
    } finally {
      _inFlight.remove(key);
    }
  }
}

final artworkCacheProvider = Provider<ArtworkCache>(
  (ref) => ArtworkCache(ref.watch(mediaStoreProvider)),
);

/// key = 去重键（通常是 albumId），uri = 用于读取内嵌封面的音频地址
final artworkProvider =
    FutureProvider.autoDispose.family<Uint8List?, (String, String)>(
  (ref, args) {
    final (key, uri) = args;
    return ref.watch(artworkCacheProvider).get(key, uri);
  },
);
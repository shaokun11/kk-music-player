import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:kk_music/core/audio/audio_handler.dart';
import 'package:kk_music/core/db/database.dart';
import 'package:kk_music/core/platform/media_store_api.dart';
import 'package:kk_music/core/settings/settings.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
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

/// 应用版本（来自 APK 的 versionName / versionCode，CI 按 tag 注入）。
final appVersionProvider = FutureProvider<({String version, String build})>((
  ref,
) async {
  try {
    final info = await PackageInfo.fromPlatform();
    return (version: info.version, build: info.buildNumber);
  } catch (_) {
    return (version: '', build: '');
  }
});

final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => SettingsRepository(ref.watch(sharedPreferencesProvider)),
);

class SettingsNotifier extends AsyncNotifier<AppSettings> {
  @override
  Future<AppSettings> build() =>
      Future.value(ref.watch(settingsRepositoryProvider).load());

  Future<void> mutate(AppSettings Function(AppSettings) mutate) async {
    final current = state.value ?? const AppSettings();
    final next = mutate(current);
    state = AsyncData(next);
    await ref.read(settingsRepositoryProvider).save(next);
  }
}

final settingsProvider = AsyncNotifierProvider<SettingsNotifier, AppSettings>(
  SettingsNotifier.new,
);

final mediaStoreProvider = Provider<MediaStoreApi>((ref) => MediaStoreApi());

/// 用户「从曲库移除」的歌曲，可在「已移除的歌曲」页面恢复。
final hiddenSongsProvider = StreamProvider<List<Song>>((ref) {
  return ref.watch(databaseProvider).watchHiddenSongs();
});

class ArtworkCache {
  final MediaStoreApi api;

  /// 缓存目录提供者；通知栏/锁屏封面需要落盘成文件，由原生端按路径读取。
  /// 测试时可注入临时目录。
  final Future<Directory> Function()? cacheDirectory;
  final Map<String, Uint8List> _cache = {};
  final Map<String, Future<Uint8List?>> _inFlight = {};
  final List<String> _order = [];

  static const int maxEntries = 160;

  /// 磁盘封面文件上限，超出后删除最旧的
  static const int maxFiles = 240;

  ArtworkCache(this.api, {this.cacheDirectory});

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

  /// 返回封面文件的绝对路径，供 audio_service 的 `artCacheFile` 使用
  /// （Android 与 iOS 原生端都按该路径解码）。没有封面或写盘失败返回 null。
  Future<String?> fileFor(String key, String uri) async {
    final bytes = await get(key, uri);
    if (bytes == null || bytes.isEmpty) return null;
    try {
      final dir = await _artworkDir();
      final file = File(
        '${dir.path}${Platform.pathSeparator}${_fileName(key, bytes)}',
      );
      if (!await file.exists() || await file.length() != bytes.length) {
        await file.writeAsBytes(bytes, flush: false);
      }
      unawaited(_trim(dir));
      return file.path;
    } catch (_) {
      return null;
    }
  }

  Future<Directory> _artworkDir() async {
    final base =
        await (cacheDirectory?.call() ?? getApplicationCacheDirectory());
    final dir = Directory('${base.path}${Platform.pathSeparator}artwork');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  /// 文件名 = 键的 FNV-1a 哈希 + 按魔数判断的扩展名（JPEG 以外的内嵌封面多为 PNG）
  static String _fileName(String key, Uint8List bytes) {
    final isPng =
        bytes.length > 3 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47;
    return '${_fnv1a(key)}.${isPng ? 'png' : 'jpg'}';
  }

  static String _fnv1a(String input) {
    var hash = 0x811C9DC5;
    for (final unit in input.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }

  Future<void> _trim(Directory dir) async {
    try {
      final files = await dir
          .list()
          .where((entity) => entity is File)
          .cast<File>()
          .toList();
      if (files.length <= maxFiles) return;
      final stamped = <(File, DateTime)>[];
      for (final file in files) {
        stamped.add((file, (await file.stat()).modified));
      }
      stamped.sort((a, b) => a.$2.compareTo(b.$2));
      for (final (file, _) in stamped.take(files.length - maxFiles)) {
        await file.delete();
      }
    } catch (_) {
      // ignore: 清理失败不影响使用
    }
  }
}

final artworkCacheProvider = Provider<ArtworkCache>(
  (ref) => ArtworkCache(ref.watch(mediaStoreProvider)),
);

/// key = 去重键（通常是 albumId），uri = 用于读取内嵌封面的音频地址
final artworkProvider = FutureProvider.autoDispose
    .family<Uint8List?, (String, String)>((ref, args) {
      final (key, uri) = args;
      return ref.watch(artworkCacheProvider).get(key, uri);
    });

/// 播放页被收起（收起按钮 / 返回键 / 系统返回手势）时计数 +1。
/// 歌曲列表只监听它：从播放页回到列表时定位到正在播放的曲目。
/// 关闭弹窗、删除歌曲、切歌、切换标签页都不会触发，避免挪动用户正在浏览的位置。
class PlayerPageDismissNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void dismiss() => state++;
}

final playerPageDismissProvider =
    NotifierProvider<PlayerPageDismissNotifier, int>(
      PlayerPageDismissNotifier.new,
    );

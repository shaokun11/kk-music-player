import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:kk_music/core/db/database.dart';
import 'package:kk_music/core/lyrics/lrc_parser.dart';
import 'package:kk_music/core/platform/media_store_api.dart';
import 'package:kk_music/core/providers.dart';
import 'package:kk_music/core/settings/settings.dart';

class LyricsRepository {
  final MediaStoreApi api;
  final AppDatabase db;
  final http.Client client;

  LyricsRepository({required this.api, required this.db, http.Client? client})
    : client = client ?? http.Client();

  /// 加载顺序：单曲偏好（关闭 / 固定歌词）→ 同名 .lrc → 内嵌 → 缓存 → 在线。
  /// [forceRefresh] 为 true 时跳过缓存重新在线获取。
  Future<ParsedLyrics?> load(
    Song song, {
    required bool allowOnline,
    bool forceRefresh = false,
  }) async {
    final pref = await db.getLyricPref(song.path);
    if (pref?.disabled ?? false) return null;
    final pinned = pref?.pinnedLyrics;
    if (pinned != null && pinned.trim().isNotEmpty) {
      final parsed = parseLrc(pinned, source: 'manual');
      if (!parsed.isEmpty) return parsed;
    }

    final local = await _loadLocal(song);
    if (local != null) return local;

    if (!forceRefresh) {
      final cached = await db.getLyricCache(song.path);
      if (cached != null) {
        final parsed = parseLrc(cached.content, source: cached.source);
        if (!parsed.isEmpty) return parsed;
      }
    }

    if (allowOnline) {
      final online = await _fetchOnline(song);
      if (online != null) return online;
    }

    return null;
  }

  /// 在线搜索候选歌词（LRCLIB），供用户纠正自动匹配错误。
  Future<List<LyricCandidate>> searchOnline(String query) async {
    final items = await _fetchItems({'q': query.trim()});
    return [
      for (final item in items)
        if (LyricCandidate.fromMap(item) case final candidate
            when candidate.lyrics.trim().isNotEmpty)
          candidate,
    ];
  }

  /// 使用用户选中的歌词并固定。
  Future<ParsedLyrics?> pinCandidate(
    Song song,
    LyricCandidate candidate,
  ) async {
    final parsed = parseLrc(candidate.lyrics, source: 'manual');
    if (parsed.isEmpty) return null;
    await db.pinLyrics(song.path, candidate.lyrics);
    return parsed;
  }

  Future<void> pinText(Song song, String text) => db.pinLyrics(song.path, text);

  Future<void> unpin(Song song) => db.pinLyrics(song.path, null);

  Future<void> setDisabled(Song song, bool disabled) =>
      db.setLyricsDisabled(song.path, disabled);

  Future<void> clearCache(Song song) => db.deleteLyricCache(song.path);

  /// 编辑器预填用的原始 LRC：固定歌词优先，其次缓存。
  Future<String> rawLyricsFor(Song song) async =>
      (await db.getLyricPref(song.path))?.pinnedLyrics ??
      (await db.getLyricCache(song.path))?.content ??
      '';

  Future<ParsedLyrics?> _loadLocal(Song song) async {
    try {
      final bytes = await api.readSiblingLyric(
        path: song.path,
        folderUri: song.folderPath,
      );
      if (bytes != null && bytes.isNotEmpty) {
        final text = decodeLyricBytes(bytes);
        final parsed = parseLrc(text, source: 'lrc');
        if (!parsed.isEmpty) {
          await db.putLyricCache(song.path, 'lrc', text);
          return parsed;
        }
      }
    } catch (_) {
      // ignore: 外置歌词读取失败
    }

    try {
      final bytes = await api.readRange(
        uri: song.uri,
        offset: 0,
        length: 1024 * 1024,
      );
      if (bytes != null && bytes.isNotEmpty) {
        final text = extractEmbeddedLyrics(bytes);
        if (text != null && text.trim().isNotEmpty) {
          final parsed = parseLrc(text, source: 'embedded');
          if (!parsed.isEmpty) {
            await db.putLyricCache(song.path, 'embedded', text);
            return parsed;
          }
        }
      }
    } catch (_) {
      // ignore: 内嵌歌词读取失败
    }

    return null;
  }

  Future<ParsedLyrics?> _fetchOnline(Song song) async {
    final title = song.title.trim();
    if (title.isEmpty) return null;
    final artist = song.artist.trim();

    final queries = <Map<String, String>>[
      {'track_name': title, if (artist.isNotEmpty) 'artist_name': artist},
      {'q': title},
    ];

    for (final query in queries) {
      try {
        final items = await _fetchItems(query);
        if (items.isEmpty) continue;
        items.sort(
          (a, b) => _durationDiff(a, song).compareTo(_durationDiff(b, song)),
        );
        for (final item in items) {
          final synced = item['syncedLyrics'];
          final plain = item['plainLyrics'];
          final raw = synced is String && synced.trim().isNotEmpty
              ? synced
              : (plain is String ? plain : null);
          if (raw == null || raw.trim().isEmpty) continue;
          final parsed = parseLrc(raw, source: 'lrclib');
          if (parsed.isEmpty) continue;
          await db.putLyricCache(song.path, 'lrclib', raw);
          return parsed;
        }
      } catch (_) {
        continue;
      }
    }
    return null;
  }

  Future<List<Map<String, dynamic>>> _fetchItems(
    Map<String, String> query,
  ) async {
    final uri = Uri.https('lrclib.net', '/api/search', query);
    final response = await client
        .get(
          uri,
          headers: const {
            'User-Agent': 'kk-music/1.0 (local music player)',
            'Accept': 'application/json',
          },
        )
        .timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) return const [];
    final data = jsonDecode(utf8.decode(response.bodyBytes));
    if (data is! List) return const [];
    return data.whereType<Map<String, dynamic>>().toList();
  }

  int _durationDiff(Map<String, dynamic> item, Song song) {
    final duration = item['duration'];
    if (duration is! num || song.durationMs <= 0) return 1 << 20;
    return (duration * 1000 - song.durationMs).abs().toInt();
  }
}

final lyricsRepositoryProvider = Provider<LyricsRepository>(
  (ref) => LyricsRepository(
    api: ref.watch(mediaStoreProvider),
    db: ref.watch(databaseProvider),
  ),
);

/// 单曲歌词偏好（关闭 / 固定歌词），变化时自动重载歌词。
final lyricPrefProvider = StreamProvider.autoDispose.family<LyricPref?, String>(
  (ref, songPath) {
    return ref.watch(databaseProvider).watchLyricPref(songPath);
  },
);

final lyricsProvider = FutureProvider.autoDispose.family<ParsedLyrics?, Song>((
  ref,
  song,
) {
  ref.watch(lyricPrefProvider(song.path));
  final repository = ref.watch(lyricsRepositoryProvider);
  final settings = ref.watch(settingsProvider).value ?? const AppSettings();
  return repository.load(song, allowOnline: settings.onlineLyrics);
});

/// LRCLIB 搜索结果中的一条候选歌词。
class LyricCandidate {
  final String title;
  final String artist;
  final String album;
  final int durationMs;
  final String? syncedLyrics;
  final String? plainLyrics;

  const LyricCandidate({
    required this.title,
    required this.artist,
    required this.album,
    required this.durationMs,
    this.syncedLyrics,
    this.plainLyrics,
  });

  factory LyricCandidate.fromMap(Map<String, dynamic> item) => LyricCandidate(
    title: item['trackName'] as String? ?? '',
    artist: item['artistName'] as String? ?? '',
    album: item['albumName'] as String? ?? '',
    durationMs: ((item['duration'] as num?)?.toDouble() ?? 0).round() * 1000,
    syncedLyrics: item['syncedLyrics'] as String?,
    plainLyrics: item['plainLyrics'] as String?,
  );

  /// 优先带时间轴的歌词
  String get lyrics {
    final synced = syncedLyrics;
    if (synced != null && synced.trim().isNotEmpty) return synced;
    return plainLyrics ?? '';
  }

  bool get synced => syncedLyrics != null && syncedLyrics!.trim().isNotEmpty;
}

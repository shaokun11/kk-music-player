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

  LyricsRepository({
    required this.api,
    required this.db,
    http.Client? client,
  }) : client = client ?? http.Client();

  Future<ParsedLyrics?> load(
    Song song, {
    required bool allowOnline,
  }) async {
    final local = await _loadLocal(song);
    if (local != null) return local;

    final cached = await db.getLyricCache(song.path);
    if (cached != null) {
      final parsed = parseLrc(cached.content, source: cached.source);
      if (!parsed.isEmpty) return parsed;
    }

    if (allowOnline) {
      final online = await _fetchOnline(song);
      if (online != null) return online;
    }

    return null;
  }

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
      {
        'track_name': title,
        if (artist.isNotEmpty) 'artist_name': artist,
      },
      {'q': title},
    ];

    for (final query in queries) {
      try {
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
        if (response.statusCode != 200) continue;
        final data = jsonDecode(utf8.decode(response.bodyBytes));
        if (data is! List) continue;
        final items = data.whereType<Map<String, dynamic>>().toList();
        if (items.isEmpty) continue;
        items.sort((a, b) => _durationDiff(a, song).compareTo(
              _durationDiff(b, song),
            ));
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

final lyricsProvider =
    FutureProvider.autoDispose.family<ParsedLyrics?, Song>((ref, song) {
  final repository = ref.watch(lyricsRepositoryProvider);
  final settings = ref.watch(settingsProvider).value ?? const AppSettings();
  return repository.load(song, allowOnline: settings.onlineLyrics);
});
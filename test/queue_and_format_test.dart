import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:kk_music/core/audio/queue_order.dart';
import 'package:kk_music/core/db/database.dart';
import 'package:kk_music/core/utils/format.dart';

Song _song(String path) => Song(
      id: path.hashCode,
      path: path,
      uri: 'file://$path',
      title: path,
      artist: 'artist',
      album: 'album',
      albumId: 'album',
      albumArtist: '',
      track: 0,
      year: 0,
      durationMs: 180000,
      sizeBytes: 0,
      mimeType: 'audio/mpeg',
      dateModified: 0,
      dateAdded: 0,
      folderPath: '/music',
      source: 'mediastore',
      isFavorite: false,
      playCount: 0,
      lastPlayedAt: null,
      isMissing: false,
    );

void main() {
  group('shuffleKeepingCurrent', () {
    test('保持当前歌曲位置不变', () {
      final songs = [_song('a'), _song('b'), _song('c'), _song('d')];
      final result = shuffleKeepingCurrent(songs, _song('c'), Random(42));
      expect(result.length, songs.length);
      expect(result[2].path, 'c');
      expect(result.map((s) => s.path).toSet(), {'a', 'b', 'c', 'd'});
    });

    test('单首歌不变', () {
      final songs = [_song('a')];
      final result = shuffleKeepingCurrent(songs, _song('a'), Random(1));
      expect(result.single.path, 'a');
    });
  });

  group('formatDuration', () {
    test('分钟秒', () {
      expect(formatDuration(const Duration(seconds: 65)), '01:05');
    });

    test('小时', () {
      expect(formatDuration(const Duration(hours: 1, minutes: 2)), '1:02:00');
    });

    test('负数', () {
      expect(formatDuration(const Duration(seconds: -5)), '00:00');
    });
  });
}
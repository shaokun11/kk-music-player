import 'package:flutter_test/flutter_test.dart';
import 'package:kk_music/core/audio/player_controller.dart';
import 'package:kk_music/core/db/database.dart';
import 'package:kk_music/core/settings/settings.dart';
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
  isHidden: false,
  isManual: false,
);

PlayerState _state({
  required List<Song> queue,
  required int index,
  bool shuffle = false,
  List<int> shuffleOrder = const [],
  RepeatMode repeat = RepeatMode.all,
}) => PlayerState(
  queue: queue,
  index: index,
  current: queue[index],
  isPlaying: true,
  position: Duration.zero,
  duration: const Duration(minutes: 3),
  repeatMode: repeat,
  shuffle: shuffle,
  shuffleOrder: shuffleOrder,
  isLoading: false,
);

void main() {
  group('PlayerState 播放顺序', () {
    final songs = [_song('a'), _song('b'), _song('c'), _song('d')];

    test('未随机时按源顺序展示，下一首为 index + 1', () {
      final state = _state(queue: songs, index: 1);
      expect(state.playOrder, [0, 1, 2, 3]);
      expect(state.displayOrder, [1, 2, 3, 0]);
      expect(state.nextSong?.path, 'c');
    });

    test('随机时以当前曲目为起点展示实际播放顺序', () {
      final state = _state(
        queue: songs,
        index: 2,
        shuffle: true,
        shuffleOrder: [3, 1, 2, 0],
      );
      expect(state.displayOrder, [2, 0, 3, 1]);
      expect(state.nextSong?.path, 'a');
    });

    test('列表循环：顺序末尾的下一首回到首位', () {
      final state = _state(queue: songs, index: 3, repeat: RepeatMode.all);
      expect(state.displayOrder, [3, 0, 1, 2]);
      expect(state.nextSong?.path, 'a');
    });

    test('顺序播放到头没有下一首', () {
      final state = _state(queue: songs, index: 3, repeat: RepeatMode.off);
      expect(state.nextSong, isNull);
    });

    test('displayOrder 以当前曲目为起点', () {
      final state = _state(queue: songs, index: 2);
      expect(state.displayOrder, [2, 3, 0, 1]);
      expect(state.nextSong?.path, 'd');
    });

    test('shuffleOrder 与队列长度不符时退回源顺序', () {
      final state = _state(
        queue: songs,
        index: 0,
        shuffle: true,
        shuffleOrder: [1, 2],
      );
      expect(state.displayOrder, [0, 1, 2, 3]);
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

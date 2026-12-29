import 'dart:math';

import 'package:kk_music/core/db/database.dart';

/// 随机播放时保持当前歌曲在队列中的位置不变，其余歌曲洗牌。
List<Song> shuffleKeepingCurrent(
  List<Song> songs,
  Song? current,
  Random random,
) {
  if (songs.length < 2) return List.of(songs);
  final others = songs.where((s) => s.path != current?.path).toList()
    ..shuffle(random);
  final index = current == null
      ? 0
      : songs
            .indexWhere((s) => s.path == current.path)
            .clamp(0, songs.length - 1);
  final result = <Song>[];
  var cursor = 0;
  for (var i = 0; i < songs.length; i++) {
    if (i == index && current != null) {
      result.add(current);
    } else {
      result.add(others[cursor++]);
    }
  }
  return result;
}

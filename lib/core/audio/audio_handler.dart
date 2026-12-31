import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart';
import 'package:kk_music/core/audio/audio_interruption.dart';
import 'package:kk_music/core/db/database.dart';

/// 后台播放核心：前台服务 + MediaSession + 通知栏 + 耳机线控。
class KkAudioHandler extends BaseAudioHandler with SeekHandler {
  final AudioPlayer player;

  /// 音频打断处理：临时失焦收到恢复事件后续播，永久失焦由原生层观察打断方停止后续播。
  final AudioInterruptionController interruptions;

  void Function()? onNext;
  void Function()? onPrevious;

  List<Song> _songs = const [];
  String? _currentMediaId;
  String? _currentArt;
  String? _artFile;
  String? _artFor;

  KkAudioHandler(this.player, {AudioInterruptionController? interruptions})
    : interruptions = interruptions ?? AudioInterruptionController(player) {
    player.playbackEventStream.listen((_) => _broadcast());
    player.playerStateStream.listen((_) => _broadcast());
    player.currentIndexStream.listen((_) => _broadcast());
    player.durationStream.listen((_) => _broadcast());
    unawaited(this.interruptions.start());
  }

  Future<void> loadQueue(List<Song> songs, int initialIndex) async {
    _songs = List.of(songs);
    if (songs.isEmpty) {
      _currentMediaId = null;
      await interruptions.onUserAction();
      await player.stop();
      return;
    }
    final index = initialIndex.clamp(0, songs.length - 1);
    final sources = <AudioSource>[
      for (final song in songs)
        AudioSource.uri(
          Uri.parse(song.uri),
          tag: _mediaItemOf(song, _artFor == song.path ? _artFile : null),
        ),
    ];
    await player.setAudioSources(sources, initialIndex: index);
    _pushMediaItem(songs[index]);
  }

  MediaItem _mediaItemOf(Song song, String? artFile) => MediaItem(
    id: song.path,
    title: song.displayTitle,
    artist: song.displayArtist,
    album: song.displayAlbum,
    duration: song.durationMs > 0
        ? Duration(milliseconds: song.durationMs)
        : null,
    // audio_service 的 Android/iOS 原生端都按 extras['artCacheFile'] 读取封面文件
    artUri: artFile == null ? null : Uri.file(artFile),
    extras: artFile == null ? null : {'artCacheFile': artFile},
  );

  /// 构造带媒体信息的音频源，供原地插入队列使用。
  AudioSource sourceOf(Song song) => AudioSource.uri(
    Uri.parse(song.uri),
    tag: _mediaItemOf(song, _artFor == song.path ? _artFile : null),
  );

  /// 封面落盘后刷新通知栏 / 锁屏封面。
  void setArtwork(String songPath, String? artFile) {
    _artFor = songPath;
    _artFile = artFile;
    if (_currentMediaId != songPath) return;
    final index = player.currentIndex ?? 0;
    if (index < 0 || index >= _songs.length || _songs[index].path != songPath) {
      return;
    }
    _pushMediaItem(_songs[index]);
  }

  void _pushMediaItem(Song song) {
    final art = _artFor == song.path ? _artFile : null;
    if (_currentMediaId == song.path && art == _currentArt) return;
    _currentMediaId = song.path;
    _currentArt = art;
    mediaItem.add(_mediaItemOf(song, art));
  }

  void _broadcast() {
    // 原生层据此在系统播放状态回调里把自己的播放器排除在外
    interruptions.setPlaying(player.playing);
    final index = player.currentIndex ?? 0;
    if (index >= 0 && index < _songs.length) {
      _pushMediaItem(_songs[index]);
    }
    playbackState.add(
      PlaybackState(
        controls: [
          MediaControl.skipToPrevious,
          if (player.playing) MediaControl.pause else MediaControl.play,
          MediaControl.skipToNext,
        ],
        systemActions: const {
          MediaAction.seek,
          MediaAction.seekForward,
          MediaAction.seekBackward,
        },
        androidCompactActionIndices: const [0, 1, 2],
        processingState: _processingState,
        playing: player.playing,
        updatePosition: player.position,
        bufferedPosition: player.bufferedPosition,
        speed: player.speed,
        queueIndex: index,
      ),
    );
  }

  AudioProcessingState get _processingState {
    switch (player.processingState) {
      case ProcessingState.idle:
        return AudioProcessingState.idle;
      case ProcessingState.loading:
        return AudioProcessingState.loading;
      case ProcessingState.buffering:
        return AudioProcessingState.buffering;
      case ProcessingState.ready:
        return AudioProcessingState.ready;
      case ProcessingState.completed:
        return AudioProcessingState.completed;
    }
  }

  /// 用户主动播放（界面 / 通知栏 / 耳机线控），取消打断后的自动续播。
  @override
  Future<void> play() async {
    await interruptions.onUserAction();
    await player.play();
  }

  @override
  Future<void> pause() async {
    await interruptions.onUserAction();
    await player.pause();
  }

  @override
  Future<void> seek(Duration position) => player.seek(position);

  @override
  Future<void> skipToNext() async => onNext?.call();

  @override
  Future<void> skipToPrevious() async => onPrevious?.call();

  @override
  Future<void> stop() async {
    await interruptions.onUserAction();
    await player.stop();
    _currentMediaId = null;
    _currentArt = null;
    _artFile = null;
    _artFor = null;
    playbackState.add(
      PlaybackState(
        processingState: AudioProcessingState.idle,
        playing: false,
        systemActions: const {},
      ),
    );
  }

  @override
  Future<void> onTaskRemoved() async {
    if (!player.playing) await stop();
  }
}

import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart';
import 'package:kk_music/core/db/database.dart';

/// 后台播放核心：前台服务 + MediaSession + 通知栏 + 耳机线控。
class KkAudioHandler extends BaseAudioHandler with SeekHandler {
  final AudioPlayer player;

  void Function()? onNext;
  void Function()? onPrevious;

  List<Song> _songs = const [];
  String? _currentMediaId;

  KkAudioHandler(this.player) {
    player.playbackEventStream.listen((_) => _broadcast());
    player.playerStateStream.listen((_) => _broadcast());
    player.currentIndexStream.listen((_) => _broadcast());
    player.durationStream.listen((_) => _broadcast());
  }

  Future<void> loadQueue(List<Song> songs, int initialIndex) async {
    _songs = List.of(songs);
    if (songs.isEmpty) {
      _currentMediaId = null;
      await player.stop();
      return;
    }
    final index = initialIndex.clamp(0, songs.length - 1);
    final sources = <AudioSource>[
      for (final song in songs)
        AudioSource.uri(
          Uri.parse(song.uri),
          tag: _mediaItemOf(song),
        ),
    ];
    await player.setAudioSources(sources, initialIndex: index);
    _pushMediaItem(songs[index]);
  }

  MediaItem _mediaItemOf(Song song) => MediaItem(
        id: song.path,
        title: song.displayTitle,
        artist: song.displayArtist,
        album: song.displayAlbum,
        duration: song.durationMs > 0
            ? Duration(milliseconds: song.durationMs)
            : null,
      );

  void _pushMediaItem(Song song) {
    if (_currentMediaId == song.path) return;
    _currentMediaId = song.path;
    mediaItem.add(_mediaItemOf(song));
  }

  void _broadcast() {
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

  @override
  Future<void> play() => player.play();

  @override
  Future<void> pause() => player.pause();

  @override
  Future<void> seek(Duration position) => player.seek(position);

  @override
  Future<void> skipToNext() async => onNext?.call();

  @override
  Future<void> skipToPrevious() async => onPrevious?.call();

  @override
  Future<void> stop() async {
    await player.stop();
    _currentMediaId = null;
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
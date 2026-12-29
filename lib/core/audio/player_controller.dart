import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:just_audio/just_audio.dart';
import 'package:kk_music/core/audio/audio_handler.dart';
import 'package:kk_music/core/audio/queue_order.dart';
import 'package:kk_music/core/db/database.dart';
import 'package:kk_music/core/providers.dart';
import 'package:kk_music/core/settings/settings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PlayerState {
  final List<Song> queue;
  final int index;
  final Song? current;
  final bool isPlaying;
  final Duration position;
  final Duration duration;
  final RepeatMode repeatMode;
  final bool shuffle;
  final bool isLoading;

  const PlayerState({
    required this.queue,
    required this.index,
    required this.current,
    required this.isPlaying,
    required this.position,
    required this.duration,
    required this.repeatMode,
    required this.shuffle,
    required this.isLoading,
  });

  static const empty = PlayerState(
    queue: [],
    index: -1,
    current: null,
    isPlaying: false,
    position: Duration.zero,
    duration: Duration.zero,
    repeatMode: RepeatMode.all,
    shuffle: false,
    isLoading: false,
  );

  bool get hasQueue => queue.isNotEmpty;
  bool get hasNext => index >= 0 && index + 1 < queue.length;
  bool get hasPrevious => index > 0;

  Song? get nextSong => hasNext ? queue[index + 1] : null;

  double get progress {
    if (duration.inMilliseconds <= 0) return 0;
    final value = position.inMilliseconds / duration.inMilliseconds;
    return value.clamp(0.0, 1.0);
  }

  PlayerState copyWith({
    List<Song>? queue,
    int? index,
    Song? current,
    bool? isPlaying,
    Duration? position,
    Duration? duration,
    RepeatMode? repeatMode,
    bool? shuffle,
    bool? isLoading,
  }) => PlayerState(
    queue: queue ?? this.queue,
    index: index ?? this.index,
    current: current ?? this.current,
    isPlaying: isPlaying ?? this.isPlaying,
    position: position ?? this.position,
    duration: duration ?? this.duration,
    repeatMode: repeatMode ?? this.repeatMode,
    shuffle: shuffle ?? this.shuffle,
    isLoading: isLoading ?? this.isLoading,
  );
}

class PlayerNotifier extends Notifier<PlayerState> {
  late final KkAudioHandler _handler;
  late final AppDatabase _db;

  List<Song> _originalOrder = const [];
  final List<StreamSubscription<void>> _subscriptions = [];

  @override
  PlayerState build() {
    _handler = ref.watch(audioHandlerProvider);
    _db = ref.watch(databaseProvider);
    _handler.onNext = () => unawaited(next());
    _handler.onPrevious = () => unawaited(previous());
    _listen();
    unawaited(_restore());
    ref.onDispose(() {
      for (final subscription in _subscriptions) {
        unawaited(subscription.cancel());
      }
      unawaited(_save());
    });
    return PlayerState.empty;
  }

  void _listen() {
    final player = _handler.player;
    _subscriptions.add(
      player.playerStateStream.listen((event) {
        if (state.isPlaying != event.playing) {
          state = state.copyWith(isPlaying: event.playing);
        }
      }),
    );
    _subscriptions.add(
      player.currentIndexStream.listen((index) {
        if (index == null || index < 0 || index >= state.queue.length) return;
        if (index == state.index) return;
        state = PlayerState(
          queue: state.queue,
          index: index,
          current: state.queue[index],
          isPlaying: state.isPlaying,
          position: Duration.zero,
          duration: state.queue[index].duration,
          repeatMode: state.repeatMode,
          shuffle: state.shuffle,
          isLoading: false,
        );
        unawaited(_recordPlay(state.queue[index]));
        unawaited(_syncArtwork());
        unawaited(_save());
      }),
    );
    _subscriptions.add(
      player.positionStream.listen((position) {
        if ((position - state.position).inMilliseconds.abs() < 250) return;
        state = state.copyWith(
          position: position,
          isPlaying: state.isPlaying,
          isLoading: state.isLoading,
        );
      }),
    );
    _subscriptions.add(
      player.durationStream.listen((duration) {
        if (duration == null || duration == state.duration) return;
        state = state.copyWith(
          duration: duration,
          isPlaying: state.isPlaying,
          isLoading: state.isLoading,
        );
      }),
    );
    _subscriptions.add(
      player.processingStateStream.listen((processing) {
        final loading =
            processing == ProcessingState.loading ||
            processing == ProcessingState.buffering;
        if (loading == state.isLoading) return;
        state = state.copyWith(isLoading: loading, isPlaying: state.isPlaying);
      }),
    );
  }

  LoopMode _loopModeOf(RepeatMode mode) => switch (mode) {
    RepeatMode.off => LoopMode.off,
    RepeatMode.all => LoopMode.all,
    RepeatMode.one => LoopMode.one,
  };

  Future<void> playAll(List<Song> songs, {int index = 0}) async {
    if (songs.isEmpty) return;
    final clamped = index.clamp(0, songs.length - 1);
    _originalOrder = List.of(songs);
    state = PlayerState(
      queue: songs,
      index: clamped,
      current: songs[clamped],
      isPlaying: false,
      position: Duration.zero,
      duration: songs[clamped].duration,
      repeatMode: state.repeatMode,
      shuffle: state.shuffle,
      isLoading: true,
    );
    await _handler.loadQueue(songs, clamped);
    unawaited(_syncArtwork());
    await _handler.player.setLoopMode(_loopModeOf(state.repeatMode));
    await _handler.play();
    await _recordPlay(songs[clamped]);
    unawaited(_save());
  }

  Future<void> togglePlay() async {
    if (state.current == null) return;
    if (state.isPlaying) {
      await _handler.pause();
    } else {
      await _handler.play();
    }
  }

  Future<void> pause() => _handler.pause();

  Future<void> seek(Duration position) async {
    final clamped = position < Duration.zero
        ? Duration.zero
        : (position.compareTo(state.duration) > 0 ? state.duration : position);
    state = state.copyWith(position: clamped, isPlaying: state.isPlaying);
    await _handler.seek(clamped);
  }

  Future<void> next() async {
    if (state.queue.isEmpty) return;
    if (state.index >= state.queue.length - 1) {
      if (state.repeatMode == RepeatMode.off) {
        await _handler.seek(Duration.zero);
        return;
      }
      await _handler.player.seek(Duration.zero, index: 0);
      return;
    }
    await _handler.player.seekToNext();
  }

  Future<void> previous() async {
    if (state.queue.isEmpty) return;
    if (state.position.inSeconds > 3) {
      await _handler.seek(Duration.zero);
      return;
    }
    if (state.index <= 0) {
      if (state.repeatMode == RepeatMode.all) {
        await _handler.player.seek(
          Duration.zero,
          index: state.queue.length - 1,
        );
      } else {
        await _handler.seek(Duration.zero);
      }
      return;
    }
    await _handler.player.seekToPrevious();
  }

  Future<void> setRepeatMode(RepeatMode mode) async {
    if (state.repeatMode == mode) return;
    state = state.copyWith(repeatMode: mode, isPlaying: state.isPlaying);
    await _handler.player.setLoopMode(_loopModeOf(mode));
    unawaited(_save());
  }

  Future<void> setShuffle(bool enabled) async {
    if (state.shuffle == enabled) return;
    final current = state.current;
    List<Song> next;
    if (enabled) {
      _originalOrder = List.of(state.queue);
      next = shuffleKeepingCurrent(state.queue, current, math.Random());
    } else {
      next = _originalOrder.isEmpty
          ? List.of(state.queue)
          : List.of(_originalOrder);
    }
    var nextIndex = current == null
        ? 0
        : next.indexWhere((song) => song.path == current.path);
    if (nextIndex < 0) nextIndex = 0;
    state = PlayerState(
      queue: next,
      index: nextIndex,
      current: next.isEmpty ? null : next[nextIndex],
      isPlaying: state.isPlaying,
      position: state.position,
      duration: state.duration,
      repeatMode: state.repeatMode,
      shuffle: enabled,
      isLoading: true,
    );
    await _handler.loadQueue(next, nextIndex);
    unawaited(_syncArtwork());
    if (state.position > Duration.zero) await _handler.seek(state.position);
    if (state.isPlaying) await _handler.play();
    unawaited(_save());
  }

  Future<void> jumpTo(int index) async {
    if (index < 0 || index >= state.queue.length) return;
    await _handler.player.seek(Duration.zero, index: index);
  }

  Future<void> playNext(Song song) async {
    if (state.queue.isEmpty) {
      await playAll([song]);
      return;
    }
    final queue = List<Song>.from(state.queue)..insert(state.index + 1, song);
    await _replaceQueue(queue, state.index, preservePosition: true);
  }

  Future<void> addToQueue(Song song) async {
    if (state.queue.isEmpty) {
      await playAll([song]);
      return;
    }
    final queue = List<Song>.from(state.queue)..add(song);
    await _replaceQueue(queue, state.index, preservePosition: true);
  }

  Future<void> removeAt(int index) async {
    if (index < 0 || index >= state.queue.length) return;
    final queue = List<Song>.from(state.queue)..removeAt(index);
    if (queue.isEmpty) {
      await clearQueue();
      return;
    }
    var nextIndex = state.index;
    var preserve = true;
    if (index < state.index) {
      nextIndex -= 1;
    } else if (index == state.index) {
      nextIndex = nextIndex.clamp(0, queue.length - 1);
      preserve = false;
    }
    await _replaceQueue(queue, nextIndex, preservePosition: preserve);
  }

  Future<void> clearQueue() async {
    _originalOrder = const [];
    state = PlayerState(
      queue: const [],
      index: -1,
      current: null,
      isPlaying: false,
      position: Duration.zero,
      duration: Duration.zero,
      repeatMode: state.repeatMode,
      shuffle: state.shuffle,
      isLoading: false,
    );
    await _handler.stop();
    unawaited(_save());
  }

  Future<void> _replaceQueue(
    List<Song> songs,
    int index, {
    required bool preservePosition,
  }) async {
    final wasPlaying = state.isPlaying;
    final previousPosition = state.position;
    final clamped = songs.isEmpty ? -1 : index.clamp(0, songs.length - 1);
    state = PlayerState(
      queue: songs,
      index: clamped,
      current: clamped < 0 ? null : songs[clamped],
      isPlaying: wasPlaying,
      position: preservePosition ? previousPosition : Duration.zero,
      duration: clamped < 0 ? Duration.zero : songs[clamped].duration,
      repeatMode: state.repeatMode,
      shuffle: state.shuffle,
      isLoading: true,
    );
    if (songs.isEmpty) {
      await _handler.stop();
      return;
    }
    await _handler.loadQueue(songs, clamped);
    unawaited(_syncArtwork());
    if (preservePosition && previousPosition > Duration.zero) {
      await _handler.seek(previousPosition);
    }
    if (wasPlaying) await _handler.play();
    unawaited(_save());
  }

  /// 为当前曲目解析封面文件并推给 MediaSession（通知栏 / 锁屏封面）。
  Future<void> _syncArtwork() async {
    final song = state.current;
    if (song == null) return;
    final path = song.path;
    final file = await ref
        .read(artworkCacheProvider)
        .fileFor(song.albumId, song.uri);
    if (state.current?.path != path) return;
    _handler.setArtwork(path, file);
  }

  Future<void> _recordPlay(Song song) async {
    try {
      await _db.recordPlay(song.id, state.position.inMilliseconds);
    } catch (_) {
      // ignore: 播放统计失败不影响播放
    }
  }

  Future<void> _restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('kk_player_state');
      if (raw == null || raw.isEmpty) return;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final paths =
          (data['paths'] as List<dynamic>?)?.cast<String>() ?? const [];
      if (paths.isEmpty) return;
      final songs = await _db.songsByPaths(paths);
      if (songs.isEmpty) return;
      final index = ((data['index'] as num?)?.toInt() ?? 0).clamp(
        0,
        songs.length - 1,
      );
      final position = Duration(
        milliseconds: (data['positionMs'] as num?)?.toInt() ?? 0,
      );
      final repeat = RepeatMode.values.firstWhere(
        (mode) => mode.name == data['repeat'],
        orElse: () => RepeatMode.all,
      );
      _originalOrder = List.of(songs);
      state = PlayerState(
        queue: songs,
        index: index,
        current: songs[index],
        isPlaying: false,
        position: position,
        duration: songs[index].duration,
        repeatMode: repeat,
        shuffle: data['shuffle'] as bool? ?? false,
        isLoading: false,
      );
      await _handler.loadQueue(songs, index);
      unawaited(_syncArtwork());
      await _handler.player.setLoopMode(_loopModeOf(repeat));
      if (position > Duration.zero) await _handler.seek(position);
    } catch (_) {
      // ignore: 恢复失败不影响使用
    }
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (state.queue.isEmpty) {
        await prefs.remove('kk_player_state');
        return;
      }
      await prefs.setString(
        'kk_player_state',
        jsonEncode({
          'paths': state.queue.map((song) => song.path).toList(),
          'index': state.index,
          'positionMs': state.position.inMilliseconds,
          'repeat': state.repeatMode.name,
          'shuffle': state.shuffle,
        }),
      );
    } catch (_) {
      // ignore: 持久化失败不影响播放
    }
  }
}

final playerProvider = NotifierProvider<PlayerNotifier, PlayerState>(
  PlayerNotifier.new,
);

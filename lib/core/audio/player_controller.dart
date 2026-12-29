import 'dart:async';
import 'dart:convert';

import 'package:just_audio/just_audio.dart';
import 'package:kk_music/core/audio/audio_handler.dart';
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

  /// 随机播放时播放器给出的实际播放顺序（源列表索引）；未随机时为空。
  final List<int> shuffleOrder;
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
    this.shuffleOrder = const [],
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

  /// 实际播放顺序（源索引）：随机时为播放器给出的顺序，否则为源顺序。
  List<int> get playOrder =>
      shuffle && shuffleOrder.length == queue.length && queue.isNotEmpty
      ? shuffleOrder
      : [for (var i = 0; i < queue.length; i++) i];

  /// 以当前曲目为起点的实际播放顺序，用于队列展示。
  List<int> get displayOrder {
    final order = playOrder;
    if (order.isEmpty) return const [];
    final pos = order.indexOf(index);
    if (pos <= 0) return order;
    return [...order.skip(pos), ...order.take(pos)];
  }

  Song? get nextSong {
    if (!hasQueue) return null;
    final order = playOrder;
    final pos = order.indexOf(index);
    if (pos < 0) return null;
    if (pos + 1 < order.length) return queue[order[pos + 1]];
    return repeatMode == RepeatMode.all ? queue[order.first] : null;
  }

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
    List<int>? shuffleOrder,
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
    shuffleOrder: shuffleOrder ?? this.shuffleOrder,
    isLoading: isLoading ?? this.isLoading,
  );
}

class PlayerNotifier extends Notifier<PlayerState> {
  late final KkAudioHandler _handler;
  late final AppDatabase _db;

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
          shuffleOrder: state.shuffleOrder,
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
      player.shuffleIndicesStream.listen((indices) {
        if (indices.length != state.queue.length) return;
        state = state.copyWith(
          shuffleOrder: indices,
          isPlaying: state.isPlaying,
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
    final target = _neighbourIndex(1);
    if (target == null) {
      await _handler.seek(Duration.zero);
      return;
    }
    await _handler.player.seek(Duration.zero, index: target);
  }

  Future<void> previous() async {
    if (state.queue.isEmpty) return;
    if (state.position.inSeconds > 3) {
      await _handler.seek(Duration.zero);
      return;
    }
    final target = _neighbourIndex(-1);
    if (target == null) {
      await _handler.seek(Duration.zero);
      return;
    }
    await _handler.player.seek(Duration.zero, index: target);
  }

  /// 用户手动切歌的目标源索引：按实际播放顺序取相邻曲目；
  /// 列表循环时首尾相接，单曲循环也照常切歌，顺序播放到头则返回 null。
  int? _neighbourIndex(int offset) {
    final order = state.displayOrder;
    if (order.isEmpty) return null;
    final pos = order.indexOf(state.index);
    if (pos < 0) return order.first;
    final target = pos + offset;
    if (target >= 0 && target < order.length) return order[target];
    if (_handler.player.loopMode == LoopMode.all) {
      return offset > 0 ? order.first : order.last;
    }
    return null;
  }

  Future<void> setRepeatMode(RepeatMode mode) async {
    if (state.repeatMode == mode) return;
    state = state.copyWith(repeatMode: mode, isPlaying: state.isPlaying);
    await _handler.player.setLoopMode(_loopModeOf(mode));
    unawaited(_save());
  }

  Future<void> setShuffle(bool enabled) async {
    if (state.shuffle == enabled) return;
    final player = _handler.player;
    state = PlayerState(
      queue: state.queue,
      index: state.index,
      current: state.current,
      isPlaying: state.isPlaying,
      position: state.position,
      duration: state.duration,
      repeatMode: state.repeatMode,
      shuffle: enabled,
      shuffleOrder: enabled ? state.shuffleOrder : const [],
      isLoading: state.isLoading,
    );
    // 交给播放器原生的随机模式：不重载播放列表，当前曲目不会中断
    await player.setShuffleModeEnabled(enabled);
    if (enabled) await player.shuffle();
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
    final at = state.index + 1;
    final queue = List<Song>.from(state.queue)..insert(at, song);
    await _handler.player.insertAudioSource(at, _handler.sourceOf(song));
    _commitQueue(queue);
  }

  Future<void> addToQueue(Song song) async {
    if (state.queue.isEmpty) {
      await playAll([song]);
      return;
    }
    final queue = List<Song>.from(state.queue)..add(song);
    await _handler.player.addAudioSource(_handler.sourceOf(song));
    _commitQueue(queue);
  }

  Future<void> removeAt(int index) async {
    if (index < 0 || index >= state.queue.length) return;
    final queue = List<Song>.from(state.queue)..removeAt(index);
    if (queue.isEmpty) {
      await clearQueue();
      return;
    }
    // 原地移除：当前曲目继续播放；移除的是当前曲目时，播放器自动接上下一条
    var nextIndex = state.index;
    if (index < state.index) nextIndex -= 1;
    if (index == state.index) {
      nextIndex = nextIndex.clamp(0, queue.length - 1);
      state = PlayerState(
        queue: queue,
        index: nextIndex,
        current: queue[nextIndex],
        isPlaying: state.isPlaying,
        position: Duration.zero,
        duration: queue[nextIndex].duration,
        repeatMode: state.repeatMode,
        shuffle: state.shuffle,
        shuffleOrder: state.shuffleOrder,
        isLoading: true,
      );
      await _handler.player.removeAudioSourceAt(index);
    } else {
      await _handler.player.removeAudioSourceAt(index);
      _commitQueue(queue, index: nextIndex);
    }
    unawaited(_save());
  }

  /// 从队列中移除指定路径的曲目（被隐藏或删除时调用），尽量不打断播放。
  Future<void> removeWherePath(String path) async {
    final indices = [
      for (var i = 0; i < state.queue.length; i++)
        if (state.queue[i].path == path) i,
    ];
    for (final index in indices.reversed) {
      await removeAt(index);
    }
  }

  /// 原地增删后同步 Dart 侧队列，不打断播放。
  void _commitQueue(List<Song> queue, {int? index}) {
    final nextIndex = (index ?? state.index).clamp(0, queue.length - 1);
    state = PlayerState(
      queue: queue,
      index: nextIndex,
      current: queue.isEmpty ? null : queue[nextIndex],
      isPlaying: state.isPlaying,
      position: state.position,
      duration: state.duration,
      repeatMode: state.repeatMode,
      shuffle: state.shuffle,
      shuffleOrder: state.shuffleOrder,
      isLoading: state.isLoading,
    );
    unawaited(_save());
  }

  Future<void> clearQueue() async {
    state = PlayerState(
      queue: const [],
      index: -1,
      current: null,
      isPlaying: false,
      position: Duration.zero,
      duration: Duration.zero,
      repeatMode: state.repeatMode,
      shuffle: state.shuffle,
      shuffleOrder: const [],
      isLoading: false,
    );
    await _handler.stop();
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
      final songs = await _db
          .songsByPaths(paths)
          .then((list) => list.where((s) => !s.isHidden).toList());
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
      if (state.shuffle) {
        await _handler.player.setShuffleModeEnabled(true);
        await _handler.player.shuffle();
      }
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

import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kk_music/core/audio/player_controller.dart';
import 'package:kk_music/core/db/database.dart';
import 'package:kk_music/core/lyrics/lrc_repository.dart';
import 'package:kk_music/core/providers.dart';
import 'package:kk_music/core/settings/settings.dart';
import 'package:kk_music/core/utils/format.dart';
import 'package:kk_music/core/widgets/artwork.dart';
import 'package:kk_music/features/lyrics/lyrics_view.dart';
import 'package:kk_music/features/player/queue_sheet.dart';

class PlayerPage extends ConsumerStatefulWidget {
  const PlayerPage({super.key});

  @override
  ConsumerState<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends ConsumerState<PlayerPage> {
  final PageController _pages = PageController();
  int _page = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final player = ref.watch(playerProvider);
    final current = player.current;
    if (current == null) {
      return const Scaffold(body: Center(child: Text('还没有播放的歌曲')));
    }

    return Scaffold(
      body: ArtworkBackdrop(
        artworkKey: current.albumId,
        uri: current.uri,
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _TopBar(song: current),
              Expanded(
                child: PageView(
                  controller: _pages,
                  onPageChanged: (index) => setState(() => _page = index),
                  children: [
                    _CoverPane(song: current, playing: player.isPlaying),
                    _LyricsPane(song: current),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              _PageDots(page: _page),
              const SizedBox(height: 4),
              _Controls(player: player),
              SizedBox(height: MediaQuery.paddingOf(context).bottom + 8),
            ],
          ),
        ),
      ),
    );
  }
}

class _TopBar extends ConsumerWidget {
  final Song song;

  const _TopBar({required this.song});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          IconButton(
            tooltip: '收起',
            icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 28),
            onPressed: () => Navigator.of(context).pop(),
          ),
          Expanded(
            child: Column(
              children: [
                Text(
                  '正在播放',
                  style: textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  song.displayAlbum,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: '播放队列',
            icon: const Icon(Icons.queue_music_rounded),
            onPressed: () => QueueSheet.show(context),
          ),
        ],
      ),
    );
  }
}

class _CoverPane extends StatelessWidget {
  final Song song;
  final bool playing;

  const _CoverPane({required this.song, required this.playing});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = (constraints.maxWidth * 0.7).clamp(180.0, 300.0);
        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 12),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight - 24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                GestureDetector(
                  onTap: () => _playPause(context),
                  child: AnimatedScale(
                    scale: playing ? 1 : 0.94,
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(28),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.18),
                            blurRadius: 40,
                            offset: const Offset(0, 20),
                          ),
                        ],
                      ),
                      child: ArtworkView(
                        artworkKey: song.albumId,
                        uri: song.uri,
                        size: size,
                        radius: 28,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 30),
                Text(
                  song.displayTitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  [song.displayArtist, song.displayAlbum].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _playPause(BuildContext context) {
    final state = ProviderScope.containerOf(context);
    state.read(playerProvider.notifier).togglePlay();
  }
}

class _LyricsPane extends ConsumerWidget {
  final Song song;

  const _LyricsPane({required this.song});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lyricsAsync = ref.watch(lyricsProvider(song));
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return lyricsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(
        child: Text(
          '歌词加载失败',
          style: textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        ),
      ),
      data: (lyrics) {
        if (lyrics == null || lyrics.isEmpty) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.lyrics_outlined,
                  size: 40,
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.6),
                ),
                const SizedBox(height: 12),
                Text(
                  '暂无歌词',
                  style: textTheme.titleMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '可把同名 .lrc 文件放在歌曲目录，或在设置中开启在线歌词',
                  textAlign: TextAlign.center,
                  style: textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.8),
                  ),
                ),
              ],
            ),
          );
        }
        final settings =
            ref.watch(settingsProvider).value ?? const AppSettings();
        return LyricsView(
          lyrics: lyrics,
          fontScale: settings.lyricFontScale,
          showTranslation: settings.showTranslation,
        );
      },
    );
  }
}

class _PageDots extends StatelessWidget {
  final int page;

  const _PageDots({required this.page});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < 2; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: page == i ? 16 : 6,
            height: 6,
            decoration: BoxDecoration(
              color: page == i
                  ? scheme.primary
                  : scheme.onSurfaceVariant.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
      ],
    );
  }
}

class _Controls extends ConsumerStatefulWidget {
  final PlayerState player;

  const _Controls({required this.player});

  @override
  ConsumerState<_Controls> createState() => _ControlsState();
}

class _ControlsState extends ConsumerState<_Controls> {
  double? _dragging;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final player = widget.player;
    final duration = player.duration;
    final progress = _dragging ?? player.progress;
    final position = _dragging == null
        ? player.position
        : Duration(
            milliseconds: (_dragging! * duration.inMilliseconds).round(),
          );

    final timeStyle = textTheme.labelMedium?.copyWith(
      color: scheme.onSurfaceVariant,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(
        children: [
          Row(
            children: [
              Text(formatDuration(position), style: timeStyle),
              Expanded(
                child: Slider(
                  value: progress,
                  onChanged: duration.inMilliseconds <= 0
                      ? null
                      : (value) => setState(() => _dragging = value),
                  onChangeEnd: duration.inMilliseconds <= 0
                      ? null
                      : (value) {
                          ref
                              .read(playerProvider.notifier)
                              .seek(
                                Duration(
                                  milliseconds:
                                      (value * duration.inMilliseconds).round(),
                                ),
                              );
                          setState(() => _dragging = null);
                        },
                ),
              ),
              Text(formatDuration(duration), style: timeStyle),
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                tooltip: '随机播放',
                iconSize: 22,
                color: player.shuffle
                    ? scheme.primary
                    : scheme.onSurfaceVariant,
                icon: Icon(
                  player.shuffle
                      ? Icons.shuffle_on_rounded
                      : Icons.shuffle_rounded,
                ),
                onPressed: () => ref
                    .read(playerProvider.notifier)
                    .setShuffle(!player.shuffle),
              ),
              IconButton(
                tooltip: '上一首',
                iconSize: 34,
                icon: const Icon(Icons.skip_previous_rounded),
                onPressed: () => ref.read(playerProvider.notifier).previous(),
              ),
              _PlayButton(
                playing: player.isPlaying,
                loading: player.isLoading,
                onPressed: () => ref.read(playerProvider.notifier).togglePlay(),
              ),
              IconButton(
                tooltip: '下一首',
                iconSize: 34,
                icon: const Icon(Icons.skip_next_rounded),
                onPressed: () => ref.read(playerProvider.notifier).next(),
              ),
              IconButton(
                tooltip: '循环模式',
                iconSize: 22,
                color: player.repeatMode == RepeatMode.off
                    ? scheme.onSurfaceVariant
                    : scheme.primary,
                icon: Icon(
                  player.repeatMode == RepeatMode.one
                      ? Icons.repeat_one_rounded
                      : Icons.repeat_rounded,
                ),
                onPressed: () {
                  final next = switch (player.repeatMode) {
                    RepeatMode.off => RepeatMode.all,
                    RepeatMode.all => RepeatMode.one,
                    RepeatMode.one => RepeatMode.off,
                  };
                  ref.read(playerProvider.notifier).setRepeatMode(next);
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PlayButton extends StatelessWidget {
  final bool playing;
  final bool loading;
  final VoidCallback onPressed;

  const _PlayButton({
    required this.playing,
    required this.loading,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.primary,
      shape: const CircleBorder(),
      elevation: 0,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onPressed,
        child: SizedBox(
          width: 72,
          height: 72,
          child: Center(
            child: loading
                ? SizedBox(
                    width: 26,
                    height: 26,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        scheme.onPrimary,
                      ),
                    ),
                  )
                : Icon(
                    playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                    size: 38,
                    color: scheme.onPrimary,
                  ),
          ),
        ),
      ),
    );
  }
}

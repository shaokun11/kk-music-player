import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kk_music/app/theme.dart';
import 'package:kk_music/core/audio/player_controller.dart';
import 'package:kk_music/core/db/database.dart';
import 'package:kk_music/core/utils/format.dart';
import 'package:kk_music/core/widgets/empty_state.dart';
import 'package:kk_music/core/widgets/song_tile.dart';
import 'package:kk_music/features/library/library_providers.dart';
import 'package:kk_music/features/library/widgets/song_actions_sheet.dart';
import 'package:kk_music/features/scan/scan_controller.dart';

enum SongSort { title, artist, duration, recent }

extension on SongSort {
  String get label => switch (this) {
    SongSort.title => '标题',
    SongSort.artist => '歌手',
    SongSort.duration => '时长',
    SongSort.recent => '最近播放',
  };
}

class SongsTab extends ConsumerStatefulWidget {
  const SongsTab({super.key});

  @override
  ConsumerState<SongsTab> createState() => _SongsTabState();
}

class _SongsTabState extends ConsumerState<SongsTab> {
  SongSort _sort = SongSort.title;

  List<Song> _sorted(List<Song> songs) {
    final list = List<Song>.from(songs);
    switch (_sort) {
      case SongSort.title:
        list.sort(
          (a, b) => a.displayTitle.toLowerCase().compareTo(
            b.displayTitle.toLowerCase(),
          ),
        );
      case SongSort.artist:
        list.sort((a, b) {
          final byArtist = a.displayArtist.toLowerCase().compareTo(
            b.displayArtist.toLowerCase(),
          );
          if (byArtist != 0) return byArtist;
          return a.displayTitle.toLowerCase().compareTo(
            b.displayTitle.toLowerCase(),
          );
        });
      case SongSort.duration:
        list.sort((a, b) => b.durationMs.compareTo(a.durationMs));
      case SongSort.recent:
        list.sort(
          (a, b) => (b.lastPlayedAt ?? 0).compareTo(a.lastPlayedAt ?? 0),
        );
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final songsAsync = ref.watch(songsProvider);
    final scan = ref.watch(scanProvider);

    return songsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => EmptyState(
        icon: Icons.error_outline_rounded,
        title: '曲库加载失败',
        subtitle: error.toString(),
      ),
      data: (songs) {
        if (songs.isEmpty) {
          return _EmptyLibrary(scan: scan);
        }
        final sorted = _sorted(songs);
        return RefreshIndicator(
          onRefresh: () => ref.read(scanProvider.notifier).scan(full: true),
          child: ListView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 24),
            itemCount: sorted.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) {
                return _LibrarySummary(
                  songs: sorted,
                  scan: scan,
                  sort: _sort,
                  onSortChanged: (sort) => setState(() => _sort = sort),
                );
              }
              final song = sorted[index - 1];
              final scheme = Theme.of(context).colorScheme;
              return SongTile(
                song: song,
                onTap: () => ref
                    .read(playerProvider.notifier)
                    .playAll(sorted, index: index - 1),
                onLongPress: () => showSongActions(context, ref, song),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (song.isFavorite)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Icon(
                          Icons.favorite_rounded,
                          size: 15,
                          color: scheme.tertiary,
                        ),
                      ),
                    Text(
                      formatDuration(song.duration),
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class _LibrarySummary extends ConsumerWidget {
  final List<Song> songs;
  final ScanState scan;
  final SongSort sort;
  final ValueChanged<SongSort> onSortChanged;

  const _LibrarySummary({
    required this.songs,
    required this.scan,
    required this.sort,
    required this.onSortChanged,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final totalMs = songs.fold<int>(0, (sum, song) => sum + song.durationMs);

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        16,
        AppSpacing.page,
        12,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${songs.length} 首',
                        style: textTheme.headlineMedium?.copyWith(
                          color: scheme.onPrimaryContainer,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        formatTotalDuration(Duration(milliseconds: totalMs)),
                        style: textTheme.bodySmall?.copyWith(
                          color: scheme.onPrimaryContainer.withValues(
                            alpha: 0.75,
                          ),
                        ),
                      ),
                      if (scan.isScanning) ...[
                        const SizedBox(height: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            minHeight: 4,
                            backgroundColor: scheme.onPrimaryContainer
                                .withValues(alpha: 0.15),
                            valueColor: AlwaysStoppedAnimation<Color>(
                              scheme.onPrimaryContainer,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '正在扫描… 已发现 ${scan.discovered} 首',
                          style: textTheme.bodySmall?.copyWith(
                            color: scheme.onPrimaryContainer,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                FilledButton.icon(
                  onPressed: () =>
                      ref.read(playerProvider.notifier).playAll(songs),
                  icon: const Icon(Icons.play_arrow_rounded, size: 20),
                  label: const Text('播放全部'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: SongSort.values.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final value = SongSort.values[index];
                return ChoiceChip(
                  label: Text(value.label),
                  selected: sort == value,
                  onSelected: (_) => onSortChanged(value),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyLibrary extends ConsumerWidget {
  final ScanState scan;

  const _EmptyLibrary({required this.scan});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return EmptyState(
      icon: Icons.library_music_rounded,
      title: '还没有音乐',
      subtitle: scan.permissionGranted
          ? '扫描手机里的音乐，按你的规则过滤后整理成曲库'
          : '需要音乐读取权限才能扫描本地歌曲',
      action: FilledButton.icon(
        onPressed: () async {
          final notifier = ref.read(scanProvider.notifier);
          final granted = await notifier.ensurePermission();
          if (granted) {
            await notifier.scan(full: true);
          }
        },
        icon: const Icon(Icons.manage_search_rounded, size: 20),
        label: Text(scan.permissionGranted ? '扫描本地音乐' : '授权并扫描'),
      ),
    );
  }
}

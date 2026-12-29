import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kk_music/app/theme.dart';
import 'package:kk_music/core/audio/player_controller.dart';
import 'package:kk_music/core/db/database.dart';
import 'package:kk_music/core/widgets/empty_state.dart';
import 'package:kk_music/core/widgets/song_tile.dart';
import 'package:kk_music/core/widgets/artwork.dart';
import 'package:kk_music/features/library/widgets/song_actions_sheet.dart';

class SongListBody extends ConsumerWidget {
  final List<Song>? songs;
  final Widget header;
  final ValueChanged<Song>? onRemove;
  final String emptyTitle;
  final String emptySubtitle;
  final IconData emptyIcon;

  const SongListBody({
    super.key,
    required this.songs,
    required this.header,
    this.onRemove,
    this.emptyTitle = '这里还没有歌曲',
    this.emptySubtitle = '',
    this.emptyIcon = Icons.music_off_rounded,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = songs;
    if (list == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (list.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          header,
          EmptyState(
            icon: emptyIcon,
            title: emptyTitle,
            subtitle: emptySubtitle,
          ),
        ],
      );
    }
    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: list.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) return header;
        final song = list[index - 1];
        return SongTile(
          song: song,
          onTap: () =>
              ref.read(playerProvider.notifier).playAll(list, index: index - 1),
          onLongPress: () => showSongActions(
            context,
            ref,
            song,
            onRemoved: onRemove == null ? null : () => onRemove!(song),
          ),
        );
      },
    );
  }
}

class DetailHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final String? artworkKey;
  final String? artworkUri;
  final VoidCallback? onPlayAll;
  final int songCount;

  const DetailHeader({
    super.key,
    required this.title,
    required this.subtitle,
    this.artworkKey,
    this.artworkUri,
    this.onPlayAll,
    required this.songCount,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        16,
        AppSpacing.page,
        8,
      ),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (artworkKey != null) ...[
                _HeaderArtwork(artworkKey: artworkKey!, uri: artworkUri ?? ''),
                const SizedBox(width: 16),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      subtitle,
                      style: textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    if (songCount > 0) ...[
                      const SizedBox(height: 6),
                      Text(
                        '$songCount 首',
                        style: textTheme.labelMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (onPlayAll != null) ...[
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: onPlayAll,
                icon: const Icon(Icons.play_arrow_rounded, size: 20),
                label: const Text('播放全部'),
              ),
            ),
          ],
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

class _HeaderArtwork extends ConsumerWidget {
  final String artworkKey;
  final String uri;

  const _HeaderArtwork({required this.artworkKey, required this.uri});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ArtworkView(artworkKey: artworkKey, uri: uri, size: 96, radius: 18);
  }
}

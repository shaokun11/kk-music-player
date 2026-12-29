import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kk_music/app/theme.dart';
import 'package:kk_music/core/db/database.dart';
import 'package:kk_music/core/utils/format.dart';
import 'package:kk_music/core/widgets/artwork.dart';
import 'package:kk_music/core/widgets/empty_state.dart';
import 'package:kk_music/features/detail/album_detail_page.dart';
import 'package:kk_music/features/library/library_providers.dart';

class AlbumsTab extends ConsumerWidget {
  const AlbumsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final albums = ref.watch(albumsProvider).asData?.value ?? const [];
    if (albums.isEmpty) {
      return const EmptyState(
        icon: Icons.album_rounded,
        title: '还没有专辑',
        subtitle: '扫描本地音乐后会自动按专辑归类',
      );
    }
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        16,
        AppSpacing.page,
        24,
      ),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 14,
        mainAxisSpacing: 22,
        childAspectRatio: 0.68,
      ),
      itemCount: albums.length,
      itemBuilder: (context, index) => _AlbumCard(album: albums[index]),
    );
  }
}

class _AlbumCard extends ConsumerWidget {
  final AlbumGroup album;

  const _AlbumCard({required this.album});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.artwork),
      onTap: () => AlbumDetailPage.push(context, album.albumId, album.name),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ArtworkView(
              artworkKey: 'album_${album.albumId}',
              uri: album.sampleUri,
              size: double.infinity,
              radius: AppRadius.artwork,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            album.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 2),
          Text(
            album.albumArtist.trim().isEmpty
                ? '${album.songCount} 首'
                : album.albumArtist,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          Text(
            '${album.songCount} 首 · ${formatTotalDuration(Duration(milliseconds: album.totalMs))}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant.withValues(alpha: 0.8),
            ),
          ),
        ],
      ),
    );
  }
}

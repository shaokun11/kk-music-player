import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kk_music/app/theme.dart';
import 'package:kk_music/core/db/database.dart';
import 'package:kk_music/core/widgets/artwork.dart';
import 'package:kk_music/core/widgets/empty_state.dart';
import 'package:kk_music/features/detail/artist_detail_page.dart';
import 'package:kk_music/features/library/library_providers.dart';

class ArtistsTab extends ConsumerWidget {
  const ArtistsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final artists = ref.watch(artistsProvider).asData?.value ?? const [];
    if (artists.isEmpty) {
      return const EmptyState(
        icon: Icons.person_rounded,
        title: '还没有歌手',
        subtitle: '扫描本地音乐后会自动按歌手归类',
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        8,
        AppSpacing.page,
        24,
      ),
      itemCount: artists.length,
      itemBuilder: (context, index) => _ArtistTile(artist: artists[index]),
    );
  }
}

class _ArtistTile extends ConsumerWidget {
  final ArtistGroup artist;

  const _ArtistTile({required this.artist});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => ArtistDetailPage.push(context, artist.name),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            ArtworkView(
              artworkKey: 'artist_${artist.name}',
              uri: artist.sampleUri,
              size: 52,
              radius: 26,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    artist.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${artist.songCount} 首 · ${artist.albumCount} 张专辑',
                    style: textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              color: scheme.onSurfaceVariant.withValues(alpha: 0.6),
            ),
          ],
        ),
      ),
    );
  }
}

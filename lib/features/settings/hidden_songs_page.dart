import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kk_music/core/db/database.dart';
import 'package:kk_music/core/providers.dart';
import 'package:kk_music/core/widgets/artwork.dart';

/// 已从曲库移除的歌曲：可逐首或全部恢复。
class HiddenSongsPage extends ConsumerWidget {
  const HiddenSongsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hiddenAsync = ref.watch(hiddenSongsProvider);
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final hidden = hiddenAsync.asData?.value ?? const [];
    return Scaffold(
      appBar: AppBar(
        title: const Text('已移除的歌曲'),
        actions: [
          if (hidden.isNotEmpty)
            TextButton(
              onPressed: () => _restoreAll(context, ref, hidden),
              child: const Text('全部恢复'),
            ),
        ],
      ),
      body: hiddenAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => const Center(child: Text('加载失败')),
        data: (_) => hidden.isEmpty
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.visibility_outlined,
                      size: 44,
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.6),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '没有已移除的歌曲',
                      style: textTheme.titleMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '在歌曲长按菜单中选择「从曲库移除」后会出现在这里',
                      style: textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              )
            : ListView.builder(
                padding: const EdgeInsets.only(bottom: 24),
                itemCount: hidden.length,
                itemBuilder: (context, index) {
                  final song = hidden[index];
                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 2,
                    ),
                    leading: InlineArtwork(
                      artworkKey: song.albumId,
                      uri: song.uri,
                      size: 44,
                    ),
                    title: Text(
                      song.displayTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      song.displayArtist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: TextButton(
                      onPressed: () => _restore(context, ref, song),
                      child: const Text('恢复'),
                    ),
                  );
                },
              ),
      ),
    );
  }

  Future<void> _restore(BuildContext context, WidgetRef ref, Song song) async {
    await ref.read(databaseProvider).setHidden(song.id, false);
  }

  Future<void> _restoreAll(
    BuildContext context,
    WidgetRef ref,
    List<Song> songs,
  ) async {
    final db = ref.read(databaseProvider);
    for (final song in songs) {
      await db.setHidden(song.id, false);
    }
  }
}

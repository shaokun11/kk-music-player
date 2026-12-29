import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kk_music/core/widgets/app_toast.dart';
import 'package:kk_music/core/audio/player_controller.dart';
import 'package:kk_music/core/db/database.dart';
import 'package:kk_music/core/providers.dart';
import 'package:kk_music/core/widgets/artwork.dart';
import 'package:kk_music/features/detail/album_detail_page.dart';
import 'package:kk_music/features/detail/artist_detail_page.dart';
import 'package:kk_music/features/library/library_providers.dart';

Future<void> showSongActions(
  BuildContext context,
  WidgetRef ref,
  Song song, {
  VoidCallback? onRemoved,
  VoidCallback? onMultiSelect,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) => SingleChildScrollView(
      child: _SongActionsSheet(
        song: song,
        onRemoved: onRemoved,
        onMultiSelect: onMultiSelect,
      ),
    ),
  );
}

class _SongActionsSheet extends ConsumerWidget {
  final Song song;
  final VoidCallback? onRemoved;
  final VoidCallback? onMultiSelect;

  const _SongActionsSheet({
    required this.song,
    this.onRemoved,
    this.onMultiSelect,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
            child: Row(
              children: [
                InlineArtwork(
                  artworkKey: song.albumId,
                  uri: song.uri,
                  size: 44,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        song.displayTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.titleSmall,
                      ),
                      Text(
                        song.displayArtist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (onMultiSelect != null)
                  IconButton(
                    tooltip: '多选',
                    icon: const Icon(Icons.checklist_rounded),
                    onPressed: () {
                      Navigator.of(context).pop();
                      onMultiSelect!();
                    },
                  ),
              ],
            ),
          ),
          ListTile(
            leading: const Icon(Icons.playlist_play_rounded),
            title: const Text('下一首播放'),
            onTap: () {
              Navigator.of(context).pop();
              ref.read(playerProvider.notifier).playNext(song);
            },
          ),
          ListTile(
            leading: const Icon(Icons.queue_music_rounded),
            title: const Text('添加到播放队列'),
            onTap: () {
              Navigator.of(context).pop();
              ref.read(playerProvider.notifier).addToQueue(song);
            },
          ),
          ListTile(
            leading: Icon(
              song.isFavorite
                  ? Icons.favorite_rounded
                  : Icons.favorite_border_rounded,
              color: song.isFavorite ? const Color(0xFFD46A6A) : null,
            ),
            title: Text(song.isFavorite ? '取消收藏' : '收藏'),
            onTap: () {
              Navigator.of(context).pop();
              ref.read(databaseProvider).setFavorite(song.id, !song.isFavorite);
            },
          ),
          ListTile(
            leading: const Icon(Icons.playlist_add_rounded),
            title: const Text('添加到歌单'),
            onTap: () {
              Navigator.of(context).pop();
              showPlaylistPicker(context, ref, song);
            },
          ),
          ListTile(
            leading: const Icon(Icons.visibility_off_outlined),
            title: const Text('从曲库移除'),
            subtitle: const Text('不再出现在列表中，可在「设置 → 已移除的歌曲」恢复'),
            onTap: () async {
              // 先执行再关面板：面板的 context 在 pop 后会失效
              await hideSongFromLibrary(context, ref, song);
              if (context.mounted) Navigator.of(context).pop();
            },
          ),
          ListTile(
            leading: Icon(Icons.delete_outline_rounded, color: scheme.error),
            title: Text('删除音乐文件', style: TextStyle(color: scheme.error)),
            subtitle: const Text('同时删除设备上的音乐文件，不可恢复'),
            onTap: () async {
              // 对话框叠在面板上方，确认后再关面板
              await deleteSongFile(context, ref, song);
              if (context.mounted) Navigator.of(context).pop();
            },
          ),
          if (song.albumId.isNotEmpty)
            ListTile(
              leading: const Icon(Icons.album_rounded),
              title: Text('查看专辑「${song.displayAlbum}」'),
              onTap: () {
                Navigator.of(context).pop();
                AlbumDetailPage.push(context, song.albumId, song.displayAlbum);
              },
            ),
          if (song.hasArtist)
            ListTile(
              leading: const Icon(Icons.person_rounded),
              title: Text('查看歌手「${song.displayArtist}」'),
              onTap: () {
                Navigator.of(context).pop();
                ArtistDetailPage.push(context, song.artist);
              },
            ),
          if (onRemoved != null)
            ListTile(
              leading: const Icon(Icons.remove_circle_outline_rounded),
              title: const Text('从列表移除'),
              onTap: () {
                Navigator.of(context).pop();
                onRemoved!();
              },
            ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

Future<void> showPlaylistPicker(
  BuildContext context,
  WidgetRef ref,
  Song song,
) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) => _PlaylistPickerSheet(song: song),
  );
}

class _PlaylistPickerSheet extends ConsumerWidget {
  final Song song;

  const _PlaylistPickerSheet({required this.song});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playlists = ref.watch(playlistsProvider).asData?.value ?? const [];
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '添加到歌单',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.add_rounded),
            title: const Text('新建歌单'),
            onTap: () async {
              Navigator.of(context).pop();
              final name = await promptPlaylistName(context);
              if (name == null || name.trim().isEmpty) return;
              final db = ref.read(databaseProvider);
              final id = await db.createPlaylist(name.trim());
              await db.addToPlaylist(id, song.id);
            },
          ),
          for (final playlist in playlists)
            ListTile(
              leading: const Icon(Icons.queue_music_rounded),
              title: Text(playlist.name),
              subtitle: Text('${playlist.songCount} 首'),
              onTap: () async {
                Navigator.of(context).pop();
                final db = ref.read(databaseProvider);
                final added = await db.addToPlaylist(playlist.id, song.id);
                if (context.mounted) {
                  showAppToast(
                    context,
                    added ? '已添加到「${playlist.name}」' : '歌曲已在歌单中',
                  );
                }
              },
            ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

Future<String?> promptPlaylistName(BuildContext context) {
  final controller = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('新建歌单'),
      content: TextField(
        controller: controller,
        autofocus: true,
        decoration: const InputDecoration(hintText: '歌单名称'),
        onSubmitted: (value) => Navigator.of(dialogContext).pop(value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(controller.text),
          child: const Text('创建'),
        ),
      ],
    ),
  );
}

/// 从曲库移除（隐藏）：列表中不再显示，可随时在「已移除的歌曲」中恢复。
Future<void> hideSongFromLibrary(
  BuildContext context,
  WidgetRef ref,
  Song song,
) => hideSongsFromLibrary(context, ref, [song]);

String _deleteKey(Song song) => song.uri.isNotEmpty ? song.uri : song.path;

/// 删除音乐文件（连同磁盘文件），需要用户确认；系统会再弹一次删除确认。
Future<void> deleteSongFile(BuildContext context, WidgetRef ref, Song song) =>
    deleteSongFiles(context, ref, [song]);

/// 批量删除音乐文件：一次应用内确认 + 一次系统确认。
Future<List<Song>> deleteSongFiles(
  BuildContext context,
  WidgetRef ref,
  List<Song> songs,
) async {
  if (songs.isEmpty) return const [];
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(songs.length == 1 ? '删除音乐文件？' : '删除 ${songs.length} 个音乐文件？'),
      content: Text(
        songs.length == 1
            ? '将同时删除设备上的「${songs.first.displayTitle}」，此操作不可恢复。'
            : '将同时删除这 ${songs.length} 首音乐对应的文件，此操作不可恢复。',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(dialogContext).colorScheme.error,
            foregroundColor: Theme.of(dialogContext).colorScheme.onError,
          ),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('删除'),
        ),
      ],
    ),
  );
  if (confirmed != true) return const [];

  final result = await ref.read(mediaStoreProvider).deleteSongs([
    for (final s in songs) (uri: s.uri, path: s.path),
  ]);
  final deleted = songs
      .where((s) => result.deleted.contains(_deleteKey(s)))
      .toList();
  final failedCount = songs.length - deleted.length;
  final db = ref.read(databaseProvider);
  final player = ref.read(playerProvider.notifier);
  for (final song in deleted) {
    await db.deleteSongRecord(song);
    await player.removeWherePath(song.path);
  }
  if (!context.mounted) return deleted;
  if (result.cancelled && deleted.isEmpty) {
    showAppToast(context, '已取消删除');
  } else if (deleted.isEmpty) {
    showAppToast(context, '删除失败：请先在「自定义文件夹」中重新授权该目录（需要写权限）');
  } else if (failedCount > 0) {
    showAppToast(context, '已删除 ${deleted.length} 首，$failedCount 首删除失败');
  } else {
    showAppToast(
      context,
      deleted.length == 1
          ? '已删除「${deleted.first.displayTitle}」'
          : '已删除 ${deleted.length} 首音乐',
    );
  }
  return deleted;
}

/// 批量从曲库移除（隐藏），可通过提示里的「撤销」恢复。
Future<void> hideSongsFromLibrary(
  BuildContext context,
  WidgetRef ref,
  List<Song> songs,
) async {
  if (songs.isEmpty) return;
  final db = ref.read(databaseProvider);
  final player = ref.read(playerProvider.notifier);
  for (final song in songs) {
    await db.setHidden(song.id, true);
    await player.removeWherePath(song.path);
  }
  if (!context.mounted) return;
  showAppToast(
    context,
    songs.length == 1
        ? '已从曲库移除「${songs.first.displayTitle}」'
        : '已从曲库移除 ${songs.length} 首',
    actionLabel: '撤销',
    onAction: () {
      for (final song in songs) {
        db.setHidden(song.id, false);
      }
    },
  );
}

/// 批量添加到歌单：选择一个歌单（或新建）后全部加入。
Future<void> showBatchPlaylistPicker(
  BuildContext context,
  WidgetRef ref,
  List<Song> songs,
) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (_) => _BatchPlaylistPickerSheet(songs: songs),
  );
}

class _BatchPlaylistPickerSheet extends ConsumerWidget {
  final List<Song> songs;

  const _BatchPlaylistPickerSheet({required this.songs});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playlists = ref.watch(playlistsProvider).asData?.value ?? const [];
    Future<void> addTo(int playlistId, String name) async {
      final db = ref.read(databaseProvider);
      var added = 0;
      for (final song in songs) {
        if (await db.addToPlaylist(playlistId, song.id)) added++;
      }
      if (context.mounted) {
        Navigator.of(context).pop();
        showAppToast(
          context,
          added == 0 ? '这些歌曲已在「$name」中' : '已添加 $added 首到「$name」',
        );
      }
    }

    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '将 ${songs.length} 首添加到歌单',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.add_rounded),
            title: const Text('新建歌单'),
            onTap: () async {
              final name = await promptPlaylistName(context);
              if (name == null || name.trim().isEmpty) return;
              final db = ref.read(databaseProvider);
              final id = await db.createPlaylist(name.trim());
              await addTo(id, name.trim());
            },
          ),
          for (final playlist in playlists)
            ListTile(
              leading: const Icon(Icons.queue_music_rounded),
              title: Text(playlist.name),
              subtitle: Text('${playlist.songCount} 首'),
              onTap: () => addTo(playlist.id, playlist.name),
            ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

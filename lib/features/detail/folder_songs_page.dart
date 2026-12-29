import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kk_music/core/audio/player_controller.dart';
import 'package:kk_music/features/detail/song_list_body.dart';
import 'package:kk_music/features/library/library_providers.dart';

class FolderSongsPage extends ConsumerWidget {
  final String path;
  final String name;

  const FolderSongsPage({super.key, required this.path, required this.name});

  static Future<void> push(
    BuildContext context,
    String path,
    String name,
  ) => context.push(
    '/folder?path=${Uri.encodeComponent(path)}&name=${Uri.encodeComponent(name)}',
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final songs = ref.watch(folderSongsProvider(path)).asData?.value;
    return Scaffold(
      appBar: AppBar(title: Text(name)),
      body: SongListBody(
        songs: songs,
        emptySubtitle: '这个文件夹下没有符合条件的歌曲',
        header: DetailHeader(
          title: name,
          subtitle: path,
          songCount: songs?.length ?? 0,
          onPlayAll: (songs == null || songs.isEmpty)
              ? null
              : () => ref.read(playerProvider.notifier).playAll(songs),
        ),
      ),
    );
  }
}

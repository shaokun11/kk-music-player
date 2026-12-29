import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kk_music/core/audio/player_controller.dart';
import 'package:kk_music/core/providers.dart';
import 'package:kk_music/features/detail/song_list_body.dart';
import 'package:kk_music/features/library/library_providers.dart';

class PlaylistDetailPage extends ConsumerWidget {
  final int playlistId;
  final String name;

  const PlaylistDetailPage({
    super.key,
    required this.playlistId,
    required this.name,
  });

  static Future<void> push(BuildContext context, int id, String name) =>
      context.push('/playlist/$id?name=${Uri.encodeComponent(name)}');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final songs = ref.watch(playlistSongsProvider(playlistId)).asData?.value;
    return Scaffold(
      appBar: AppBar(title: Text(name)),
      body: SongListBody(
        songs: songs,
        emptySubtitle: '在歌曲的长按菜单里选择「添加到歌单」',
        emptyIcon: Icons.queue_music_rounded,
        onRemove: (song) =>
            ref.read(databaseProvider).removeFromPlaylist(playlistId, song.id),
        header: DetailHeader(
          title: name,
          subtitle: '歌单',
          songCount: songs?.length ?? 0,
          onPlayAll: (songs == null || songs.isEmpty)
              ? null
              : () => ref.read(playerProvider.notifier).playAll(songs),
        ),
      ),
    );
  }
}

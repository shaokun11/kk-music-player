import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kk_music/core/audio/player_controller.dart';
import 'package:kk_music/core/db/database.dart';
import 'package:kk_music/features/detail/song_list_body.dart';
import 'package:kk_music/features/library/library_providers.dart';

class AlbumDetailPage extends ConsumerWidget {
  final String albumId;
  final String name;

  const AlbumDetailPage({super.key, required this.albumId, required this.name});

  static Future<void> push(
    BuildContext context,
    String albumId,
    String name,
  ) => context.push(
    '/album?albumId=${Uri.encodeComponent(albumId)}&name=${Uri.encodeComponent(name)}',
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final songs = ref.watch(albumSongsProvider(albumId)).asData?.value;
    final albums = ref.watch(albumsProvider).asData?.value ?? const [];
    AlbumGroup? album;
    for (final item in albums) {
      if (item.albumId == albumId) {
        album = item;
        break;
      }
    }
    final artworkUri = (songs != null && songs.isNotEmpty)
        ? songs.first.uri
        : '';
    return Scaffold(
      appBar: AppBar(title: Text(name)),
      body: SongListBody(
        songs: songs,
        emptySubtitle: '这个专辑还没有可播放的歌曲',
        header: DetailHeader(
          title: name,
          subtitle: album?.albumArtist ?? '',
          artworkKey: 'album_$albumId',
          artworkUri: artworkUri,
          songCount: songs?.length ?? 0,
          onPlayAll: (songs == null || songs.isEmpty)
              ? null
              : () => ref.read(playerProvider.notifier).playAll(songs),
        ),
      ),
    );
  }
}

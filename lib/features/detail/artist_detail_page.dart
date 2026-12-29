import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kk_music/core/audio/player_controller.dart';
import 'package:kk_music/core/db/database.dart';
import 'package:kk_music/features/detail/song_list_body.dart';
import 'package:kk_music/features/library/library_providers.dart';

class ArtistDetailPage extends ConsumerWidget {
  final String name;

  const ArtistDetailPage({super.key, required this.name});

  static Future<void> push(BuildContext context, String name) =>
      context.push('/artist?name=${Uri.encodeComponent(name)}');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final songs = ref.watch(artistSongsProvider(name)).asData?.value;
    final artists = ref.watch(artistsProvider).asData?.value ?? const [];
    ArtistGroup? artist;
    for (final item in artists) {
      if (item.name == name) {
        artist = item;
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
        emptySubtitle: '这位歌手还没有可播放的歌曲',
        header: DetailHeader(
          title: name,
          subtitle: artist == null ? '' : '${artist.albumCount} 张专辑',
          artworkKey: 'artist_$name',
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

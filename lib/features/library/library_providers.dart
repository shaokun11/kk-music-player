import 'package:kk_music/core/db/database.dart';
import 'package:kk_music/core/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final songsProvider = StreamProvider<List<Song>>(
  (ref) => ref.watch(databaseProvider).watchSongs(),
);

final favoritesProvider = StreamProvider<List<Song>>(
  (ref) => ref.watch(databaseProvider).watchSongs(favoritesOnly: true),
);

final recentSongsProvider = StreamProvider<List<Song>>(
  (ref) => ref.watch(databaseProvider).watchRecentSongs(),
);

final albumsProvider = StreamProvider<List<AlbumGroup>>(
  (ref) => ref.watch(databaseProvider).watchAlbums(),
);

final artistsProvider = StreamProvider<List<ArtistGroup>>(
  (ref) => ref.watch(databaseProvider).watchArtists(),
);

final foldersProvider = StreamProvider<List<FolderGroup>>(
  (ref) => ref.watch(databaseProvider).watchFolders(),
);

final playlistsProvider = StreamProvider<List<PlaylistWithCount>>(
  (ref) => ref.watch(databaseProvider).watchPlaylists(),
);

final songCountProvider = StreamProvider<int>(
  (ref) => ref.watch(databaseProvider).watchSongCount(),
);

final albumSongsProvider = StreamProvider.autoDispose
    .family<List<Song>, String>(
      (ref, albumId) => ref.watch(databaseProvider).watchAlbumSongs(albumId),
    );

final artistSongsProvider = StreamProvider.autoDispose
    .family<List<Song>, String>(
      (ref, artist) => ref.watch(databaseProvider).watchArtistSongs(artist),
    );

final folderSongsProvider = StreamProvider.autoDispose
    .family<List<Song>, String>(
      (ref, path) => ref.watch(databaseProvider).watchFolderSongs(path),
    );

final playlistSongsProvider = StreamProvider.autoDispose
    .family<List<Song>, int>(
      (ref, id) => ref.watch(databaseProvider).watchPlaylistSongs(id),
    );

import 'dart:math' as math;

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'database.g.dart';

class Songs extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get path => text().unique()();
  TextColumn get uri => text()();
  TextColumn get title => text()();
  TextColumn get artist => text().withDefault(const Constant(''))();
  TextColumn get album => text().withDefault(const Constant(''))();
  TextColumn get albumId => text().withDefault(const Constant(''))();
  TextColumn get albumArtist => text().withDefault(const Constant(''))();
  IntColumn get track => integer().withDefault(const Constant(0))();
  IntColumn get year => integer().withDefault(const Constant(0))();
  IntColumn get durationMs => integer().withDefault(const Constant(0))();
  IntColumn get sizeBytes => integer().withDefault(const Constant(0))();
  TextColumn get mimeType => text().withDefault(const Constant(''))();
  IntColumn get dateModified => integer().withDefault(const Constant(0))();
  IntColumn get dateAdded => integer().withDefault(const Constant(0))();
  TextColumn get folderPath => text().withDefault(const Constant(''))();
  TextColumn get source => text().withDefault(const Constant('mediastore'))();
  BoolColumn get isFavorite => boolean().withDefault(const Constant(false))();
  IntColumn get playCount => integer().withDefault(const Constant(0))();
  IntColumn get lastPlayedAt => integer().nullable()();
  BoolColumn get isMissing => boolean().withDefault(const Constant(false))();

  /// 用户「从曲库移除」后隐藏：不再出现在任何列表，可在「已移除的歌曲」中恢复。
  BoolColumn get isHidden => boolean().withDefault(const Constant(false))();

  /// 用户手动添加的文件/文件夹：不受最短时长与排除文件夹规则限制，也不会被标记为丢失。
  BoolColumn get isManual => boolean().withDefault(const Constant(false))();
}

class Playlists extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  TextColumn get coverKey => text().withDefault(const Constant(''))();
  IntColumn get createdAt => integer().withDefault(const Constant(0))();
  IntColumn get updatedAt => integer().withDefault(const Constant(0))();
}

class PlaylistSongs extends Table {
  IntColumn get playlistId => integer().references(Playlists, #id)();
  IntColumn get songId => integer().references(Songs, #id)();
  IntColumn get position => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {playlistId, songId};
}

@DataClassName('HistoryEntry')
class PlayHistory extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get songId => integer().references(Songs, #id)();
  IntColumn get playedAt => integer()();
  IntColumn get positionMs => integer().withDefault(const Constant(0))();
}

@DataClassName('LyricCacheEntry')
class LyricCaches extends Table {
  TextColumn get songPath => text()();
  TextColumn get source => text().withDefault(const Constant(''))();
  TextColumn get content => text()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {songPath};
}

/// 单曲歌词偏好：对这首歌关闭歌词 / 用户纠正后固定的歌词。
@DataClassName('LyricPref')
class LyricPrefs extends Table {
  TextColumn get songPath => text()();
  BoolColumn get disabled => boolean().withDefault(const Constant(false))();

  /// 用户搜索纠正或手动编辑后固定的 LRC 文本；为空时按默认顺序加载。
  TextColumn get pinnedLyrics => text().nullable()();
  IntColumn get updatedAt => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {songPath};
}

@DriftDatabase(
  tables: [
    Songs,
    Playlists,
    PlaylistSongs,
    PlayHistory,
    LyricCaches,
    LyricPrefs,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor])
    : super(executor ?? driftDatabase(name: 'kk_music'));

  @override
  int get schemaVersion => 2;

  /// 不做旧数据兼容：结构变化时直接重建所有表，曲库会在下次启动时重新扫描。
  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      for (final table in allTables) {
        await m.deleteTable(table.actualTableName);
      }
      await m.createAll();
    },
  );

  // ------------------------------------------------------------------ songs

  Stream<List<Song>> watchSongs({bool favoritesOnly = false}) {
    final query = select(songs)
      ..where(
        (t) =>
            (favoritesOnly ? t.isFavorite.equals(true) : const Constant(true)) &
            t.isMissing.equals(false) &
            t.isHidden.equals(false),
      )
      ..orderBy([
        (t) => OrderingTerm(expression: t.title),
        (t) => OrderingTerm(expression: t.artist),
      ]);
    return query.watch();
  }

  Stream<List<Song>> watchRecentSongs({int limit = 30}) {
    final query = select(songs)
      ..where(
        (t) =>
            t.lastPlayedAt.isNotNull() &
            t.isMissing.equals(false) &
            t.isHidden.equals(false),
      )
      ..orderBy([
        (t) =>
            OrderingTerm(expression: t.lastPlayedAt, mode: OrderingMode.desc),
      ])
      ..limit(limit);
    return query.watch();
  }

  Stream<List<Song>> watchAlbumSongs(String albumId) {
    final query = select(songs)
      ..where(
        (t) =>
            t.albumId.equals(albumId) &
            t.isMissing.equals(false) &
            t.isHidden.equals(false),
      )
      ..orderBy([
        (t) => OrderingTerm(expression: t.track),
        (t) => OrderingTerm(expression: t.title),
      ]);
    return query.watch();
  }

  Stream<List<Song>> watchArtistSongs(String artist) {
    final query = select(songs)
      ..where(
        (t) =>
            t.artist.equals(artist) &
            t.isMissing.equals(false) &
            t.isHidden.equals(false),
      )
      ..orderBy([
        (t) => OrderingTerm(expression: t.album),
        (t) => OrderingTerm(expression: t.track),
      ]);
    return query.watch();
  }

  Stream<List<Song>> watchFolderSongs(String folderPath) {
    final query = select(songs)
      ..where(
        (t) =>
            t.folderPath.equals(folderPath) &
            t.isMissing.equals(false) &
            t.isHidden.equals(false),
      )
      ..orderBy([(t) => OrderingTerm(expression: t.title)]);
    return query.watch();
  }

  Stream<List<Song>> watchPlaylistSongs(int playlistId) {
    final query =
        select(songs).join([
            innerJoin(
              playlistSongs,
              playlistSongs.songId.equalsExp(songs.id),
              useColumns: false,
            ),
          ])
          ..where(
            playlistSongs.playlistId.equals(playlistId) &
                songs.isHidden.equals(false) &
                songs.isMissing.equals(false),
          )
          ..orderBy([OrderingTerm.asc(playlistSongs.position)]);
    return query.watch().map(
      (rows) => rows.map((row) => row.readTable(songs)).toList(),
    );
  }

  Future<List<Song>> searchSongs(String keyword, {int limit = 200}) async {
    final like = '%${keyword.trim()}%';
    final query = select(songs)
      ..where(
        (t) =>
            (t.title.like(like) | t.artist.like(like) | t.album.like(like)) &
            t.isMissing.equals(false) &
            t.isHidden.equals(false),
      )
      ..orderBy([(t) => OrderingTerm(expression: t.title)])
      ..limit(limit);
    return query.get();
  }

  Future<List<Song>> songsByPaths(Iterable<String> paths) async {
    final list = paths.toList();
    if (list.isEmpty) return const [];
    final result = <Song>[];
    for (var i = 0; i < list.length; i += 400) {
      final chunk = list.sublist(i, math.min(i + 400, list.length));
      final rows = await (select(
        songs,
      )..where((t) => t.path.isIn(chunk))).get();
      result.addAll(rows);
    }
    final byPath = {for (final song in result) song.path: song};
    return list.map((path) => byPath[path]).whereType<Song>().toList();
  }

  Future<List<Song>> allSongs() => select(songs).get();

  Future<void> upsertSongs(List<SongsCompanion> entries) async {
    for (var i = 0; i < entries.length; i += 400) {
      final chunk = entries.sublist(i, math.min(i + 400, entries.length));
      await batch((b) {
        for (final entry in chunk) {
          b.insert(
            songs,
            entry,
            onConflict: DoUpdate((_) => entry, target: [songs.path]),
          );
        }
      });
    }
  }

  Future<int> markMissingExcept(Set<String> alivePaths) async {
    final rows = await (select(
      songs,
    )..where((t) => t.isManual.equals(false))).get();
    final missing = rows.where((s) => !alivePaths.contains(s.path)).toList();
    if (missing.isEmpty) return 0;
    for (var i = 0; i < missing.length; i += 400) {
      final chunk = missing.sublist(i, math.min(i + 400, missing.length));
      await batch(
        (b) => b.update(
          songs,
          const SongsCompanion(isMissing: Value(true)),
          where: (t) => t.path.isIn([for (final s in chunk) s.path]),
        ),
      );
    }
    return missing.length;
  }

  Future<void> setFavorite(int songId, bool favorite) async {
    await (update(songs)..where((t) => t.id.equals(songId))).write(
      SongsCompanion(isFavorite: Value(favorite)),
    );
  }

  Future<void> recordPlay(int songId, int positionMs) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await into(playHistory).insert(
      PlayHistoryCompanion.insert(
        songId: songId,
        playedAt: now,
        positionMs: Value(positionMs),
      ),
    );
    await customUpdate(
      'UPDATE songs SET play_count = play_count + 1, last_played_at = ? WHERE id = ?',
      variables: [Variable.withInt(now), Variable.withInt(songId)],
      updates: {songs},
    );
  }

  // ------------------------------------------------------------------ hidden / delete

  Stream<List<Song>> watchHiddenSongs() {
    final query = select(songs)
      ..where((t) => t.isHidden.equals(true) & t.isMissing.equals(false))
      ..orderBy([(t) => OrderingTerm(expression: t.title)]);
    return query.watch();
  }

  Future<void> setHidden(int songId, bool hidden) async {
    await (update(songs)..where((t) => t.id.equals(songId))).write(
      SongsCompanion(isHidden: Value(hidden)),
    );
  }

  /// 删除歌曲记录及关联数据（歌单、播放历史、歌词缓存与偏好）。
  Future<void> deleteSongRecord(Song song) async {
    await (delete(playlistSongs)..where((t) => t.songId.equals(song.id))).go();
    await (delete(playHistory)..where((t) => t.songId.equals(song.id))).go();
    await (delete(
      lyricCaches,
    )..where((t) => t.songPath.equals(song.path))).go();
    await (delete(lyricPrefs)..where((t) => t.songPath.equals(song.path))).go();
    await (delete(songs)..where((t) => t.id.equals(song.id))).go();
  }

  // ------------------------------------------------------------------ lyric prefs

  Future<LyricPref?> getLyricPref(String songPath) => (select(
    lyricPrefs,
  )..where((t) => t.songPath.equals(songPath))).getSingleOrNull();

  Stream<LyricPref?> watchLyricPref(String songPath) => (select(
    lyricPrefs,
  )..where((t) => t.songPath.equals(songPath))).watchSingleOrNull();

  Future<void> setLyricsDisabled(String songPath, bool disabled) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await into(lyricPrefs).insert(
      LyricPrefsCompanion.insert(
        songPath: songPath,
        disabled: Value(disabled),
        updatedAt: Value(now),
      ),
      onConflict: DoUpdate(
        (old) => LyricPrefsCompanion(
          disabled: Value(disabled),
          updatedAt: Value(now),
        ),
        target: [lyricPrefs.songPath],
      ),
    );
  }

  /// 固定用户纠正/编辑后的歌词；传 null 取消固定，恢复默认加载顺序。
  Future<void> pinLyrics(String songPath, String? lyrics) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await into(lyricPrefs).insert(
      LyricPrefsCompanion.insert(
        songPath: songPath,
        pinnedLyrics: Value(lyrics),
        updatedAt: Value(now),
      ),
      onConflict: DoUpdate(
        (old) => LyricPrefsCompanion(
          pinnedLyrics: Value(lyrics),
          updatedAt: Value(now),
        ),
        target: [lyricPrefs.songPath],
      ),
    );
  }

  Future<void> deleteLyricCache(String songPath) =>
      (delete(lyricCaches)..where((t) => t.songPath.equals(songPath))).go();

  // ------------------------------------------------------------------ groups

  Stream<List<AlbumGroup>> watchAlbums() => customSelect(
    'SELECT album_id AS albumId, album AS name, album_artist AS albumArtist, '
    'COUNT(*) AS songCount, COALESCE(SUM(duration_ms), 0) AS totalMs, '
    'MIN(uri) AS sampleUri, MIN(folder_path) AS sampleFolder '
    "FROM songs WHERE is_missing = 0 AND album_id != '' "
    'GROUP BY album_id ORDER BY name COLLATE NOCASE',
    readsFrom: {songs},
  ).watch().map((rows) => rows.map(AlbumGroup.fromRow).toList());

  Stream<List<ArtistGroup>> watchArtists() => customSelect(
    'SELECT artist AS name, COUNT(*) AS songCount, '
    'COALESCE(SUM(duration_ms), 0) AS totalMs, '
    'COUNT(DISTINCT album_id) AS albumCount, MIN(uri) AS sampleUri '
    "FROM songs WHERE is_missing = 0 AND artist != '' "
    'GROUP BY artist ORDER BY name COLLATE NOCASE',
    readsFrom: {songs},
  ).watch().map((rows) => rows.map(ArtistGroup.fromRow).toList());

  Stream<List<FolderGroup>> watchFolders() => customSelect(
    'SELECT folder_path AS path, COUNT(*) AS songCount, '
    'COALESCE(SUM(duration_ms), 0) AS totalMs '
    "FROM songs WHERE is_missing = 0 AND folder_path != '' "
    'GROUP BY folder_path ORDER BY path COLLATE NOCASE',
    readsFrom: {songs},
  ).watch().map((rows) => rows.map(FolderGroup.fromRow).toList());

  Stream<int> watchSongCount() {
    final count = songs.id.count();
    final query = selectOnly(songs)
      ..addColumns([count])
      ..where(songs.isMissing.equals(false));
    return query.map((row) => row.read(count) ?? 0).watchSingle();
  }

  // ------------------------------------------------------------------ playlists

  Stream<List<PlaylistWithCount>> watchPlaylists() => customSelect(
    'SELECT p.id AS id, p.name AS name, p.cover_key AS coverKey, '
    'p.created_at AS createdAt, p.updated_at AS updatedAt, '
    'COUNT(ps.song_id) AS songCount '
    'FROM playlists p LEFT JOIN playlist_songs ps ON ps.playlist_id = p.id '
    'GROUP BY p.id ORDER BY p.updated_at DESC',
    readsFrom: {playlists, playlistSongs},
  ).watch().map((rows) => rows.map(PlaylistWithCount.fromRow).toList());

  Future<int> createPlaylist(String name) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    return into(playlists).insert(
      PlaylistsCompanion.insert(
        name: name,
        createdAt: Value(now),
        updatedAt: Value(now),
      ),
    );
  }

  Future<void> renamePlaylist(int id, String name) async {
    await (update(playlists)..where((t) => t.id.equals(id))).write(
      PlaylistsCompanion(
        name: Value(name),
        updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
      ),
    );
  }

  Future<void> deletePlaylist(int id) async {
    await (delete(playlistSongs)..where((t) => t.playlistId.equals(id))).go();
    await (delete(playlists)..where((t) => t.id.equals(id))).go();
  }

  Future<bool> addToPlaylist(int playlistId, int songId) async {
    final existing = await (select(
      playlistSongs,
    )..where((t) => t.playlistId.equals(playlistId))).get();
    if (existing.any((row) => row.songId == songId)) return false;
    final next = existing.isEmpty
        ? 0
        : existing.map((row) => row.position).reduce(math.max) + 1;
    await into(playlistSongs).insert(
      PlaylistSongsCompanion.insert(
        playlistId: playlistId,
        songId: songId,
        position: Value(next),
      ),
    );
    await touchPlaylist(playlistId);
    return true;
  }

  Future<void> removeFromPlaylist(int playlistId, int songId) async {
    await (delete(playlistSongs)..where(
          (t) => t.playlistId.equals(playlistId) & t.songId.equals(songId),
        ))
        .go();
    await touchPlaylist(playlistId);
  }

  Future<void> touchPlaylist(int playlistId) async {
    await (update(playlists)..where((t) => t.id.equals(playlistId))).write(
      PlaylistsCompanion(
        updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
      ),
    );
  }

  // ------------------------------------------------------------------ lyrics

  Future<LyricCacheEntry?> getLyricCache(String songPath) async {
    final rows =
        await (select(lyricCaches)
              ..where((t) => t.songPath.equals(songPath))
              ..limit(1))
            .get();
    return rows.isEmpty ? null : rows.first;
  }

  Future<void> putLyricCache(
    String songPath,
    String source,
    String content,
  ) async {
    await into(lyricCaches).insertOnConflictUpdate(
      LyricCachesCompanion.insert(
        songPath: songPath,
        source: Value(source),
        content: content,
        updatedAt: DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }
}

class AlbumGroup {
  final String albumId;
  final String name;
  final String albumArtist;
  final int songCount;
  final int totalMs;
  final String sampleUri;
  final String sampleFolder;

  const AlbumGroup({
    required this.albumId,
    required this.name,
    required this.albumArtist,
    required this.songCount,
    required this.totalMs,
    required this.sampleUri,
    required this.sampleFolder,
  });

  factory AlbumGroup.fromRow(QueryRow row) => AlbumGroup(
    albumId: row.read<String>('albumId'),
    name: row.read<String>('name'),
    albumArtist: row.read<String>('albumArtist'),
    songCount: row.read<int>('songCount'),
    totalMs: row.read<int>('totalMs'),
    sampleUri: row.read<String>('sampleUri'),
    sampleFolder: row.read<String>('sampleFolder'),
  );
}

class ArtistGroup {
  final String name;
  final int songCount;
  final int totalMs;
  final int albumCount;
  final String sampleUri;

  const ArtistGroup({
    required this.name,
    required this.songCount,
    required this.totalMs,
    required this.albumCount,
    required this.sampleUri,
  });

  factory ArtistGroup.fromRow(QueryRow row) => ArtistGroup(
    name: row.read<String>('name'),
    songCount: row.read<int>('songCount'),
    totalMs: row.read<int>('totalMs'),
    albumCount: row.read<int>('albumCount'),
    sampleUri: row.read<String>('sampleUri'),
  );
}

class FolderGroup {
  final String path;
  final int songCount;
  final int totalMs;

  const FolderGroup({
    required this.path,
    required this.songCount,
    required this.totalMs,
  });

  factory FolderGroup.fromRow(QueryRow row) => FolderGroup(
    path: row.read<String>('path'),
    songCount: row.read<int>('songCount'),
    totalMs: row.read<int>('totalMs'),
  );

  String get name {
    if (path.isEmpty) return '未知文件夹';
    final parts = path.split(RegExp(r'[\\/]'));
    return parts.last.isEmpty ? path : parts.last;
  }
}

class PlaylistWithCount {
  final int id;
  final String name;
  final String coverKey;
  final int createdAt;
  final int updatedAt;
  final int songCount;

  const PlaylistWithCount({
    required this.id,
    required this.name,
    required this.coverKey,
    required this.createdAt,
    required this.updatedAt,
    required this.songCount,
  });

  factory PlaylistWithCount.fromRow(QueryRow row) => PlaylistWithCount(
    id: row.read<int>('id'),
    name: row.read<String>('name'),
    coverKey: row.read<String>('coverKey'),
    createdAt: row.read<int>('createdAt'),
    updatedAt: row.read<int>('updatedAt'),
    songCount: row.read<int>('songCount'),
  );
}

extension SongX on Song {
  Duration get duration => Duration(milliseconds: durationMs);

  /// 歌手字段是否有效（排除空值与 `<unknown>` 这类占位）。
  bool get hasArtist => !_isUnknown(artist.trim());

  String get displayArtist {
    final value = artist.trim();
    if (_isUnknown(value)) return '未知歌手';
    return value;
  }

  String get displayAlbum {
    final value = album.trim();
    if (_isUnknown(value)) return '未知专辑';
    return value;
  }

  static bool _isUnknown(String value) {
    if (value.isEmpty) return true;
    final lower = value.toLowerCase();
    return lower == '<unknown>' || lower == 'unknown' || lower == '未知';
  }

  String get displayTitle =>
      title.trim().isEmpty ? path.split('/').last : title;

  bool get isLocalFile => uri.startsWith('content://');
}

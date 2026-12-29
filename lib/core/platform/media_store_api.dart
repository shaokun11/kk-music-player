
import 'package:flutter/services.dart';

class ScannedSong {
  final int id;
  final String path;
  final String uri;
  final String title;
  final String artist;
  final String album;
  final String albumId;
  final String albumArtist;
  final int track;
  final int year;
  final int durationMs;
  final int sizeBytes;
  final String mimeType;
  final int dateModified;
  final int dateAdded;
  final String folderPath;
  final String source;

  const ScannedSong({
    required this.id,
    required this.path,
    required this.uri,
    required this.title,
    required this.artist,
    required this.album,
    required this.albumId,
    required this.albumArtist,
    required this.track,
    required this.year,
    required this.durationMs,
    required this.sizeBytes,
    required this.mimeType,
    required this.dateModified,
    required this.dateAdded,
    required this.folderPath,
    required this.source,
  });

  factory ScannedSong.fromMap(Map<Object?, Object?> map) => ScannedSong(
        id: (map['id'] as num?)?.toInt() ?? 0,
        path: map['path'] as String? ?? '',
        uri: map['uri'] as String? ?? '',
        title: map['title'] as String? ?? '',
        artist: map['artist'] as String? ?? '',
        album: map['album'] as String? ?? '',
        albumId: map['albumId'] as String? ?? '',
        albumArtist: map['albumArtist'] as String? ?? '',
        track: (map['track'] as num?)?.toInt() ?? 0,
        year: (map['year'] as num?)?.toInt() ?? 0,
        durationMs: (map['durationMs'] as num?)?.toInt() ?? 0,
        sizeBytes: (map['sizeBytes'] as num?)?.toInt() ?? 0,
        mimeType: map['mimeType'] as String? ?? '',
        dateModified: (map['dateModified'] as num?)?.toInt() ?? 0,
        dateAdded: (map['dateAdded'] as num?)?.toInt() ?? 0,
        folderPath: map['folderPath'] as String? ?? '',
        source: map['source'] as String? ?? 'mediastore',
      );
}

class MediaStoreApi {
  static const MethodChannel _channel = MethodChannel('kk_music/media_store');

  Future<bool> hasPermission() async {
    final result = await _channel.invokeMethod<bool>('hasPermission');
    return result ?? false;
  }

  Future<List<ScannedSong>> scan({
    required int minDurationMs,
    int sinceModified = 0,
  }) async {
    final raw = await _channel.invokeMethod<List<dynamic>>('scan', {
      'minDurationMs': minDurationMs,
      'sinceModified': sinceModified,
    });
    if (raw == null) return const [];
    return raw
        .whereType<Map<Object?, Object?>>()
        .map(ScannedSong.fromMap)
        .where((song) => song.uri.isNotEmpty)
        .toList();
  }

  Future<Uint8List?> artwork(String uri) async {
    if (uri.isEmpty) return null;
    return _channel.invokeMethod<Uint8List>('artwork', {'uri': uri});
  }

  Future<String?> pickFolder() => _channel.invokeMethod<String>('pickTree');

  Future<List<ScannedSong>> scanFolder(String treeUri) async {
    final raw = await _channel.invokeMethod<List<dynamic>>('scanTree', {
      'uri': treeUri,
    });
    if (raw == null) return const [];
    return raw
        .whereType<Map<Object?, Object?>>()
        .map(ScannedSong.fromMap)
        .where((song) => song.uri.isNotEmpty)
        .toList();
  }

  Future<Uint8List?> readRange({
    required String uri,
    required int offset,
    required int length,
  }) async {
    if (uri.isEmpty || length <= 0) return null;
    return _channel.invokeMethod<Uint8List>('readRange', {
      'uri': uri,
      'offset': offset,
      'length': length,
    });
  }

  Future<Uint8List?> readSiblingLyric({
    required String path,
    String? folderUri,
  }) async {
    if (path.isEmpty) return null;
    return _channel.invokeMethod<Uint8List>('readSiblingLyric', {
      'path': path,
      'folderUri': folderUri ?? '',
    });
  }
}
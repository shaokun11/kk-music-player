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

/// 批量删除结果：key 为歌曲 uri（无 uri 时为 path）。
class DeleteResult {
  final List<String> deleted;
  final List<String> failed;
  final bool cancelled;

  const DeleteResult({
    this.deleted = const [],
    this.failed = const [],
    this.cancelled = false,
  });
}

/// Android MediaStore / SAF 通道。
///
/// 其它平台尚未实现原生侧：所有调用在 [MissingPluginException] 时返回"空结果"
/// 而不是抛错，这样同一份 UI 代码在 iOS 上不会崩溃（功能待原生实现后接入）。
class MediaStoreApi {
  static const MethodChannel _channel = MethodChannel('kk_music/media_store');

  Future<T?> _invoke<T>(String method, [Map<String, Object?>? args]) async {
    try {
      return await _channel.invokeMethod<T>(method, args);
    } on MissingPluginException {
      return null;
    }
  }

  Future<bool> hasPermission() async =>
      await _invoke<bool>('hasPermission') ?? false;

  Future<List<ScannedSong>> scan({
    required int minDurationMs,
    int sinceModified = 0,
  }) async {
    final raw = await _invoke<List<dynamic>>('scan', {
      'minDurationMs': minDurationMs,
      'sinceModified': sinceModified,
    });
    return _parse(raw);
  }

  Future<Uint8List?> artwork(String uri) async {
    if (uri.isEmpty) return null;
    return _invoke<Uint8List>('artwork', {'uri': uri});
  }

  /// 打开系统目录选择器；[initialPath] 用于让选择器尽量定位到该目录。
  Future<String?> pickFolder({String? initialPath}) =>
      _invoke<String>('pickTree', {'initialPath': initialPath ?? ''});

  /// 扫描已授权的文件夹。[resolveMediaStore] 为 true 时优先返回 MediaStore 记录，
  /// 避免手动添加的文件夹与扫描结果产生重复曲目。
  Future<List<ScannedSong>> scanFolder(
    String treeUri, {
    bool resolveMediaStore = false,
  }) async => _parse(
    await _invoke<List<dynamic>>('scanTree', {
      'uri': treeUri,
      'resolveMediaStore': resolveMediaStore,
    }),
  );

  /// 手动选择一个或多个音频文件（系统文件选择器，可多选）。
  Future<List<ScannedSong>> pickFiles() async =>
      _parse(await _invoke<List<dynamic>>('pickFiles'));

  /// 批量删除歌曲文件（系统只弹一次确认）。结果里的 key 为 uri，无 uri 时为 path。
  Future<DeleteResult> deleteSongs(
    Iterable<({String uri, String path})> items,
  ) async {
    final list = items.toList();
    if (list.isEmpty) return const DeleteResult();
    final keys = [for (final i in list) i.uri.isNotEmpty ? i.uri : i.path];
    try {
      final raw = await _invoke<Map<dynamic, dynamic>>('deleteSongs', {
        'items': [
          for (final i in list) {'uri': i.uri, 'path': i.path},
        ],
      });
      if (raw == null) return DeleteResult(failed: keys);
      return DeleteResult(
        deleted: ((raw['deleted'] as List?) ?? const []).cast<String>(),
        failed: ((raw['failed'] as List?) ?? const []).cast<String>(),
        cancelled: raw['cancelled'] == true,
      );
    } on PlatformException {
      return DeleteResult(failed: keys);
    }
  }

  /// 删除单曲文件。返回 deleted / cancelled / failed。
  Future<String> deleteSong({required String uri, required String path}) async {
    final result = await deleteSongs([(uri: uri, path: path)]);
    if (result.deleted.isNotEmpty) return 'deleted';
    if (result.cancelled) return 'cancelled';
    return 'failed';
  }

  Future<Uint8List?> readRange({
    required String uri,
    required int offset,
    required int length,
  }) async {
    if (uri.isEmpty || length <= 0) return null;
    return _invoke<Uint8List>('readRange', {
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
    return _invoke<Uint8List>('readSiblingLyric', {
      'path': path,
      'folderUri': folderUri ?? '',
    });
  }

  /// 该目录当前是否已能读取同名 .lrc（低版本有存储权限，或已被 SAF 树授权覆盖）。
  Future<bool> canAccessFolder(String path) async {
    if (path.isEmpty) return false;
    return await _invoke<bool>('canAccessFolder', {'path': path}) ?? false;
  }

  List<ScannedSong> _parse(List<dynamic>? raw) {
    if (raw == null) return const [];
    return raw
        .whereType<Map<Object?, Object?>>()
        .map(ScannedSong.fromMap)
        .where((song) => song.uri.isNotEmpty)
        .toList();
  }
}

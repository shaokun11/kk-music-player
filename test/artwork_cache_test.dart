import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kk_music/core/platform/media_store_api.dart';
import 'package:kk_music/core/providers.dart';

class _FakeApi extends MediaStoreApi {
  final Map<String, Uint8List> art;
  int calls = 0;

  _FakeApi(this.art);

  @override
  Future<Uint8List?> artwork(String uri) async {
    calls++;
    return art[uri];
  }
}

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('kk_artwork_'));
  tearDown(() => tmp.deleteSync(recursive: true));

  test('fileFor 把封面落盘并按魔数判断扩展名', () async {
    final png = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 1, 2, 3]);
    final jpg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 9]);
    final api = _FakeApi({'a': png, 'b': jpg});
    final cache = ArtworkCache(api, cacheDirectory: () async => tmp);

    final pngPath = (await cache.fileFor('album:1', 'a'))!;
    final jpgPath = (await cache.fileFor('album:2', 'b'))!;
    expect(pngPath, endsWith('.png'));
    expect(jpgPath, endsWith('.jpg'));
    expect(pngPath, startsWith(tmp.path));
    expect(await File(pngPath).readAsBytes(), png);
    expect(await File(jpgPath).readAsBytes(), jpg);

    // 同键再次请求命中内存缓存，不再调用原生通道
    final before = api.calls;
    expect(await cache.fileFor('album:1', 'a'), pngPath);
    expect(api.calls, before);
  });

  test('没有封面时返回 null', () async {
    final cache = ArtworkCache(
      _FakeApi(const {}),
      cacheDirectory: () async => tmp,
    );
    expect(await cache.fileFor('x', 'missing'), isNull);
    expect(await tmp.list().toList(), isEmpty);
  });
}

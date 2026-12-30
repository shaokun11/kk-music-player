import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kk_music/core/audio/player_controller.dart';
import 'package:kk_music/core/db/database.dart';
import 'package:kk_music/core/platform/media_store_api.dart';
import 'package:kk_music/core/providers.dart';
import 'package:kk_music/core/settings/settings.dart';
import 'package:kk_music/core/widgets/song_list_view.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

Song _song(int i) => Song(
  id: i,
  path: 'song $i',
  uri: 'file://song $i',
  title: 'song $i',
  artist: 'artist',
  album: 'album',
  albumId: 'album',
  albumArtist: '',
  track: i,
  year: 0,
  durationMs: 180000,
  sizeBytes: 0,
  mimeType: 'audio/mpeg',
  dateModified: 0,
  dateAdded: 0,
  folderPath: '/music',
  source: 'mediastore',
  isFavorite: false,
  playCount: 0,
  lastPlayedAt: null,
  isMissing: false,
  isHidden: false,
  isManual: false,
);

PlayerState _playing(Song song) => PlayerState(
  queue: [song],
  index: 0,
  current: song,
  isPlaying: true,
  position: Duration.zero,
  duration: const Duration(minutes: 3),
  repeatMode: RepeatMode.all,
  shuffle: false,
  isLoading: false,
);

/// 测试用播放器：只维护当前曲目，不触碰音频与数据库。
class _FakePlayer extends PlayerNotifier {
  _FakePlayer(Song song) : current = song;

  Song current;

  @override
  PlayerState build() => _playing(current);

  void switchTo(Song song) {
    current = song;
    state = _playing(song);
  }
}

/// 不读取真实封面（避免走平台通道）。
class _NoArtwork extends ArtworkCache {
  _NoArtwork() : super(MediaStoreApi());

  @override
  Future<Uint8List?> get(String key, String uri) async => null;
}

List<Song> _songs([int count = 60]) => [
  for (var i = 0; i < count; i++) _song(i),
];

Widget _app({
  required _FakePlayer player,
  required List<Song> songs,
  ValueListenable<List<Song>>? songsListenable,
}) {
  return ProviderScope(
    overrides: [
      playerProvider.overrideWith(() => player),
      artworkCacheProvider.overrideWithValue(_NoArtwork()),
    ],
    child: MaterialApp(
      home: Scaffold(
        body: ValueListenableBuilder<List<Song>>(
          valueListenable: songsListenable ?? ValueNotifier(songs),
          builder: (_, list, _) =>
              SongListView(songs: list, header: const SizedBox(height: 40)),
        ),
      ),
    ),
  );
}

/// 滚动在延迟 360ms 后开始、持续 450ms；按 100ms 一帧推进到结束。
Future<void> _settle(WidgetTester tester, [int frames = 12]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  await tester.pumpAndSettle();
}

List<int> _visibleSongs(WidgetTester tester, int count) => [
  for (var i = 0; i < count; i++)
    if (find.text('song $i').evaluate().isNotEmpty) i,
];

void main() {
  testWidgets('从播放页返回：定位到正在播放的曲目', (tester) async {
    final player = _FakePlayer(_song(40));
    await tester.pumpWidget(_app(player: player, songs: _songs()));
    await tester.pumpAndSettle();
    expect(find.text('song 40'), findsNothing);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(SongListView)),
    );
    container.read(playerPageDismissProvider.notifier).dismiss();
    await _settle(tester);

    expect(find.text('song 40'), findsOneWidget);
  });

  testWidgets('关闭长按菜单、删除歌曲、切歌都不会挪动列表', (tester) async {
    final player = _FakePlayer(_song(40));
    final songs = ValueNotifier<List<Song>>(_songs());
    addTearDown(songs.dispose);
    await tester.pumpWidget(
      _app(player: player, songs: songs.value, songsListenable: songs),
    );
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(SongListView)),
    );
    final context = tester.element(find.byType(SongListView));

    // 先按「从播放页返回」定位到当前曲目
    container.read(playerPageDismissProvider.notifier).dismiss();
    await _settle(tester);
    expect(find.text('song 40'), findsOneWidget);

    // 用户滑到别处
    await tester.drag(
      find.byType(ScrollablePositionedList),
      const Offset(0, 1500),
    );
    await tester.pumpAndSettle();
    expect(find.text('song 40'), findsNothing);
    final visible = _visibleSongs(tester, 60);
    expect(visible, isNotEmpty);
    expect(visible, isNot(contains(40)));

    // 打开再关闭长按菜单 —— 以前会被当成「返回列表」而跳回当前曲目
    showModalBottomSheet<void>(
      context: context,
      builder: (_) => const SizedBox(height: 120),
    );
    await tester.pumpAndSettle();
    Navigator.of(context).pop();
    await _settle(tester);
    expect(find.text('song 40'), findsNothing);

    // 删除一首可见的歌：列表刷新，其余可见项保持原位
    songs.value = [...songs.value]..removeAt(visible.first);
    await _settle(tester);
    expect(find.text('song ${visible.first}'), findsNothing);
    for (final i in visible.skip(1)) {
      expect(find.text('song $i'), findsOneWidget);
    }
    expect(find.text('song 40'), findsNothing);

    // 切歌
    player.switchTo(_song(41));
    await _settle(tester);
    expect(find.text('song 41'), findsNothing);
  });

  testWidgets('列表被其它页面盖住时不定位，回到列表仍在原位', (tester) async {
    final player = _FakePlayer(_song(40));
    await tester.pumpWidget(_app(player: player, songs: _songs()));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(SongListView)),
    );
    final context = tester.element(find.byType(SongListView));

    container.read(playerPageDismissProvider.notifier).dismiss();
    await _settle(tester);
    await tester.drag(
      find.byType(ScrollablePositionedList),
      const Offset(0, 1500),
    );
    await tester.pumpAndSettle();
    expect(find.text('song 40'), findsNothing);

    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Center(child: Text('cover'))),
      ),
    );
    await tester.pumpAndSettle();
    // 播放页收起信号到达时，列表被其它页面盖住：不定位
    container.read(playerPageDismissProvider.notifier).dismiss();
    await _settle(tester, 15);

    Navigator.of(context).pop();
    await tester.pumpAndSettle();
    expect(find.text('cover'), findsNothing);
    expect(find.text('song 40'), findsNothing);
  });

  testWidgets('列表带滚动条，滚动时滑块淡入', (tester) async {
    final player = _FakePlayer(_song(40));
    await tester.pumpWidget(_app(player: player, songs: _songs()));
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byType(Scrollbar),
        matching: find.byType(ScrollablePositionedList),
      ),
      findsOneWidget,
    );
    ScrollbarPainter painter() => tester
        .widgetList<CustomPaint>(
          find.descendant(
            of: find.byType(Scrollbar),
            matching: find.byType(CustomPaint),
          ),
        )
        .map((paint) => paint.foregroundPainter)
        .whereType<ScrollbarPainter>()
        .single;

    expect(painter().fadeoutOpacityAnimation.value, 0);
    await tester.drag(
      find.byType(ScrollablePositionedList),
      const Offset(0, -300),
    );
    // 淡入动画从下一帧开始，推进两帧
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    expect(painter().fadeoutOpacityAnimation.value, greaterThan(0));
  });
}

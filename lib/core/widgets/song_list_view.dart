import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kk_music/core/audio/player_controller.dart';
import 'package:kk_music/core/db/database.dart';
import 'package:kk_music/core/widgets/song_tile.dart';
import 'package:kk_music/features/library/widgets/song_actions_sheet.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

/// 歌曲列表：头部 + 歌曲项。正在播放的曲目高亮；
/// 返回到列表（页面/标签页重新可见）或切歌时，自动滚动到当前曲目所在位置。
class SongListView extends ConsumerStatefulWidget {
  final List<Song> songs;
  final Widget header;
  final Widget Function(BuildContext context, Song song, bool isCurrent)?
  trailing;
  final ValueChanged<Song>? onRemove;
  final EdgeInsets? padding;
  final ScrollPhysics? physics;

  const SongListView({
    super.key,
    required this.songs,
    required this.header,
    this.trailing,
    this.onRemove,
    this.padding = const EdgeInsets.only(bottom: 24),
    this.physics,
  });

  @override
  ConsumerState<SongListView> createState() => _SongListViewState();
}

class _SongListViewState extends ConsumerState<SongListView> {
  final ItemScrollController _scroll = ItemScrollController();
  final ItemPositionsListener _positions = ItemPositionsListener.create();
  bool _visible = true;
  bool _dragging = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 标签页可见 且 没有被其它页面（如播放页）盖住 → 列表处于可见状态
    final visible =
        TickerMode.valuesOf(context).enabled &&
        (ModalRoute.of(context)?.isCurrent ?? true);
    if (visible && !_visible) {
      // 刚回到列表：等页面转场结束后再定位到正在播放的曲目
      _scheduleScroll(const Duration(milliseconds: 380));
    }
    _visible = visible;
  }

  /// 在下一帧（可选再延迟）之后定位到当前曲目；执行时再判断是否已经可见。
  /// 延迟到布局完成后是因为迷你播放条出现、路由转场都会改变列表的视口。
  void _scheduleScroll([Duration? delay]) {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (delay != null) await Future<void>.delayed(delay);
      if (mounted) _scrollToCurrent();
    });
  }

  void _scrollToCurrent() {
    final path = ref.read(playerProvider).current?.path;
    if (path == null || !_scroll.isAttached) return;
    final index = widget.songs.indexWhere((song) => song.path == path);
    if (index < 0) return;
    final item = index + 1;
    // 已经完整可见就不动，避免打断用户浏览
    for (final position in _positions.itemPositions.value) {
      if (position.index == item &&
          position.itemLeadingEdge >= 0 &&
          position.itemTrailingEdge <= 1) {
        return;
      }
    }
    _scroll.scrollTo(
      index: item,
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOutCubic,
      alignment: 0.5,
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<String?>(playerProvider.select((s) => s.current?.path), (
      previous,
      next,
    ) {
      if (next != null && next != previous && _visible && !_dragging) {
        _scheduleScroll();
      }
    });
    final currentPath = ref.watch(
      playerProvider.select((s) => s.current?.path),
    );

    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification is ScrollStartNotification &&
            notification.dragDetails != null) {
          _dragging = true;
        } else if (notification is ScrollEndNotification) {
          _dragging = false;
        }
        return false;
      },
      child: ScrollablePositionedList.builder(
        itemCount: widget.songs.length + 1,
        itemScrollController: _scroll,
        itemPositionsListener: _positions,
        physics: widget.physics ?? const AlwaysScrollableScrollPhysics(),
        padding: widget.padding,
        itemBuilder: (context, index) {
          if (index == 0) return widget.header;
          final song = widget.songs[index - 1];
          final isCurrent = song.path == currentPath;
          return SongTile(
            song: song,
            selected: isCurrent,
            onTap: () => ref
                .read(playerProvider.notifier)
                .playAll(widget.songs, index: index - 1),
            onLongPress: () => showSongActions(
              context,
              ref,
              song,
              onRemoved: widget.onRemove == null
                  ? null
                  : () => widget.onRemove!(song),
            ),
            trailing: widget.trailing?.call(context, song, isCurrent),
          );
        },
      ),
    );
  }
}

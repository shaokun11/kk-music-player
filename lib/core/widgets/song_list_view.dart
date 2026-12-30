import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kk_music/core/audio/player_controller.dart';
import 'package:kk_music/core/db/database.dart';
import 'package:kk_music/core/providers.dart';
import 'package:kk_music/core/widgets/app_toast.dart';
import 'package:kk_music/core/widgets/song_tile.dart';
import 'package:kk_music/features/library/widgets/song_actions_sheet.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

/// 歌曲列表：头部 + 歌曲项。正在播放的曲目高亮；
/// 只在从播放页收起回到列表时，定位到当前曲目所在位置；
/// 关闭弹窗、删除歌曲、切歌、切换标签页都不会挪动列表，避免打断浏览；
/// 滚动时显示滚动条；支持多选后的批量操作（播放 / 队列 / 歌单 / 收藏 / 移除 / 删除 / 从歌单移除）。
class SongListView extends ConsumerStatefulWidget {
  final List<Song> songs;
  final Widget header;
  final Widget Function(BuildContext context, Song song, bool isCurrent)?
  trailing;
  final ValueChanged<Song>? onRemove;
  final String removeLabel;
  final EdgeInsets? padding;
  final ScrollPhysics? physics;

  const SongListView({
    super.key,
    required this.songs,
    required this.header,
    this.trailing,
    this.onRemove,
    this.removeLabel = '从列表移除',
    this.padding = const EdgeInsets.only(bottom: 24),
    this.physics,
  });

  @override
  ConsumerState<SongListView> createState() => _SongListViewState();
}

class _SongListViewState extends ConsumerState<SongListView> {
  final ItemScrollController _scroll = ItemScrollController();
  final ItemPositionsListener _positions = ItemPositionsListener.create();
  bool _dragging = false;
  bool _selecting = false;
  final Set<String> _selected = {};

  List<Song> get _selectedSongs => [
    for (final song in widget.songs)
      if (_selected.contains(song.path)) song,
  ];

  @override
  void didUpdateWidget(covariant SongListView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_selecting) {
      final alive = {for (final song in widget.songs) song.path};
      _selected.removeWhere((path) => !alive.contains(path));
      if (_selected.isEmpty) _selecting = false;
    }
  }

  /// 从播放页回到列表：等转场结束、列表重新可见后再定位。
  /// 转场期间列表仍被播放页盖住（迷你播放条出现也会改变视口），所以先延迟；
  /// 届时若仍不可见则短暂重试，超时放弃（例如列表被其它页面盖住）。
  void _scheduleScrollToCurrent() {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await Future<void>.delayed(const Duration(milliseconds: 360));
      for (var attempt = 0; attempt < 4; attempt++) {
        if (!mounted || _scrollToCurrent()) return;
        await Future<void>.delayed(const Duration(milliseconds: 120));
      }
    });
  }

  /// 定位到当前曲目。返回 true 表示已处理（已定位 / 已在视口内 / 无需处理），
  /// 返回 false 表示列表当前不可见或尚未挂载，可稍后重试。
  bool _scrollToCurrent() {
    if (_selecting || _dragging) return true;
    // 标签页未显示、或被不透明页面（如正在退出的播放页）盖住时不算可见
    if (!TickerMode.valuesOf(context).enabled) return false;
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return false;
    if (!_scroll.isAttached) return false;
    final path = ref.read(playerProvider).current?.path;
    if (path == null) return true;
    final index = widget.songs.indexWhere((song) => song.path == path);
    if (index < 0) return true;
    final item = index + 1;
    // 已经完整可见就不动，避免打断用户浏览
    for (final position in _positions.itemPositions.value) {
      if (position.index == item &&
          position.itemLeadingEdge >= 0 &&
          position.itemTrailingEdge <= 1) {
        return true;
      }
    }
    _scroll.scrollTo(
      index: item,
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOutCubic,
      alignment: 0.5,
    );
    return true;
  }

  // ------------------------------------------------------------------ selection

  void _enterSelection(String path) {
    setState(() {
      _selecting = true;
      _selected
        ..clear()
        ..add(path);
    });
  }

  void _exitSelection() {
    setState(() {
      _selecting = false;
      _selected.clear();
    });
  }

  void _toggle(String path) {
    setState(() {
      if (!_selected.remove(path)) _selected.add(path);
      if (_selected.isEmpty) _selecting = false;
    });
  }

  void _toggleAll() {
    setState(() {
      if (_selected.length == widget.songs.length) {
        _selected.clear();
        _selecting = false;
      } else {
        _selected
          ..clear()
          ..addAll(widget.songs.map((song) => song.path));
      }
    });
  }

  Future<void> _runBatch(Future<void> Function(List<Song> songs) action) async {
    final songs = _selectedSongs;
    if (songs.isEmpty) return;
    _exitSelection();
    await action(songs);
  }

  // ------------------------------------------------------------------ build

  @override
  Widget build(BuildContext context) {
    // 只在播放页收起时定位到当前曲目；关闭弹窗、删除歌曲、切歌、切换标签页都不触发
    ref.listen(playerPageDismissProvider, (_, _) => _scheduleScrollToCurrent());
    final currentPath = ref.watch(
      playerProvider.select((s) => s.current?.path),
    );
    final basePadding = widget.padding ?? const EdgeInsets.only(bottom: 24);
    final listPadding = _selecting
        ? EdgeInsets.only(bottom: basePadding.bottom + 96)
        : basePadding;

    final list = NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification is ScrollStartNotification &&
            notification.dragDetails != null) {
          _dragging = true;
        } else if (notification is ScrollEndNotification) {
          _dragging = false;
        }
        return false;
      },
      // 滑动时显示滚动条，停止后自动淡出
      child: Scrollbar(
        thickness: 4,
        radius: const Radius.circular(2),
        child: ScrollablePositionedList.builder(
          itemCount: widget.songs.length + 1,
          itemScrollController: _scroll,
          itemPositionsListener: _positions,
          physics: widget.physics ?? const AlwaysScrollableScrollPhysics(),
          padding: listPadding,
          itemBuilder: (context, index) {
            if (index == 0) return widget.header;
            final song = widget.songs[index - 1];
            final isCurrent = song.path == currentPath;
            final isSelected = _selected.contains(song.path);
            final scheme = Theme.of(context).colorScheme;
            return SongTile(
              song: song,
              selected: _selecting ? isSelected : isCurrent,
              leading: _selecting
                  ? Icon(
                      isSelected
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      color: isSelected
                          ? scheme.primary
                          : scheme.onSurfaceVariant,
                    )
                  : null,
              onTap: _selecting
                  ? () => _toggle(song.path)
                  : () => ref
                        .read(playerProvider.notifier)
                        .playAll(widget.songs, index: index - 1),
              onLongPress: _selecting
                  ? () => _toggle(song.path)
                  : () {
                      HapticFeedback.selectionClick();
                      showSongActions(
                        context,
                        ref,
                        song,
                        onRemoved: widget.onRemove == null
                            ? null
                            : () => widget.onRemove!(song),
                        onMultiSelect: () => _enterSelection(song.path),
                      );
                    },
              trailing: _selecting
                  ? null
                  : widget.trailing?.call(context, song, isCurrent),
            );
          },
        ),
      ),
    );

    return PopScope(
      canPop: !_selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _selecting) _exitSelection();
      },
      child: Stack(
        children: [
          list,
          if (_selecting)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: _SelectionBar(
                count: _selected.length,
                total: widget.songs.length,
                allSelected: _selected.length == widget.songs.length,
                onClose: _exitSelection,
                onToggleAll: _toggleAll,
                onPlay: () => _runBatch(
                  (songs) => ref.read(playerProvider.notifier).playAll(songs),
                ),
                onPlayNext: () => _runBatch((songs) async {
                  final player = ref.read(playerProvider.notifier);
                  for (final song in songs.reversed) {
                    await player.playNext(song);
                  }
                  if (context.mounted) {
                    showAppToast(context, '已加入下一首播放（${songs.length} 首）');
                  }
                }),
                onAddToQueue: () => _runBatch((songs) async {
                  final player = ref.read(playerProvider.notifier);
                  for (final song in songs) {
                    await player.addToQueue(song);
                  }
                  if (context.mounted) {
                    showAppToast(context, '已加入播放队列（${songs.length} 首）');
                  }
                }),
                onAddToPlaylist: () => _runBatch(
                  (songs) => showBatchPlaylistPicker(context, ref, songs),
                ),
                onFavorite: () => _runBatch((songs) async {
                  final db = ref.read(databaseProvider);
                  final makeFavorite = !songs.every((song) => song.isFavorite);
                  for (final song in songs) {
                    await db.setFavorite(song.id, makeFavorite);
                  }
                  if (context.mounted) {
                    showAppToast(
                      context,
                      makeFavorite ? '已收藏 ${songs.length} 首' : '已取消收藏',
                    );
                  }
                }),
                onRemove: widget.onRemove == null
                    ? null
                    : () => _runBatch((songs) async {
                        for (final song in songs) {
                          widget.onRemove!(song);
                        }
                      }),
                removeLabel: widget.removeLabel,
                onHide: () => _runBatch(
                  (songs) => hideSongsFromLibrary(context, ref, songs),
                ),
                onDelete: () =>
                    _runBatch((songs) => deleteSongFiles(context, ref, songs)),
              ),
            ),
        ],
      ),
    );
  }
}

/// 多选状态下的底部操作栏。
class _SelectionBar extends StatelessWidget {
  final int count;
  final int total;
  final bool allSelected;
  final VoidCallback onClose;
  final VoidCallback onToggleAll;
  final VoidCallback onPlay;
  final VoidCallback onPlayNext;
  final VoidCallback onAddToQueue;
  final VoidCallback onAddToPlaylist;
  final VoidCallback onFavorite;
  final VoidCallback? onRemove;
  final String removeLabel;
  final VoidCallback onHide;
  final VoidCallback onDelete;

  const _SelectionBar({
    required this.count,
    required this.total,
    required this.allSelected,
    required this.onClose,
    required this.onToggleAll,
    required this.onPlay,
    required this.onPlayNext,
    required this.onAddToQueue,
    required this.onAddToPlaylist,
    required this.onFavorite,
    required this.onRemove,
    required this.removeLabel,
    required this.onHide,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Material(
      color: scheme.surfaceContainerHigh,
      elevation: 8,
      shadowColor: Colors.black.withValues(alpha: 0.25),
      borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: '退出多选',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: onClose,
                  ),
                  Expanded(
                    child: Text('已选 $count 首', style: textTheme.titleSmall),
                  ),
                  TextButton(
                    onPressed: onToggleAll,
                    child: Text(allSelected ? '取消全选' : '全选（$total）'),
                  ),
                ],
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  IconButton(
                    tooltip: '播放',
                    icon: const Icon(Icons.play_arrow_rounded),
                    onPressed: count == 0 ? null : onPlay,
                  ),
                  IconButton(
                    tooltip: '下一首播放',
                    icon: const Icon(Icons.playlist_play_rounded),
                    onPressed: count == 0 ? null : onPlayNext,
                  ),
                  IconButton(
                    tooltip: '加入播放队列',
                    icon: const Icon(Icons.queue_music_rounded),
                    onPressed: count == 0 ? null : onAddToQueue,
                  ),
                  IconButton(
                    tooltip: '添加到歌单',
                    icon: const Icon(Icons.playlist_add_rounded),
                    onPressed: count == 0 ? null : onAddToPlaylist,
                  ),
                  IconButton(
                    tooltip: '收藏',
                    icon: const Icon(Icons.favorite_border_rounded),
                    onPressed: count == 0 ? null : onFavorite,
                  ),
                  PopupMenuButton<String>(
                    tooltip: '更多',
                    enabled: count > 0,
                    onSelected: (value) {
                      switch (value) {
                        case 'hide':
                          onHide();
                        case 'delete':
                          onDelete();
                        case 'remove':
                          onRemove?.call();
                      }
                    },
                    itemBuilder: (_) => [
                      if (onRemove != null)
                        PopupMenuItem(
                          value: 'remove',
                          child: ListTile(
                            leading: const Icon(
                              Icons.remove_circle_outline_rounded,
                            ),
                            title: Text(removeLabel),
                          ),
                        ),
                      const PopupMenuItem(
                        value: 'hide',
                        child: ListTile(
                          leading: Icon(Icons.visibility_off_outlined),
                          title: Text('从曲库移除'),
                        ),
                      ),
                      PopupMenuItem(
                        value: 'delete',
                        child: ListTile(
                          leading: Icon(
                            Icons.delete_outline_rounded,
                            color: scheme.error,
                          ),
                          title: Text(
                            '删除音乐文件',
                            style: TextStyle(color: scheme.error),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

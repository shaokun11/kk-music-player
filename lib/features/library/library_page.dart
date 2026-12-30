import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kk_music/core/widgets/keep_alive.dart';
import 'package:kk_music/features/library/tabs/albums_tab.dart';
import 'package:kk_music/features/library/tabs/artists_tab.dart';
import 'package:kk_music/features/library/tabs/folders_tab.dart';
import 'package:kk_music/features/library/tabs/playlists_tab.dart';
import 'package:kk_music/features/library/tabs/songs_tab.dart';
import 'package:kk_music/features/scan/scan_controller.dart';
import 'package:kk_music/features/settings/settings_page.dart';

class LibraryPage extends ConsumerStatefulWidget {
  const LibraryPage({super.key});

  @override
  ConsumerState<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends ConsumerState<LibraryPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(scanProvider.notifier).scanIfNeeded();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DefaultTabController(
      length: 5,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('音乐库'),
          actions: [
            IconButton(
              tooltip: '搜索',
              icon: const Icon(Icons.search_rounded),
              onPressed: () => context.push('/search'),
            ),
            IconButton(
              tooltip: '扫描设置',
              icon: const Icon(Icons.manage_search_rounded),
              onPressed: () => context.push('/scan'),
            ),
            IconButton(
              tooltip: '设置',
              icon: const Icon(Icons.settings_outlined),
              onPressed: () => SettingsPage.open(context),
            ),
            const SizedBox(width: 4),
          ],
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            indicatorColor: scheme.primary,
            indicatorSize: TabBarIndicatorSize.label,
            labelColor: scheme.primary,
            unselectedLabelColor: scheme.onSurfaceVariant,
            labelStyle: const TextStyle(fontWeight: FontWeight.w600),
            tabs: const [
              Tab(text: '歌曲'),
              Tab(text: '专辑'),
              Tab(text: '歌手'),
              Tab(text: '文件夹'),
              Tab(text: '歌单'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            // 切走后保留各标签页的滚动位置与状态；未显示的标签页暂停动画
            KeepAliveTab(index: 0, child: const SongsTab()),
            KeepAliveTab(index: 1, child: const AlbumsTab()),
            KeepAliveTab(index: 2, child: const ArtistsTab()),
            KeepAliveTab(index: 3, child: const FoldersTab()),
            KeepAliveTab(index: 4, child: const PlaylistsTab()),
          ],
        ),
      ),
    );
  }
}

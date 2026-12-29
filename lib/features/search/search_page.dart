import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kk_music/core/audio/player_controller.dart';
import 'package:kk_music/core/db/database.dart';
import 'package:kk_music/app/theme.dart';
import 'package:kk_music/core/providers.dart';
import 'package:kk_music/features/library/library_providers.dart';
import 'package:kk_music/core/widgets/empty_state.dart';
import 'package:kk_music/core/widgets/song_tile.dart';
import 'package:kk_music/features/library/widgets/song_actions_sheet.dart';

class SearchQueryNotifier extends Notifier<String> {
  @override
  String build() => '';

  void updateQuery(String value) => state = value;
}

final searchQueryProvider = NotifierProvider<SearchQueryNotifier, String>(
  SearchQueryNotifier.new,
);
final searchResultsProvider = FutureProvider.autoDispose<List<Song>>((
  ref,
) async {
  final query = ref.watch(searchQueryProvider).trim();
  if (query.isEmpty) return const [];
  // 曲库结构（曲目集合 / 隐藏状态）变化时重新查询，移除或删除后结果能及时刷新
  ref.watch(
    songsProvider.select(
      (value) =>
          value.asData?.value.map((s) => '${s.path}:${s.isHidden}').join('|') ??
          '',
    ),
  );
  await Future<void>.delayed(const Duration(milliseconds: 220));
  return ref.read(databaseProvider).searchSongs(query);
});

class SearchPage extends ConsumerStatefulWidget {
  const SearchPage({super.key});

  @override
  ConsumerState<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends ConsumerState<SearchPage> {
  final TextEditingController _controller = TextEditingController();
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 200), () {
      ref.read(searchQueryProvider.notifier).updateQuery(value);
    });
  }

  @override
  Widget build(BuildContext context) {
    final query = ref.watch(searchQueryProvider);
    final results = ref.watch(searchResultsProvider);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _controller,
          autofocus: true,
          onChanged: _onChanged,
          decoration: InputDecoration(
            hintText: '搜索歌曲、歌手、专辑',
            prefixIcon: const Icon(Icons.search_rounded, size: 22),
            suffixIcon: _controller.text.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.clear_rounded, size: 20),
                    onPressed: () {
                      _controller.clear();
                      ref.read(searchQueryProvider.notifier).updateQuery('');
                      setState(() {});
                    },
                  ),
            filled: true,
            fillColor: scheme.surfaceContainerHighest,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 10,
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none,
            ),
          ),
        ),
      ),
      body: query.trim().isEmpty
          ? _SearchHints(
              onPick: (keyword) {
                _controller.text = keyword;
                ref.read(searchQueryProvider.notifier).updateQuery(keyword);
                setState(() {});
              },
            )
          : results.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => EmptyState(
                icon: Icons.error_outline_rounded,
                title: '搜索失败',
                subtitle: error.toString(),
              ),
              data: (songs) {
                if (songs.isEmpty) {
                  return EmptyState(
                    icon: Icons.search_off_rounded,
                    title: '没有找到「$query」',
                    subtitle: '换个关键词试试',
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.only(top: 8, bottom: 24),
                  itemCount: songs.length,
                  itemBuilder: (context, index) {
                    final song = songs[index];
                    return SongTile(
                      song: song,
                      onTap: () => ref
                          .read(playerProvider.notifier)
                          .playAll(songs, index: index),
                      onLongPress: () => showSongActions(context, ref, song),
                    );
                  },
                );
              },
            ),
    );
  }
}

class _SearchHints extends ConsumerWidget {
  final ValueChanged<String> onPick;

  const _SearchHints({required this.onPick});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recent = ref.watch(recentSongsProvider).asData?.value ?? const [];
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final chips = <String>{...recent.take(6).map((song) => song.displayArtist)}
        .where((item) => item.trim().isNotEmpty)
        .toList();

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.page),
      children: [
        Text('试试搜索', style: textTheme.titleMedium),
        const SizedBox(height: 12),
        if (chips.isEmpty)
          Text(
            '输入歌曲名、歌手或专辑名',
            style: textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final chip in chips)
                ActionChip(label: Text(chip), onPressed: () => onPick(chip)),
            ],
          ),
        if (recent.isNotEmpty) ...[
          const SizedBox(height: 28),
          Text('最近播放', style: textTheme.titleMedium),
          const SizedBox(height: 8),
          for (final song in recent.take(5))
            SongTile(
              song: song,
              onTap: () => ref
                  .read(playerProvider.notifier)
                  .playAll(recent, index: recent.indexOf(song)),
              onLongPress: () => showSongActions(context, ref, song),
              contentPadding: EdgeInsets.zero,
            ),
        ],
      ],
    );
  }
}

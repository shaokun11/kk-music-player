import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kk_music/core/db/database.dart';
import 'package:kk_music/core/lyrics/lrc_repository.dart';
import 'package:kk_music/core/utils/format.dart';

/// 在线搜索并选择正确的歌词；选中后固定为该歌曲的歌词。
Future<void> showLyricSearchSheet(
  BuildContext context,
  WidgetRef ref,
  Song song,
) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _LyricSearchSheet(song: song),
  );
}

class _LyricSearchSheet extends ConsumerStatefulWidget {
  final Song song;

  const _LyricSearchSheet({required this.song});

  @override
  ConsumerState<_LyricSearchSheet> createState() => _LyricSearchSheetState();
}

class _LyricSearchSheetState extends ConsumerState<_LyricSearchSheet> {
  late final TextEditingController _query = TextEditingController(
    text: [
      widget.song.title.trim(),
      if (widget.song.hasArtist) widget.song.artist.trim(),
    ].where((part) => part.isNotEmpty).join(' '),
  );
  List<LyricCandidate>? _results;
  bool _searching = false;
  bool _searched = false;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final query = _query.text.trim();
    if (query.isEmpty) return;
    setState(() {
      _searching = true;
      _searched = true;
    });
    final results = await ref
        .read(lyricsRepositoryProvider)
        .searchOnline(query);
    if (!mounted) return;
    setState(() {
      _results = results;
      _searching = false;
    });
  }

  Future<void> _pick(LyricCandidate candidate) async {
    final repository = ref.read(lyricsRepositoryProvider);
    final parsed = await repository.pinCandidate(widget.song, candidate);
    // 用户主动选择了正确歌词，顺手重新开启这首歌的歌词
    await repository.setDisabled(widget.song, false);
    if (!mounted) return;
    Navigator.of(context).pop();
    ref.invalidate(lyricsProvider(widget.song));
    if (parsed == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('这条歌词无法解析')));
    } else {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('已使用「${candidate.title}」的歌词')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final results = _results ?? const [];
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.75,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('搜索正确的歌词', style: textTheme.titleMedium),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: TextField(
                controller: _query,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: '歌名 歌手',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _searching
                      ? const Padding(
                          padding: EdgeInsets.all(12),
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : IconButton(
                          icon: const Icon(Icons.arrow_forward_rounded),
                          onPressed: _search,
                        ),
                  border: const OutlineInputBorder(
                    borderRadius: BorderRadius.all(Radius.circular(14)),
                  ),
                ),
                onSubmitted: (_) => _search(),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: _searching
                  ? const Center(child: CircularProgressIndicator())
                  : results.isEmpty
                  ? Center(
                      child: Text(
                        _searched ? '没有找到匹配的歌词' : '输入关键词后搜索',
                        style: textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.only(bottom: 24),
                      itemCount: results.length,
                      itemBuilder: (context, index) {
                        final item = results[index];
                        return ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 2,
                          ),
                          leading: Icon(
                            item.synced
                                ? Icons.lyrics_rounded
                                : Icons.notes_rounded,
                            color: item.synced
                                ? scheme.primary
                                : scheme.onSurfaceVariant,
                          ),
                          title: Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            [
                              item.artist,
                              item.album,
                              if (item.durationMs > 0)
                                formatDuration(
                                  Duration(milliseconds: item.durationMs),
                                ),
                            ].where((part) => part.isNotEmpty).join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: const Icon(Icons.check_rounded),
                          onTap: () => _pick(item),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 手动编辑 / 粘贴 LRC 歌词；保存后固定为该歌曲的歌词。
Future<void> showLyricEditorDialog(
  BuildContext context,
  WidgetRef ref,
  Song song,
) async {
  final repository = ref.read(lyricsRepositoryProvider);
  final initial = await repository.rawLyricsFor(song);
  if (!context.mounted) return;
  final controller = TextEditingController(text: initial);
  final saved = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('编辑歌词'),
      content: SizedBox(
        width: double.maxFinite,
        child: TextField(
          controller: controller,
          autofocus: initial.isEmpty,
          maxLines: 10,
          minLines: 6,
          keyboardType: TextInputType.multiline,
          decoration: const InputDecoration(
            hintText: '[00:12.34]歌词一行一行\n支持 LRC 时间轴，也可直接粘贴纯歌词',
            border: OutlineInputBorder(),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('保存'),
        ),
      ],
    ),
  );
  if (saved == true && controller.text.trim().isNotEmpty) {
    await repository.pinText(song, controller.text);
    await repository.setDisabled(song, false);
    ref.invalidate(lyricsProvider(song));
  }
  controller.dispose();
}

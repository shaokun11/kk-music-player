import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kk_music/app/theme.dart';
import 'package:kk_music/core/db/database.dart';
import 'package:kk_music/core/providers.dart';
import 'package:kk_music/core/settings/settings.dart';
import 'package:kk_music/core/utils/format.dart';
import 'package:kk_music/core/widgets/empty_state.dart';
import 'package:kk_music/features/detail/folder_songs_page.dart';
import 'package:kk_music/features/library/library_providers.dart';

class FoldersTab extends ConsumerWidget {
  const FoldersTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final folders = ref.watch(foldersProvider).asData?.value ?? const [];
    final settings = ref.watch(settingsProvider).value ?? const AppSettings();
    if (folders.isEmpty) {
      return const EmptyState(
        icon: Icons.folder_open_rounded,
        title: '还没有文件夹',
        subtitle: '扫描本地音乐后会按文件夹归类',
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.page,
        8,
        AppSpacing.page,
        24,
      ),
      itemCount: folders.length,
      itemBuilder: (context, index) => _FolderTile(
        folder: folders[index],
        excluded: settings.excludedFolders.contains(folders[index].path),
      ),
    );
  }
}

class _FolderTile extends ConsumerWidget {
  final FolderGroup folder;
  final bool excluded;

  const _FolderTile({required this.folder, required this.excluded});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => FolderSongsPage.push(context, folder.path, folder.name),
      onLongPress: () => _toggleExclude(context, ref),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: excluded
                    ? scheme.errorContainer.withValues(alpha: 0.6)
                    : scheme.secondaryContainer,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                excluded ? Icons.folder_off_rounded : Icons.folder_rounded,
                color: excluded
                    ? scheme.onErrorContainer
                    : scheme.onSecondaryContainer,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    folder.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${folder.songCount} 首 · ${formatTotalDuration(Duration(milliseconds: folder.totalMs))}',
                    style: textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  Text(
                    folder.path,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
                    ),
                  ),
                ],
              ),
            ),
            if (excluded)
              Text(
                '已排除',
                style: textTheme.labelSmall?.copyWith(color: scheme.error),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _toggleExclude(BuildContext context, WidgetRef ref) async {
    final settings = ref.read(settingsProvider).value ?? const AppSettings();
    final excluded = List<String>.from(settings.excludedFolders);
    final messenger = ScaffoldMessenger.of(context);
    if (excluded.contains(folder.path)) {
      excluded.remove(folder.path);
      ref.read(settingsProvider.notifier).mutate(
            (current) => current.copyWith(excludedFolders: excluded),
          );
      messenger.showSnackBar(
        SnackBar(content: Text('已恢复扫描「${folder.name}」')),
      );
    } else {
      excluded.add(folder.path);
      ref.read(settingsProvider.notifier).mutate(
            (current) => current.copyWith(excludedFolders: excluded),
          );
      messenger.showSnackBar(
        SnackBar(content: Text('已排除「${folder.name}」，重新扫描后生效')),
      );
    }
  }
}
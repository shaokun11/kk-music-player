import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kk_music/app/theme.dart';
import 'package:kk_music/core/providers.dart';
import 'package:kk_music/core/settings/settings.dart';
import 'package:kk_music/features/library/library_providers.dart';
import 'package:kk_music/features/scan/scan_controller.dart';

class FolderSettingsPage extends ConsumerWidget {
  const FolderSettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider).value ?? const AppSettings();
    final folders = ref.watch(foldersProvider).asData?.value ?? const [];
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final excluded = settings.excludedFolders.toSet();

    return Scaffold(
      appBar: AppBar(title: const Text('文件夹')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.page,
          8,
          AppSpacing.page,
          32,
        ),
        children: [
          Text('自定义文件夹', style: textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            '添加系统媒体库之外的目录。通过系统文件选择器授权，不需要「所有文件访问权限」。',
            style: textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),
          if (settings.customFolders.isEmpty)
            Card(
              child: ListTile(
                leading: const Icon(Icons.create_new_folder_outlined),
                title: const Text('还没有自定义文件夹'),
                subtitle: const Text('点击下方按钮添加'),
              ),
            )
          else
            Card(
              child: Column(
                children: [
                  for (var i = 0; i < settings.customFolders.length; i++) ...[
                    if (i > 0) const Divider(height: 1, indent: 56),
                    ListTile(
                      leading: const Icon(Icons.folder_rounded),
                      title: Text(
                        _folderName(settings.customFolders[i]),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        settings.customFolders[i],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: IconButton(
                        icon: const Icon(Icons.delete_outline_rounded),
                        onPressed: () => _removeCustomFolder(
                          context,
                          ref,
                          settings.customFolders[i],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          const SizedBox(height: 8),
          FilledButton.tonalIcon(
            onPressed: () => _addCustomFolder(context, ref),
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('添加文件夹'),
          ),
          const SizedBox(height: 28),
          Text('排除文件夹', style: textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            '勾选后，扫描时会跳过整个目录（含子目录）。',
            style: textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),
          if (folders.isEmpty)
            Card(
              child: ListTile(
                leading: const Icon(Icons.folder_off_outlined),
                title: const Text('还没有扫描到文件夹'),
              ),
            )
          else
            Card(
              child: Column(
                children: [
                  for (var i = 0; i < folders.length; i++) ...[
                    if (i > 0) const Divider(height: 1, indent: 56),
                    CheckboxListTile(
                      value: excluded.contains(folders[i].path),
                      title: Text(
                        folders[i].name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '${folders[i].songCount} 首',
                        style: textTheme.bodySmall,
                      ),
                      secondary: const Icon(Icons.folder_rounded),
                      onChanged: (value) => _toggleExclude(
                        context,
                        ref,
                        folders[i].path,
                        value ?? false,
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  String _folderName(String uri) {
    String decoded;
    try {
      decoded = Uri.decodeFull(uri);
    } catch (_) {
      return uri;
    }
    final segments = decoded.split(RegExp(r'[/:]'));
    for (var i = segments.length - 1; i >= 0; i--) {
      if (segments[i].trim().isNotEmpty) return segments[i];
    }
    return uri;
  }

  Future<void> _addCustomFolder(BuildContext context, WidgetRef ref) async {
    final api = ref.read(mediaStoreProvider);
    final uri = await api.pickFolder();
    if (uri == null || uri.isEmpty) return;
    final settings = ref.read(settingsProvider).value ?? const AppSettings();
    final folders = List<String>.from(settings.customFolders);
    if (folders.contains(uri)) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('这个文件夹已经添加过了')));
      }
      return;
    }
    folders.add(uri);
    await ref
        .read(settingsProvider.notifier)
        .mutate((current) => current.copyWith(customFolders: folders));
    if (context.mounted) {
      await ref.read(scanProvider.notifier).scan(full: true);
    }
  }

  Future<void> _removeCustomFolder(
    BuildContext context,
    WidgetRef ref,
    String uri,
  ) async {
    final settings = ref.read(settingsProvider).value ?? const AppSettings();
    final folders = List<String>.from(settings.customFolders)..remove(uri);
    await ref
        .read(settingsProvider.notifier)
        .mutate((current) => current.copyWith(customFolders: folders));
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('已移除自定义文件夹，重新扫描后生效')));
    }
  }

  void _toggleExclude(
    BuildContext context,
    WidgetRef ref,
    String path,
    bool excluded,
  ) {
    final settings = ref.read(settingsProvider).value ?? const AppSettings();
    final list = List<String>.from(settings.excludedFolders);
    if (excluded) {
      if (!list.contains(path)) list.add(path);
    } else {
      list.remove(path);
    }
    ref
        .read(settingsProvider.notifier)
        .mutate((current) => current.copyWith(excludedFolders: list));
  }
}

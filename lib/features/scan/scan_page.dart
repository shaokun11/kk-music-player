import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kk_music/app/theme.dart';
import 'package:kk_music/core/providers.dart';
import 'package:kk_music/core/settings/settings.dart';
import 'package:kk_music/features/scan/scan_controller.dart';

class ScanPage extends ConsumerWidget {
  const ScanPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scan = ref.watch(scanProvider);
    final settings = ref.watch(settingsProvider).value ?? const AppSettings();
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('扫描音乐')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.page,
          8,
          AppSpacing.page,
          32,
        ),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.manage_search_rounded,
                      color: scheme.onPrimaryContainer,
                    ),
                    const SizedBox(width: 10),
                    Text(
                      scan.isScanning ? '正在扫描' : '曲库状态',
                      style: textTheme.titleMedium?.copyWith(
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (scan.isScanning) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      minHeight: 6,
                      backgroundColor: scheme.onPrimaryContainer.withValues(
                        alpha: 0.15,
                      ),
                      valueColor: AlwaysStoppedAnimation<Color>(
                        scheme.onPrimaryContainer,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '已发现 ${scan.discovered} 首',
                    style: textTheme.bodySmall?.copyWith(
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                ] else ...[
                  Text(
                    scan.lastScanAt == null
                        ? '还没有扫描过'
                        : '上次扫描：${_formatTime(scan.lastScanAt!)}',
                    style: textTheme.bodySmall?.copyWith(
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '已入库 ${scan.saved} 首 · 已跳过 ${scan.skipped} 首',
                    style: textTheme.bodySmall?.copyWith(
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                ],
                if (scan.error != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    scan.error!,
                    style: textTheme.bodySmall?.copyWith(color: scheme.error),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: scan.isScanning
                ? null
                : () => ref.read(scanProvider.notifier).scan(full: true),
            icon: const Icon(Icons.refresh_rounded, size: 20),
            label: const Text('立即全量扫描'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: scan.isScanning
                ? null
                : () => ref.read(scanProvider.notifier).scan(),
            icon: const Icon(Icons.update_rounded, size: 20),
            label: const Text('仅扫描新增歌曲'),
          ),
          const SizedBox(height: 24),
          Text('过滤规则', style: textTheme.titleMedium),
          const SizedBox(height: 4),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.timer_outlined),
                  title: const Text('最短时长'),
                  subtitle: const Text('过滤铃声、语音片段'),
                  trailing: Text(
                    '${settings.minDurationSeconds} 秒',
                    style: textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  onTap: () => _pickMinDuration(context, ref, settings),
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  leading: const Icon(Icons.folder_off_outlined),
                  title: const Text('排除文件夹'),
                  subtitle: const Text('扫描时跳过的目录'),
                  trailing: Text(
                    '${settings.excludedFolders.length} 个',
                    style: textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  onTap: () => context.push('/folders'),
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  leading: const Icon(Icons.create_new_folder_outlined),
                  title: const Text('自定义文件夹'),
                  subtitle: const Text('添加系统媒体库之外的目录'),
                  trailing: Text(
                    '${settings.customFolders.length} 个',
                    style: textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  onTap: () => context.push('/folders'),
                ),
                const Divider(height: 1, indent: 56),
                SwitchListTile(
                  secondary: const Icon(Icons.auto_mode_rounded),
                  title: const Text('启动时自动扫描'),
                  value: settings.autoScanOnStart,
                  onChanged: (value) => ref
                      .read(settingsProvider.notifier)
                      .mutate(
                        (current) => current.copyWith(autoScanOnStart: value),
                      ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _formatTime(DateTime time) {
    final now = DateTime.now();
    final diff = now.difference(time);
    if (diff.inMinutes < 1) return '刚刚';
    if (diff.inHours < 1) return '${diff.inMinutes} 分钟前';
    if (diff.inDays < 1) return '${diff.inHours} 小时前';
    return '${time.year}-${time.month.toString().padLeft(2, '0')}-${time.day.toString().padLeft(2, '0')}';
  }

  Future<void> _pickMinDuration(
    BuildContext context,
    WidgetRef ref,
    AppSettings settings,
  ) {
    const options = [30, 60, 120, 300];
    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '最短时长',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ),
            for (final option in options)
              ListTile(
                title: Text('$option 秒'),
                trailing: settings.minDurationSeconds == option
                    ? Icon(
                        Icons.check_rounded,
                        color: Theme.of(context).colorScheme.primary,
                      )
                    : null,
                onTap: () {
                  ref
                      .read(settingsProvider.notifier)
                      .mutate(
                        (current) =>
                            current.copyWith(minDurationSeconds: option),
                      );
                  Navigator.of(sheetContext).pop();
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

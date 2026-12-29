import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:kk_music/app/theme.dart';
import 'package:kk_music/core/providers.dart';
import 'package:kk_music/core/settings/settings.dart';
import 'package:kk_music/features/settings/theme_picker.dart';
import 'package:kk_music/features/scan/scan_controller.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  static void open(BuildContext context) => context.go('/settings');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider).value ?? const AppSettings();
    final scan = ref.watch(scanProvider);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('设置')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.page,
          8,
          AppSpacing.page,
          32,
        ),
        children: [
          Text('音乐库', style: textTheme.titleMedium),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  secondary: const Icon(Icons.auto_mode_rounded),
                  title: const Text('启动时自动扫描'),
                  subtitle: const Text('增量扫描新增歌曲'),
                  value: settings.autoScanOnStart,
                  onChanged: (value) => ref
                      .read(settingsProvider.notifier)
                      .mutate(
                        (current) => current.copyWith(autoScanOnStart: value),
                      ),
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  leading: const Icon(Icons.timer_outlined),
                  title: const Text('最短时长'),
                  trailing: Text('${settings.minDurationSeconds} 秒'),
                  onTap: () => context.push('/scan'),
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  leading: const Icon(Icons.folder_off_outlined),
                  title: const Text('排除文件夹'),
                  trailing: Text('${settings.excludedFolders.length} 个'),
                  onTap: () => context.push('/folders'),
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  leading: const Icon(Icons.create_new_folder_outlined),
                  title: const Text('自定义文件夹'),
                  trailing: Text('${settings.customFolders.length} 个'),
                  onTap: () => context.push('/folders'),
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  leading: const Icon(Icons.add_circle_outline_rounded),
                  title: const Text('手动添加音乐'),
                  subtitle: const Text('不受时长与排除规则限制'),
                  trailing: Text('${settings.manualFolders.length} 个文件夹'),
                  onTap: () => context.push('/folders'),
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  leading: const Icon(Icons.visibility_off_outlined),
                  title: const Text('已移除的歌曲'),
                  trailing: Text(
                    '${ref.watch(hiddenSongsProvider).asData?.value.length ?? 0} 首',
                  ),
                  onTap: () => context.push('/hidden'),
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  leading: const Icon(Icons.manage_search_rounded),
                  title: const Text('扫描与过滤规则'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push('/scan'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Text('播放', style: textTheme.titleMedium),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  secondary: const Icon(Icons.headphones_rounded),
                  title: const Text('拔出耳机时暂停'),
                  subtitle: const Text('避免外放打扰'),
                  value: settings.pauseOnHeadsetDisconnect,
                  onChanged: (value) => ref
                      .read(settingsProvider.notifier)
                      .mutate(
                        (current) =>
                            current.copyWith(pauseOnHeadsetDisconnect: value),
                      ),
                ),
                ListTile(
                  leading: const Icon(Icons.graphic_eq_rounded),
                  title: const Text('正在扫描'),
                  subtitle: Text(scan.isScanning ? '进行中…' : '空闲'),
                  trailing: scan.isScanning
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : null,
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Text('歌词', style: textTheme.titleMedium),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  secondary: const Icon(Icons.cloud_download_rounded),
                  title: const Text('在线歌词'),
                  subtitle: const Text('本地没有歌词时从 LRCLIB 获取'),
                  value: settings.onlineLyrics,
                  onChanged: (value) => ref
                      .read(settingsProvider.notifier)
                      .mutate(
                        (current) => current.copyWith(onlineLyrics: value),
                      ),
                ),
                const Divider(height: 1, indent: 56),
                SwitchListTile(
                  secondary: const Icon(Icons.translate_rounded),
                  title: const Text('显示译文'),
                  subtitle: const Text('双语歌词时显示翻译行'),
                  value: settings.showTranslation,
                  onChanged: (value) => ref
                      .read(settingsProvider.notifier)
                      .mutate(
                        (current) => current.copyWith(showTranslation: value),
                      ),
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  leading: const Icon(Icons.format_size_rounded),
                  title: const Text('歌词字号'),
                  subtitle: Slider(
                    value: settings.lyricFontScale,
                    min: 0.85,
                    max: 1.35,
                    divisions: 10,
                    label: '${(settings.lyricFontScale * 100).round()}%',
                    onChanged: (value) => ref
                        .read(settingsProvider.notifier)
                        .mutate(
                          (current) => current.copyWith(lyricFontScale: value),
                        ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Text('外观', style: textTheme.titleMedium),
          const SizedBox(height: 8),
          Card(
            child: ListTile(
              leading: const Icon(Icons.palette_outlined),
              title: const Text('外观'),
              trailing: Text(
                '${paletteSpec(settings.palette).label} · ${themeModeLabel(settings.themeMode)}',
              ),
              onTap: () => openThemePicker(context, ref),
            ),
          ),
          const SizedBox(height: 24),
          Text('关于', style: textTheme.titleMedium),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                const ListTile(
                  leading: Icon(Icons.music_note_rounded),
                  title: Text('kk音乐盒'),
                  subtitle: Text('本地优先 · 清新简约的音乐播放器'),
                ),
                const Divider(height: 1, indent: 56),
                Consumer(
                  builder: (context, ref, _) {
                    final info = ref.watch(appVersionProvider).asData?.value;
                    final text = info == null || info.version.isEmpty
                        ? '0.2.2'
                        : '${info.version} (${info.build})';
                    return ListTile(
                      leading: const Icon(Icons.info_outline_rounded),
                      title: const Text('版本'),
                      trailing: Text(
                        text,
                        style: textTheme.labelLarge?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

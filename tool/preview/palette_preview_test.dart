// 开发用：渲染各配色的浅色/深色预览图，便于肉眼比较。
// 运行：flutter test tool/preview/palette_preview_test.dart --update-goldens
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kk_music/app/theme.dart';
import 'package:kk_music/core/settings/settings.dart';

Widget _screen(AppPalette palette, Brightness brightness) {
  final theme = buildTheme(brightness, palette: palette);
  final scheme = theme.colorScheme;
  return Theme(
    data: theme,
    child: Builder(
      builder: (context) {
        final text = Theme.of(context).textTheme;
        return Scaffold(
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('kk音乐盒', style: text.headlineMedium),
                  const SizedBox(height: 16),
                  Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: scheme.primaryContainer,
                        child: Icon(
                          Icons.music_note_rounded,
                          color: scheme.onPrimaryContainer,
                        ),
                      ),
                      title: Text('歌曲标题', style: text.bodyLarge),
                      subtitle: Text('歌手 · 专辑', style: text.bodySmall),
                      trailing: Icon(Icons.more_horiz, color: scheme.onSurfaceVariant),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      FilledButton(onPressed: () {}, child: const Text('播放全部')),
                      const SizedBox(width: 8),
                      FilledButton.tonal(onPressed: () {}, child: const Text('随机播放')),
                      const SizedBox(width: 8),
                      OutlinedButton(onPressed: () {}, child: const Text('歌单')),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    children: [
                      Chip(label: Text('收藏', style: text.labelMedium)),
                      Chip(
                        label: Text('最近播放', style: text.labelMedium),
                        backgroundColor: scheme.primaryContainer,
                        labelStyle: text.labelMedium?.copyWith(
                          color: scheme.onPrimaryContainer,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Slider(value: 0.4, onChanged: (_) {}),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('在线歌词', style: text.bodyLarge),
                    value: true,
                    onChanged: (_) {},
                  ),
                  const Spacer(),
                  Container(
                    height: 64,
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        const SizedBox(width: 12),
                        Container(width: 44, height: 44, color: scheme.primary),
                        const SizedBox(width: 12),
                        Text('正在播放', style: text.bodyMedium),
                        const Spacer(),
                        Icon(Icons.play_arrow_rounded, color: scheme.primary),
                        const SizedBox(width: 16),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}

void main() {
  for (final palette in AppPalette.values) {
    testWidgets('preview ${palette.name}', (tester) async {
      tester.view.physicalSize = const Size(800, 860);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Row(
            children: [
              Expanded(child: _screen(palette, Brightness.light)),
              Expanded(child: _screen(palette, Brightness.dark)),
            ],
          ),
        ),
      );
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/${palette.name}.png'),
      );
    });
  }
}

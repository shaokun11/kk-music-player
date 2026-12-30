import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kk_music/core/audio/player_controller.dart';
import 'package:kk_music/core/db/database.dart';
import 'package:kk_music/core/widgets/artwork.dart';

class QueueSheet extends ConsumerWidget {
  const QueueSheet({super.key});

  static Future<void> show(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const QueueSheet(),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final player = ref.watch(playerProvider);
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (context, controller) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '播放队列 · ${player.queue.length} 首',
                    style: textTheme.titleMedium,
                  ),
                ),
                if (player.queue.isNotEmpty)
                  TextButton(
                    onPressed: () =>
                        ref.read(playerProvider.notifier).clearQueue(),
                    child: const Text('清空'),
                  ),
              ],
            ),
          ),
          if (player.queue.isEmpty)
            Expanded(
              child: Center(
                child: Text(
                  '队列是空的',
                  style: textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            )
          else
            Expanded(
              // 滑动时显示滚动条，停止后自动淡出
              child: Scrollbar(
                controller: controller,
                thickness: 4,
                radius: const Radius.circular(2),
                child: ListView.builder(
                  controller: controller,
                  padding: const EdgeInsets.only(bottom: 24),
                  // 按实际播放顺序展示（随机时以当前曲目为起点），操作仍使用源索引
                  itemCount: player.displayOrder.length,
                  itemBuilder: (context, position) {
                    final index = player.displayOrder[position];
                    final song = player.queue[index];
                    final active = index == player.index;
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 2,
                      ),
                      leading: InlineArtwork(
                        artworkKey: song.albumId,
                        uri: song.uri,
                        size: 42,
                      ),
                      title: Text(
                        song.displayTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodyMedium?.copyWith(
                          fontWeight: active
                              ? FontWeight.w700
                              : FontWeight.w400,
                          color: active ? scheme.primary : scheme.onSurface,
                        ),
                      ),
                      subtitle: Text(
                        song.displayArtist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: IconButton(
                        icon: const Icon(
                          Icons.remove_circle_outline_rounded,
                          size: 20,
                        ),
                        onPressed: () =>
                            ref.read(playerProvider.notifier).removeAt(index),
                      ),
                      onTap: () =>
                          ref.read(playerProvider.notifier).jumpTo(index),
                    );
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }
}

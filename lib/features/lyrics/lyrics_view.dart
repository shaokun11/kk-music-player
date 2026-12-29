import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kk_music/core/audio/player_controller.dart';
import 'package:kk_music/core/lyrics/lrc_parser.dart';

class LyricsView extends ConsumerStatefulWidget {
  final ParsedLyrics lyrics;
  final double fontScale;
  final bool showTranslation;

  const LyricsView({
    super.key,
    required this.lyrics,
    required this.fontScale,
    required this.showTranslation,
  });

  @override
  ConsumerState<LyricsView> createState() => _LyricsViewState();
}

class _LyricsViewState extends ConsumerState<LyricsView> {
  final ScrollController _controller = ScrollController();
  static const double _itemExtent = 76;
  int _currentIndex = -1;

  @override
  void didUpdateWidget(covariant LyricsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.lyrics, widget.lyrics)) {
      _currentIndex = -1;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _scrollTo(int index) {
    if (!_controller.hasClients) return;
    final position = _controller.position;
    final viewport = position.viewportDimension;
    final target = (index * _itemExtent - (viewport - _itemExtent) / 2)
        .clamp(0.0, position.maxScrollExtent)
        .toDouble();
    _controller.animateTo(
      target,
      duration: const Duration(milliseconds: 360),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Consumer(
      builder: (context, ref, _) {
        final player = ref.watch(playerProvider);
        final index = widget.lyrics.indexAt(player.position);

        if (widget.lyrics.isSynced && index != _currentIndex) {
          _currentIndex = index;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _scrollTo(index);
          });
        }

        if (!widget.lyrics.isSynced) {
          return SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 40),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                for (final line in widget.lyrics.lines)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Text(
                      line.text,
                      textAlign: TextAlign.center,
                      style: textTheme.bodyLarge?.copyWith(
                        fontSize: 17 * widget.fontScale,
                        height: 1.6,
                        color: scheme.onSurface.withValues(alpha: 0.85),
                      ),
                    ),
                  ),
              ],
            ),
          );
        }

        return ListView.builder(
          controller: _controller,
          padding: const EdgeInsets.symmetric(vertical: 120),
          itemCount: widget.lyrics.lines.length,
          itemExtent: _itemExtent,
          itemBuilder: (context, i) {
            final line = widget.lyrics.lines[i];
            final active = i == index;
            final textColor = active
                ? scheme.onSurface
                : scheme.onSurface.withValues(alpha: 0.38);
            final translation = widget.showTranslation
                ? line.translation
                : null;

            return InkWell(
              onTap: () => ref.read(playerProvider.notifier).seek(line.time),
              child: SizedBox(
                height: _itemExtent,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      line.text,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: (active ? 19 : 16.5) * widget.fontScale,
                        height: 1.3,
                        fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                        color: textColor,
                      ),
                    ),
                    if (translation != null &&
                        translation.trim().isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        translation,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12.5 * widget.fontScale,
                          color: scheme.onSurface.withValues(
                            alpha: active ? 0.6 : 0.3,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

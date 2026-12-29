import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kk_music/app/theme.dart';
import 'package:palette_generator/palette_generator.dart';
import 'package:kk_music/core/providers.dart';

class ArtworkView extends ConsumerWidget {
  final String artworkKey;
  final String uri;
  final double size;
  final double radius;
  final double? iconSize;

  const ArtworkView({
    super.key,
    required this.artworkKey,
    required this.uri,
    this.size = 48,
    this.radius = 12,
    this.iconSize,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final bytes = ref
        .watch(artworkProvider((artworkKey, uri)))
        .asData
        ?.value;

    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: size,
        height: size,
        child: bytes == null || bytes.isEmpty
            ? _ArtworkPlaceholder(
                iconSize: iconSize ?? size * 0.42,
                scheme: scheme,
              )
            : Image.memory(
                bytes,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                cacheWidth: size.isFinite ? (size * 2.5).round() : null,
                errorBuilder: (_, _, _) => _ArtworkPlaceholder(
                  iconSize: iconSize ?? size * 0.42,
                  scheme: scheme,
                ),
              ),
      ),
    );
  }
}

class _ArtworkPlaceholder extends StatelessWidget {
  final double iconSize;
  final ColorScheme scheme;

  const _ArtworkPlaceholder({required this.iconSize, required this.scheme});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            scheme.primaryContainer,
            scheme.secondaryContainer,
          ],
        ),
      ),
      child: Center(
        child: Icon(
          Icons.music_note_rounded,
          size: iconSize,
          color: scheme.onPrimaryContainer.withValues(alpha: 0.7),
        ),
      ),
    );
  }
}

/// 从封面取色，生成柔和的顶部渐变背景。
class ArtworkBackdrop extends ConsumerStatefulWidget {
  final String artworkKey;
  final String uri;
  final Widget child;

  const ArtworkBackdrop({
    super.key,
    required this.artworkKey,
    required this.uri,
    required this.child,
  });

  @override
  ConsumerState<ArtworkBackdrop> createState() => _ArtworkBackdropState();
}

class _ArtworkBackdropState extends ConsumerState<ArtworkBackdrop> {
  Color? _tint;
  String? _tintFor;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bytes = ref
        .watch(artworkProvider((widget.artworkKey, widget.uri)))
        .asData
        ?.value;
    if (bytes != null && bytes.isNotEmpty && _tintFor != widget.artworkKey) {
      _tintFor = widget.artworkKey;
      _extract(bytes);
    }
    final tint = _tint ?? scheme.primary;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 600),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            tint.withValues(alpha: 0.45),
            scheme.surface,
          ],
          stops: const [0.0, 0.9],
        ),
      ),
      child: widget.child,
    );
  }

  Future<void> _extract(Uint8List bytes) async {
    try {
      final palette = await PaletteGenerator.fromImageProvider(
        MemoryImage(bytes),
        size: const Size(56, 56),
        maximumColorCount: 8,
      );
      if (!mounted) return;
      final color = palette.dominantColor?.color ?? palette.vibrantColor?.color;
      if (color != null) setState(() => _tint = color);
    } catch (_) {
      // ignore: 取色失败时使用主题色
    }
  }
}

/// 列表顶部的小封面
class InlineArtwork extends StatelessWidget {
  final String artworkKey;
  final String uri;
  final double size;

  const InlineArtwork({
    super.key,
    required this.artworkKey,
    required this.uri,
    this.size = 48,
  });

  @override
  Widget build(BuildContext context) {
    return ArtworkView(
      artworkKey: artworkKey,
      uri: uri,
      size: size,
      radius: AppRadius.artwork * 0.6,
    );
  }
}
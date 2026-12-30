import 'dart:math' as math;
import 'dart:ui' show FontFeature, ImageFilter;

import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:kk_music/core/widgets/app_toast.dart';
import 'package:kk_music/core/audio/player_controller.dart';
import 'package:kk_music/core/db/database.dart';
import 'package:kk_music/core/lyrics/lrc_repository.dart';
import 'package:kk_music/core/providers.dart';
import 'package:kk_music/core/settings/settings.dart';
import 'package:kk_music/core/utils/format.dart';
import 'package:kk_music/core/widgets/artwork.dart';
import 'package:kk_music/features/lyrics/lyric_tools.dart';
import 'package:kk_music/features/lyrics/lyrics_view.dart';
import 'package:kk_music/features/lyrics/particle_field.dart';
import 'package:kk_music/features/player/queue_sheet.dart';

class PlayerPage extends ConsumerStatefulWidget {
  const PlayerPage({super.key});

  @override
  ConsumerState<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends ConsumerState<PlayerPage> {
  final PageController _pages = PageController();
  int _page = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final player = ref.watch(playerProvider);
    final current = player.current;

    // 收起按钮、返回键、系统返回手势都会经过这里：通知歌曲列表定位到当前曲目
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) ref.read(playerPageDismissProvider.notifier).dismiss();
      },
      child: current == null
          ? const Scaffold(body: Center(child: Text('还没有播放的歌曲')))
          : Scaffold(
              body: _PlayerBackdrop(
                artworkKey: current.albumId,
                uri: current.uri,
                child: SafeArea(
                  bottom: false,
                  child: Column(
                    children: [
                      _TopBar(song: current),
                      Expanded(
                        child: PageView(
                          controller: _pages,
                          onPageChanged: (index) =>
                              setState(() => _page = index),
                          children: [
                            _VinylPane(
                              song: current,
                              playing: player.isPlaying,
                            ),
                            _LyricsPane(song: current),
                          ],
                        ),
                      ),
                      const SizedBox(height: 4),
                      _PageDots(page: _page),
                      const SizedBox(height: 4),
                      _Controls(player: player),
                      SizedBox(
                        height: MediaQuery.paddingOf(context).bottom + 8,
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}

/// 全屏背景：封面高斯模糊 + 渐变遮罩；无封面时退回配色渐变。
class _PlayerBackdrop extends ConsumerWidget {
  final String artworkKey;
  final String uri;
  final Widget child;

  const _PlayerBackdrop({
    required this.artworkKey,
    required this.uri,
    required this.child,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final bytes = ref.watch(artworkProvider((artworkKey, uri))).asData?.value;
    final dark = scheme.brightness == Brightness.dark;
    final scrim = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: dark
          ? [
              Colors.black.withValues(alpha: 0.40),
              Colors.black.withValues(alpha: 0.60),
              scheme.surface.withValues(alpha: 0.94),
            ]
          : [
              scheme.surface.withValues(alpha: 0.06),
              scheme.surface.withValues(alpha: 0.38),
              scheme.surface.withValues(alpha: 0.86),
            ],
      stops: const [0.0, 0.45, 1.0],
    );

    final Widget background;
    if (bytes != null && bytes.isNotEmpty) {
      background = ImageFiltered(
        imageFilter: ImageFilter.blur(sigmaX: 36, sigmaY: 36),
        child: Image.memory(
          bytes,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          cacheWidth: 240,
          width: MediaQuery.sizeOf(context).width * 1.2,
          height: MediaQuery.sizeOf(context).height * 1.2,
        ),
      );
    } else {
      background = DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              scheme.primary.withValues(alpha: 0.55),
              scheme.secondaryContainer.withValues(alpha: 0.6),
              scheme.surface,
            ],
          ),
        ),
      );
    }

    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 700),
            child: KeyedSubtree(
              key: ValueKey(bytes == null ? 'none' : artworkKey),
              child: background,
            ),
          ),
          DecoratedBox(decoration: BoxDecoration(gradient: scrim)),
          child,
        ],
      ),
    );
  }
}

class _TopBar extends ConsumerWidget {
  final Song song;

  const _TopBar({required this.song});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          IconButton(
            tooltip: '收起',
            icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 28),
            onPressed: () => Navigator.of(context).pop(),
          ),
          Expanded(
            child: Column(
              children: [
                Text(
                  '正在播放',
                  style: textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  song.displayAlbum,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: '播放队列',
            icon: const Icon(Icons.queue_music_rounded),
            onPressed: () => QueueSheet.show(context),
          ),
        ],
      ),
    );
  }
}

/// 黑胶页：唱片 + 唱臂 + 频谱 + 标题。
class _VinylPane extends StatelessWidget {
  final Song song;
  final bool playing;

  const _VinylPane({required this.song, required this.playing});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final disc = (constraints.maxWidth * 0.70).clamp(180.0, 320.0);
        final armLength = disc * 0.56;
        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight - 16),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(
                  width: disc * 1.55,
                  height: disc * 1.4,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned(
                        left: (disc * 1.55 - disc * 1.3) / 2,
                        top: (disc * 1.4 - disc * 1.3) / 2 + disc * 0.1,
                        child: _PulseGlow(
                          playing: playing,
                          color: scheme.primary,
                          size: disc * 1.3,
                        ),
                      ),
                      Positioned(
                        left: (disc * 1.55 - disc) / 2,
                        top: (disc * 1.4 - disc) / 2 + disc * 0.1,
                        child: GestureDetector(
                          onTap: () =>
                              ProviderScope.containerOf(context)
                                  .read(playerProvider.notifier)
                                  .togglePlay(),
                          child: AnimatedScale(
                            scale: playing ? 1 : 0.93,
                            duration: const Duration(milliseconds: 320),
                            curve: Curves.easeOutCubic,
                            child: SizedBox(
                              width: disc,
                              height: disc,
                              child: _VinylDisc(
                                playing: playing,
                                artworkKey: song.albumId,
                                uri: song.uri,
                                songPath: song.path,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        top: 0,
                        right: 0,
                        child: _ToneArm(playing: playing, length: armLength),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                SizedBox(
                  width: disc * 0.9,
                  height: 38,
                  child: _Visualizer(playing: playing, color: scheme.primary),
                ),
                const SizedBox(height: 14),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 320),
                  switchInCurve: Curves.easeOutCubic,
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0, 0.25),
                        end: Offset.zero,
                      ).animate(animation),
                      child: child,
                    ),
                  ),
                  child: _MarqueeText(
                    key: ValueKey(song.path),
                    text: song.displayTitle,
                    style: textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  [song.displayArtist, song.displayAlbum].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// 唱片本体：播放时匀速旋转，暂停时带阻尼缓缓停住。
class _VinylDisc extends StatefulWidget {
  final bool playing;
  final String artworkKey;
  final String uri;
  final String songPath;

  const _VinylDisc({
    required this.playing,
    required this.artworkKey,
    required this.uri,
    required this.songPath,
  });

  @override
  State<_VinylDisc> createState() => _VinylDiscState();
}

class _VinylDiscState extends State<_VinylDisc>
    with SingleTickerProviderStateMixin {
  static final double _omega = 2 * math.pi / 16; // 约 16 秒一圈
  late final Ticker _ticker = createTicker(_tick);
  Duration? _last;
  double _angle = 0;
  double _speed = 0;

  @override
  void initState() {
    super.initState();
    if (widget.playing) _ticker.start();
  }

  @override
  void didUpdateWidget(covariant _VinylDisc oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.songPath != oldWidget.songPath) {
      // 换歌：唱片回到起始角度重新起转
      _angle = 0;
      _speed = 0;
      _last = null;
    }
    if (widget.playing && !_ticker.isActive) _ticker.start();
  }

  void _tick(Duration elapsed) {
    final last = _last ?? elapsed;
    final dt = ((elapsed - last).inMicroseconds / 1e6).clamp(0.0, 0.1);
    _last = elapsed;
    final target = widget.playing ? _omega : 0.0;
    final k = widget.playing ? 3.0 : 1.4;
    _speed += (target - _speed) * math.min(1.0, dt * k);
    _angle += _speed * dt;
    if (!widget.playing && _speed < 0.002) {
      _speed = 0;
      _ticker.stop();
      _last = null;
    }
    setState(() {});
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final d = constraints.maxWidth;
        final label = d * 0.66;
        return Stack(
          alignment: Alignment.center,
          children: [
            // 唱片与中心标签同层旋转
            Transform.rotate(
              angle: _angle,
              child: SizedBox(
                width: d,
                height: d,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CustomPaint(size: Size.square(d), painter: _VinylPainter()),
                    ClipOval(
                      child: SizedBox(
                        width: label,
                        height: label,
                        child: ArtworkView(
                          artworkKey: widget.artworkKey,
                          uri: widget.uri,
                          size: label,
                          radius: label / 2,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // 光影与中心孔不随唱片旋转
            CustomPaint(size: Size.square(d), painter: _VinylSheenPainter()),
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: const Color(0xFF0B0B0C),
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.35),
                  width: 1,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _VinylPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    // 盘体
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          colors: const [Color(0xFF1E1E21), Color(0xFF0B0B0D)],
          stops: const [0.25, 1.0],
        ).createShader(rect),
    );

    // 细密的纹路
    final groove = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    const grooves = 26;
    for (var i = 0; i < grooves; i++) {
      final t = i / (grooves - 1);
      groove.color = Colors.white.withValues(alpha: i.isEven ? 0.035 : 0.08);
      canvas.drawCircle(center, radius * (0.36 + t * 0.61), groove);
    }

    // 边缘暗角，增加立体感
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = RadialGradient(
          colors: const [
            Color(0x00000000),
            Color(0x00000000),
            Color(0x66000000),
          ],
          stops: const [0.0, 0.86, 1.0],
        ).createShader(rect),
    );

    // 标签外圈
    canvas.drawCircle(
      center,
      radius * 0.34,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = Colors.white.withValues(alpha: 0.14),
    );
    canvas.drawCircle(
      center,
      radius - 0.6,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = Colors.white.withValues(alpha: 0.12),
    );
  }

  @override
  bool shouldRepaint(covariant _VinylPainter oldDelegate) => false;
}

/// 静止的高光：模拟灯光打在唱片上的反光，不随唱片旋转。
class _VinylSheenPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    // even-odd 规则：外圆挖去内圆，得到唱片纹路区域的圆环
    final annulus = Path()
      ..fillType = PathFillType.evenOdd
      ..addOval(Rect.fromCircle(center: center, radius: radius - 1))
      ..addOval(Rect.fromCircle(center: center, radius: radius * 0.36));
    canvas.save();
    canvas.clipPath(annulus);
    canvas.drawRect(
      Rect.fromCircle(center: center, radius: radius),
      Paint()
        ..shader = SweepGradient(
          startAngle: -math.pi / 2,
          endAngle: 3 * math.pi / 2,
          colors: [
            Colors.white.withValues(alpha: 0.0),
            Colors.white.withValues(alpha: 0.085),
            Colors.white.withValues(alpha: 0.0),
            Colors.white.withValues(alpha: 0.0),
            Colors.white.withValues(alpha: 0.045),
            Colors.white.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 0.12, 0.3, 0.52, 0.62, 0.8],
          transform: const GradientRotation(-0.9),
        ).createShader(Rect.fromCircle(center: center, radius: radius)),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _VinylSheenPainter oldDelegate) => false;
}

/// 唱片背后的呼吸光晕。
class _PulseGlow extends StatefulWidget {
  final bool playing;
  final Color color;
  final double size;

  const _PulseGlow({
    required this.playing,
    required this.color,
    required this.size,
  });

  @override
  State<_PulseGlow> createState() => _PulseGlowState();
}

class _PulseGlowState extends State<_PulseGlow>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );

  @override
  void initState() {
    super.initState();
    if (widget.playing) _pulse.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant _PulseGlow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.playing && !_pulse.isAnimating) _pulse.repeat(reverse: true);
    if (!widget.playing && _pulse.isAnimating) _pulse.stop();
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: widget.playing ? 1 : 0.4),
      duration: const Duration(milliseconds: 600),
      curve: Curves.easeOutCubic,
      builder: (context, strength, _) => AnimatedBuilder(
        animation: _pulse,
        builder: (context, _) {
          final wave = widget.playing ? _pulse.value : 0.5;
          return Transform.scale(
            scale: 1 + 0.06 * wave * strength,
            child: Container(
              width: widget.size,
              height: widget.size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    widget.color.withValues(alpha: 0.5 * strength),
                    widget.color.withValues(alpha: 0.0),
                  ],
                  stops: const [0.45, 1.0],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// 唱臂：播放时摆到唱片上，暂停时抬起。
class _ToneArm extends StatelessWidget {
  final bool playing;
  final double length;

  const _ToneArm({required this.playing, required this.length});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: playing ? 0.77 : 0.08),
      duration: const Duration(milliseconds: 700),
      curve: Curves.easeOutCubic,
      builder: (context, angle, _) => CustomPaint(
        size: Size(length * 0.95, length * 1.2),
        painter: _ToneArmPainter(angle: angle, length: length),
      ),
    );
  }
}

class _ToneArmPainter extends CustomPainter {
  final double angle;
  final double length;

  const _ToneArmPainter({required this.angle, required this.length});

  @override
  void paint(Canvas canvas, Size size) {
    final l = length;
    final pivot = Offset(l * 0.8, l * 0.2);
    const bodyColor = Color(0xFFE7EAEF);
    const darkColor = Color(0xFF23262B);
    final shadow = Paint()
      ..color = Colors.black.withValues(alpha: 0.28)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);

    canvas.save();
    canvas.translate(pivot.dx, pivot.dy + 3);
    canvas.rotate(angle);

    // 配重
    canvas.drawCircle(
      Offset(0, -l * 0.12),
      l * 0.07,
      Paint()..color = darkColor,
    );
    canvas.drawCircle(
      Offset(-l * 0.018, -l * 0.14),
      l * 0.045,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = Colors.white.withValues(alpha: 0.18),
    );

    // 臂杆
    final arm = Offset(0, l * 0.88);
    canvas.drawLine(Offset(1, -l * 0.12 + 2), arm, shadow);
    canvas.drawLine(
      Offset(0, -l * 0.12),
      arm,
      Paint()
        ..color = bodyColor
        ..strokeWidth = l * 0.028
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawLine(
      Offset(-l * 0.007, -l * 0.1),
      Offset(-l * 0.007, l * 0.86),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.9)
        ..strokeWidth = 1.2,
    );

    // 轴座
    canvas.drawCircle(Offset.zero, l * 0.085, Paint()..color = darkColor);
    canvas.drawCircle(
      Offset.zero,
      l * 0.035,
      Paint()..color = const Color(0xFFB9C0CA),
    );

    // 唱头
    canvas.translate(0, l * 0.9);
    canvas.rotate(-0.35);
    final head = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(0, l * 0.06),
        width: l * 0.11,
        height: l * 0.22,
      ),
      Radius.circular(l * 0.03),
    );
    canvas.drawRRect(head.shift(const Offset(1, 2)), shadow);
    canvas.drawRRect(head, Paint()..color = darkColor);
    canvas.drawRRect(
      head,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Colors.white.withValues(alpha: 0.16),
    );
    canvas.drawCircle(
      Offset(l * 0.02, l * 0.17),
      l * 0.014,
      Paint()..color = const Color(0xFFF2C879),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ToneArmPainter oldDelegate) =>
      oldDelegate.angle != angle || oldDelegate.length != length;
}

/// 频谱条：随节拍起伏的装饰性可视化（非真实 FFT）。
class _Visualizer extends StatefulWidget {
  final bool playing;
  final Color color;

  const _Visualizer({required this.playing, required this.color});

  @override
  State<_Visualizer> createState() => _VisualizerState();
}

class _VisualizerState extends State<_Visualizer>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  Duration? _last;
  double _t = 0;
  double _energy = 0;

  @override
  void initState() {
    super.initState();
    if (widget.playing) _ticker.start();
  }

  @override
  void didUpdateWidget(covariant _Visualizer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.playing && !_ticker.isActive) _ticker.start();
  }

  void _tick(Duration elapsed) {
    final last = _last ?? elapsed;
    final dt = ((elapsed - last).inMicroseconds / 1e6).clamp(0.0, 0.1);
    _last = elapsed;
    _t += dt;
    _energy += ((widget.playing ? 1 : 0) - _energy) * math.min(1.0, dt * 4);
    if (!widget.playing && _energy < 0.01) {
      _energy = 0;
      _ticker.stop();
      _last = null;
    }
    setState(() {});
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        size: Size.infinite,
        painter: _VisualizerPainter(
          t: _t,
          energy: _energy,
          color: widget.color,
        ),
      ),
    );
  }
}

class _VisualizerPainter extends CustomPainter {
  final double t;
  final double energy;
  final Color color;
  static const bars = 28;

  const _VisualizerPainter({
    required this.t,
    required this.energy,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final slot = size.width / bars;
    final barWidth = slot * 0.46;
    final paint = Paint();
    for (var i = 0; i < bars; i++) {
      final x = (i + 0.5) * slot;
      final pos = i / (bars - 1);
      final phase = i * 0.9;
      // 低频侧跟随节拍，高频侧抖动更快
      final beat =
          math.pow(math.max(0.0, math.sin(2 * math.pi * t / 0.6)), 6) *
          (1 - pos);
      final n1 = math.sin(t * 5.1 + phase) * 0.5 + 0.5;
      final n2 = math.sin(t * 8.7 + phase * 1.7) * 0.5 + 0.5;
      final n3 = math.sin(t * 13.3 + phase * 2.3) * 0.5 + 0.5;
      final amp = 0.25 * n1 + 0.45 * n2 + 0.3 * n3;
      final h =
          2 + energy * size.height * (0.12 + 0.55 * amp + 0.45 * beat * amp);
      final radius = Radius.circular(barWidth / 2);
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(x - barWidth / 2, size.height - h, barWidth, h),
          topLeft: radius,
          topRight: radius,
        ),
        paint..color = color.withValues(alpha: 0.35 + 0.6 * amp * energy),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _VisualizerPainter oldDelegate) =>
      oldDelegate.t != t || oldDelegate.energy != energy;
}

/// 超出宽度时自动横向滚动的标题。
class _MarqueeText extends StatefulWidget {
  final String text;
  final TextStyle? style;

  static const double gap = 48;

  const _MarqueeText({super.key, required this.text, this.style});

  @override
  State<_MarqueeText> createState() => _MarqueeTextState();
}

class _MarqueeTextState extends State<_MarqueeText>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(vsync: this);
  String? _configuredFor;

  @override
  void didUpdateWidget(covariant _MarqueeText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) {
      _configuredFor = null;
      _controller.stop();
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: widget.text, style: widget.style),
          maxLines: 1,
          textDirection: TextDirection.ltr,
        )..layout();
        final overflow = painter.width - constraints.maxWidth;
        if (overflow <= 8) {
          return Text(
            widget.text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: widget.style,
          );
        }

        final distance = painter.width + _MarqueeText.gap;
        final duration = Duration(milliseconds: (distance / 36 * 1000).round());
        if (_configuredFor != widget.text) {
          _configuredFor = widget.text;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            _controller
              ..duration = duration
              ..repeat();
          });
        }

        return ClipRect(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final dx = -(_controller.value * distance);
              return Transform.translate(
                offset: Offset(dx, 0),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      widget.text,
                      maxLines: 1,
                      softWrap: false,
                      style: widget.style,
                    ),
                    SizedBox(width: _MarqueeText.gap),
                    Text(
                      widget.text,
                      maxLines: 1,
                      softWrap: false,
                      style: widget.style,
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }
}

enum _LyricAction { refetch, search, edit, unpin, toggleDisable }

/// 歌词页：按单曲偏好显示歌词 / 粒子动画，右上角提供纠错与开关菜单。
class _LyricsPane extends ConsumerWidget {
  final Song song;

  const _LyricsPane({required this.song});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pref = ref.watch(lyricPrefProvider(song.path)).asData?.value;
    final disabled = pref?.disabled ?? false;
    return Stack(
      children: [
        Positioned.fill(
          child: disabled
              ? _DisabledLyricsView(song: song)
              : _LyricsBody(song: song),
        ),
        Positioned(
          top: 4,
          right: 8,
          child: PopupMenuButton<_LyricAction>(
            tooltip: '歌词选项',
            icon: Icon(
              Icons.more_horiz_rounded,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            onSelected: (action) => _handleAction(context, ref, action),
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: _LyricAction.refetch,
                child: ListTile(
                  leading: Icon(Icons.refresh_rounded),
                  title: Text('重新获取歌词'),
                ),
              ),
              const PopupMenuItem(
                value: _LyricAction.search,
                child: ListTile(
                  leading: Icon(Icons.search_rounded),
                  title: Text('歌词不对？搜索纠正'),
                ),
              ),
              const PopupMenuItem(
                value: _LyricAction.edit,
                child: ListTile(
                  leading: Icon(Icons.edit_outlined),
                  title: Text('编辑歌词'),
                ),
              ),
              if (pref?.pinnedLyrics?.trim().isNotEmpty ?? false)
                const PopupMenuItem(
                  value: _LyricAction.unpin,
                  child: ListTile(
                    leading: Icon(Icons.undo_rounded),
                    title: Text('恢复默认歌词'),
                  ),
                ),
              PopupMenuItem(
                value: _LyricAction.toggleDisable,
                child: ListTile(
                  leading: Icon(
                    disabled
                        ? Icons.lyrics_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  title: Text(disabled ? '开启这首歌的歌词' : '不显示这首歌的歌词'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _handleAction(
    BuildContext context,
    WidgetRef ref,
    _LyricAction action,
  ) async {
    final repository = ref.read(lyricsRepositoryProvider);
    switch (action) {
      case _LyricAction.refetch:
        await repository.clearCache(song);
        ref.invalidate(lyricsProvider(song));
        if (context.mounted) {
          showAppToast(context, '已重新获取歌词');
        }
      case _LyricAction.search:
        await showLyricSearchSheet(context, ref, song);
      case _LyricAction.edit:
        await showLyricEditorDialog(context, ref, song);
      case _LyricAction.unpin:
        await repository.unpin(song);
        ref.invalidate(lyricsProvider(song));
      case _LyricAction.toggleDisable:
        final pref = await repository.db.getLyricPref(song.path);
        await repository.setDisabled(song, !(pref?.disabled ?? false));
    }
  }
}

class _LyricsBody extends ConsumerWidget {
  final Song song;

  const _LyricsBody({required this.song});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lyricsAsync = ref.watch(lyricsProvider(song));
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return lyricsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(
        child: Text(
          '歌词加载失败',
          style: textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        ),
      ),
      data: (lyrics) {
        if (lyrics == null || lyrics.isEmpty) {
          return _NoLyricsView(song: song);
        }
        final settings =
            ref.watch(settingsProvider).value ?? const AppSettings();
        return LyricsView(
          lyrics: lyrics,
          fontScale: settings.lyricFontScale,
          showTranslation: settings.showTranslation,
        );
      },
    );
  }
}

/// 对这首歌关闭了歌词：用缓缓上浮的粒子代替歌词。
class _DisabledLyricsView extends StatelessWidget {
  final Song song;

  const _DisabledLyricsView({required this.song});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final dark = scheme.brightness == Brightness.dark;
    return Stack(
      children: [
        Positioned.fill(
          child: ParticleField(
            color: dark
                ? scheme.primary.withValues(alpha: 0.9)
                : scheme.primary,
            accent: dark ? Colors.white70 : scheme.onSurface,
          ),
        ),
        Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.lyrics_outlined,
                size: 40,
                color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
              ),
              const SizedBox(height: 12),
              Text(
                '已关闭这首歌的歌词',
                style: textTheme.titleMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              Consumer(
                builder: (context, ref, _) => FilledButton.tonal(
                  onPressed: () => ref
                      .read(lyricsRepositoryProvider)
                      .setDisabled(song, false),
                  child: const Text('开启歌词'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PageDots extends StatelessWidget {
  final int page;

  const _PageDots({required this.page});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < 2; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: page == i ? 16 : 6,
            height: 6,
            decoration: BoxDecoration(
              color: page == i
                  ? scheme.primary
                  : scheme.onSurfaceVariant.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
      ],
    );
  }
}

class _Controls extends ConsumerStatefulWidget {
  final PlayerState player;

  const _Controls({required this.player});

  @override
  ConsumerState<_Controls> createState() => _ControlsState();
}

class _ControlsState extends ConsumerState<_Controls> {
  double? _dragging;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final player = widget.player;
    final duration = player.duration;
    final progress = _dragging ?? player.progress;
    final position = _dragging == null
        ? player.position
        : Duration(
            milliseconds: (_dragging! * duration.inMilliseconds).round(),
          );

    final timeStyle = textTheme.labelMedium?.copyWith(
      color: scheme.onSurfaceVariant,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(
        children: [
          Row(
            children: [
              Text(formatDuration(position), style: timeStyle),
              Expanded(
                child: Slider(
                  value: progress,
                  onChanged: duration.inMilliseconds <= 0
                      ? null
                      : (value) => setState(() => _dragging = value),
                  onChangeEnd: duration.inMilliseconds <= 0
                      ? null
                      : (value) {
                          ref
                              .read(playerProvider.notifier)
                              .seek(
                                Duration(
                                  milliseconds:
                                      (value * duration.inMilliseconds).round(),
                                ),
                              );
                          setState(() => _dragging = null);
                        },
                ),
              ),
              Text(formatDuration(duration), style: timeStyle),
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                tooltip: '随机播放',
                iconSize: 22,
                color: player.shuffle
                    ? scheme.primary
                    : scheme.onSurfaceVariant,
                icon: Icon(
                  player.shuffle
                      ? Icons.shuffle_on_rounded
                      : Icons.shuffle_rounded,
                ),
                onPressed: () => ref
                    .read(playerProvider.notifier)
                    .setShuffle(!player.shuffle),
              ),
              IconButton(
                tooltip: '上一首',
                iconSize: 34,
                icon: const Icon(Icons.skip_previous_rounded),
                onPressed: () => ref.read(playerProvider.notifier).previous(),
              ),
              _PlayButton(
                playing: player.isPlaying,
                loading: player.isLoading,
                onPressed: () => ref.read(playerProvider.notifier).togglePlay(),
              ),
              IconButton(
                tooltip: '下一首',
                iconSize: 34,
                icon: const Icon(Icons.skip_next_rounded),
                onPressed: () => ref.read(playerProvider.notifier).next(),
              ),
              IconButton(
                tooltip: '循环模式',
                iconSize: 22,
                color: player.repeatMode == RepeatMode.off
                    ? scheme.onSurfaceVariant
                    : scheme.primary,
                icon: Icon(
                  player.repeatMode == RepeatMode.one
                      ? Icons.repeat_one_rounded
                      : Icons.repeat_rounded,
                ),
                onPressed: () {
                  final next = switch (player.repeatMode) {
                    RepeatMode.off => RepeatMode.all,
                    RepeatMode.all => RepeatMode.one,
                    RepeatMode.one => RepeatMode.off,
                  };
                  ref.read(playerProvider.notifier).setRepeatMode(next);
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 播放/暂停：图标平滑形变，播放时带呼吸光晕。
class _PlayButton extends StatefulWidget {
  final bool playing;
  final bool loading;
  final VoidCallback onPressed;

  const _PlayButton({
    required this.playing,
    required this.loading,
    required this.onPressed,
  });

  @override
  State<_PlayButton> createState() => _PlayButtonState();
}

class _PlayButtonState extends State<_PlayButton>
    with TickerProviderStateMixin {
  late final AnimationController _morph = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
    value: widget.playing ? 1 : 0,
  );
  late final AnimationController _breath = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );

  @override
  void initState() {
    super.initState();
    if (widget.playing) _breath.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant _PlayButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.playing != oldWidget.playing) {
      widget.playing ? _morph.forward() : _morph.reverse();
    }
    if (widget.playing && !_breath.isAnimating) _breath.repeat(reverse: true);
    if (!widget.playing && _breath.isAnimating) _breath.stop();
  }

  @override
  void dispose() {
    _morph.dispose();
    _breath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AnimatedBuilder(
      animation: _breath,
      builder: (context, _) {
        final glow = widget.playing ? 0.25 + 0.25 * _breath.value : 0.0;
        return Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: scheme.primary.withValues(alpha: glow),
                blurRadius: 30,
                spreadRadius: 6,
              ),
            ],
          ),
          child: Material(
            color: scheme.primary,
            shape: const CircleBorder(),
            elevation: 0,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: widget.onPressed,
              child: SizedBox(
                width: 72,
                height: 72,
                child: Center(
                  child: widget.loading
                      ? SizedBox(
                          width: 26,
                          height: 26,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.4,
                            valueColor: AlwaysStoppedAnimation<Color>(
                              scheme.onPrimary,
                            ),
                          ),
                        )
                      : AnimatedIcon(
                          icon: AnimatedIcons.play_pause,
                          progress: _morph,
                          size: 36,
                          color: scheme.onPrimary,
                        ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// 暂无歌词：提示 + （在分区存储限制下）一键授权歌曲所在文件夹以读取同名 .lrc。
class _NoLyricsView extends ConsumerStatefulWidget {
  final Song song;

  const _NoLyricsView({required this.song});

  @override
  ConsumerState<_NoLyricsView> createState() => _NoLyricsViewState();
}

class _NoLyricsViewState extends ConsumerState<_NoLyricsView> {
  bool? _offer;
  bool _busy = false;

  String? get _parentDir {
    final path = widget.song.path;
    if (!path.startsWith('/')) return null;
    final cut = path.lastIndexOf('/');
    return cut > 0 ? path.substring(0, cut) : null;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _evaluate());
  }

  Future<void> _evaluate() async {
    final dir = _parentDir;
    if (dir == null) {
      _setOffer(false);
      return;
    }
    final api = ref.read(mediaStoreProvider);
    final accessible = await api.canAccessFolder(dir);
    _setOffer(!accessible);
  }

  void _setOffer(bool value) {
    if (mounted && _offer != value) setState(() => _offer = value);
  }

  Future<void> _authorize() async {
    final dir = _parentDir;
    if (dir == null || _busy) return;
    setState(() => _busy = true);
    try {
      final api = ref.read(mediaStoreProvider);
      final granted = await api.pickFolder(initialPath: dir);
      if (!mounted) return;
      if (granted == null) return;
      showAppToast(context, '已授权，正在重新加载歌词');
      ref.invalidate(lyricsProvider(widget.song));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.lyrics_outlined,
              size: 40,
              color: scheme.onSurfaceVariant.withValues(alpha: 0.6),
            ),
            const SizedBox(height: 12),
            Text(
              '暂无歌词',
              style: textTheme.titleMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _offer == true
                  ? '检测到系统限制了对此目录的访问，授权后即可读取同名 .lrc 文件'
                  : '可把同名 .lrc 文件放在歌曲目录，或在设置中开启在线歌词',
              textAlign: TextAlign.center,
              style: textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant.withValues(alpha: 0.8),
              ),
            ),
            if (_offer == true) ...[
              const SizedBox(height: 16),
              FilledButton.tonalIcon(
                onPressed: _busy ? null : _authorize,
                icon: _busy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.folder_open_rounded, size: 18),
                label: const Text('授权歌词文件夹'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

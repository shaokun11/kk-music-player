import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show Ticker;

/// 缓慢上浮、微微摇曳的粒子场；用于"已关闭歌词"状态。
class ParticleField extends StatefulWidget {
  final Color color;
  final Color accent;
  final int count;

  const ParticleField({
    super.key,
    required this.color,
    required this.accent,
    this.count = 56,
  });

  @override
  State<ParticleField> createState() => _ParticleFieldState();
}

class _Particle {
  double x, y, r, speed, phase, drift, alpha;
  final bool accent;

  _Particle(math.Random random, this.accent)
    : x = random.nextDouble(),
      y = random.nextDouble(),
      r = 0.8 + random.nextDouble() * 1.9,
      speed = 0.015 + random.nextDouble() * 0.04,
      phase = random.nextDouble() * 2 * math.pi,
      drift = 0.01 + random.nextDouble() * 0.03,
      alpha = 0.18 + random.nextDouble() * 0.4;

  void update(double dt, double t, math.Random random) {
    y -= speed * dt;
    x += math.sin(t * 0.8 + phase) * drift * dt;
    if (y < -0.05) {
      y = 1.05;
      x = random.nextDouble();
    }
  }
}

class _ParticleFieldState extends State<ParticleField>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  final math.Random _random = math.Random(7);
  late final List<_Particle> _particles;
  Duration? _last;
  double _t = 0;

  @override
  void initState() {
    super.initState();
    _particles = [
      for (var i = 0; i < widget.count; i++) _Particle(_random, i % 4 == 0),
    ];
    _ticker.start();
  }

  void _tick(Duration elapsed) {
    final last = _last ?? elapsed;
    final dt = ((elapsed - last).inMicroseconds / 1e6).clamp(0.0, 0.1);
    _last = elapsed;
    _t += dt;
    for (final particle in _particles) {
      particle.update(dt, _t, _random);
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
        painter: _ParticlePainter(
          particles: _particles,
          color: widget.color,
          accent: widget.accent,
        ),
      ),
    );
  }
}

class _ParticlePainter extends CustomPainter {
  final List<_Particle> particles;
  final Color color;
  final Color accent;

  const _ParticlePainter({
    required this.particles,
    required this.color,
    required this.accent,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.shortestSide / 360;
    final glow = Paint();
    final core = Paint();
    for (final particle in particles) {
      final cx = particle.x * size.width;
      final cy = particle.y * size.height;
      final radius = particle.r * scale;
      final tint = particle.accent ? accent : color;
      glow.color = tint.withValues(alpha: particle.alpha * 0.18);
      canvas.drawCircle(Offset(cx, cy), radius * 2.6, glow);
      core.color = tint.withValues(alpha: particle.alpha);
      canvas.drawCircle(Offset(cx, cy), radius, core);
    }
  }

  @override
  bool shouldRepaint(covariant _ParticlePainter oldDelegate) => true;
}

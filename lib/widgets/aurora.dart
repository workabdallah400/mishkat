import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../state.dart';
import '../theme.dart';

class AuroraBackground extends StatefulWidget {
  final Widget child;
  final bool animate;
  const AuroraBackground({super.key, required this.child, this.animate = true});

  @override
  State<AuroraBackground> createState() => _AuroraBackgroundState();
}

class _AuroraBackgroundState extends State<AuroraBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 42),
    );
    _sync();
  }

  @override
  void didUpdateWidget(covariant AuroraBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animate != widget.animate) _sync();
  }

  void _sync() {
    final reduceMotion = WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .disableAnimations;
    if (widget.animate && !reduceMotion) {
      _controller.repeat();
    } else {
      _controller.stop();
      _controller.value = 0.32;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final paper =
        context
            .dependOnInheritedWidgetOfExactType<AppScope>()
            ?.notifier
            ?.paperMode ??
        false;
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: paper ? const Color(0xFF17120C) : AppColors.ink),
        RepaintBoundary(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) =>
                CustomPaint(painter: _AuroraPainter(_controller.value)),
          ),
        ),
        IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: RadialGradient(
                center: const Alignment(0, -0.35),
                radius: 1.05,
                colors: [
                  const Color(0x00000000),
                  paper ? const Color(0xCC17120C) : const Color(0xCC05080F),
                ],
                stops: const [0.42, 1.0],
              ),
            ),
          ),
        ),
        widget.child,
      ],
    );
  }
}

class _AuroraPainter extends CustomPainter {
  final double t;
  _AuroraPainter(this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final phase = t * math.pi * 2;

    _orb(
      canvas,
      Offset(
        w * (0.16 + 0.10 * math.sin(phase)),
        h * (0.12 + 0.05 * math.cos(phase * 1.3)),
      ),
      w * 0.78,
      AppColors.emerald,
      0.34,
    );
    _orb(
      canvas,
      Offset(
        w * (0.86 + 0.07 * math.cos(phase * 0.8)),
        h * (0.28 + 0.07 * math.sin(phase * 1.1)),
      ),
      w * 0.60,
      AppColors.gold,
      0.16,
    );
    _orb(
      canvas,
      Offset(
        w * (0.30 + 0.12 * math.cos(phase * 1.4 + 1.2)),
        h * (0.78 + 0.06 * math.sin(phase)),
      ),
      w * 0.72,
      AppColors.indigo,
      0.22,
    );
    _orb(
      canvas,
      Offset(
        w * (0.74 + 0.08 * math.sin(phase * 0.9 + 2.1)),
        h * (0.92 + 0.04 * math.cos(phase)),
      ),
      w * 0.55,
      AppColors.emeraldSoft,
      0.30,
    );

    final starPaint = Paint();
    for (var i = 0; i < 44; i++) {
      final x = ((i * 73) % 100) / 100 * w;
      final y = ((i * 37 + 11) % 100) / 100 * h;
      final twinkle = 0.5 + 0.5 * math.sin(phase * 1.6 + i * 0.9);
      starPaint.color = Colors.white.withValues(alpha: 0.03 + 0.10 * twinkle);
      canvas.drawCircle(Offset(x, y), i % 7 == 0 ? 1.3 : 0.8, starPaint);
    }
  }

  void _orb(
    Canvas canvas,
    Offset center,
    double radius,
    Color color,
    double opacity,
  ) {
    final shader = ui.Gradient.radial(
      center,
      radius,
      [color.withValues(alpha: opacity), color.withValues(alpha: 0)],
      const [0.0, 1.0],
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..shader = shader
        ..blendMode = BlendMode.plus,
    );
  }

  @override
  bool shouldRepaint(covariant _AuroraPainter oldDelegate) =>
      oldDelegate.t != t;
}

/// لمعة/انكسار زجاجي يتحرك ببطء — يعطي إحساس Liquid Glass حقيقي.
class GlassSheen extends StatefulWidget {
  final double radius;
  final bool animate;
  const GlassSheen({super.key, required this.radius, this.animate = true});

  @override
  State<GlassSheen> createState() => _GlassSheenState();
}

class _GlassSheenState extends State<GlassSheen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 14),
    );
    if (widget.animate) _controller.repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => CustomPaint(
          painter: _SheenPainter(
            radius: widget.radius,
            progress: _controller.value,
          ),
        ),
      ),
    );
  }
}

class _SheenPainter extends CustomPainter {
  final double radius;
  final double progress;
  _SheenPainter({required this.radius, required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final clip = RRect.fromRectAndRadius(rect, Radius.circular(radius));
    canvas.save();
    canvas.clipRRect(clip);

    final travel = -size.width * 1.4 + progress * size.width * 2.8;
    final shader = ui.Gradient.linear(
      Offset(travel - size.width * 0.35, 0),
      Offset(travel + size.width * 0.35, size.height),
      [
        Colors.white.withValues(alpha: 0.0),
        Colors.white.withValues(alpha: 0.10),
        Colors.white.withValues(alpha: 0.0),
      ],
      const [0.0, 0.5, 1.0],
    );
    canvas.drawRect(rect, Paint()..shader = shader);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SheenPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.radius != radius;
}

import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme.dart';
import 'aurora.dart';

/// لوحة زجاجية: blur + tint + حد متدرّج + لمعة داخلية.
class GlassPanel extends StatelessWidget {
  final Widget child;
  final double radius;
  final double blur;
  final double opacity;
  final Color accent;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final bool elevated;
  final bool sheen;
  final VoidCallback? onTap;

  const GlassPanel({
    super.key,
    required this.child,
    this.radius = AppRadius.lg,
    this.blur = 26,
    this.opacity = 0.085,
    this.accent = AppColors.gold,
    this.padding,
    this.margin,
    this.elevated = true,
    this.sheen = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final br = BorderRadius.circular(radius);

    Widget body = ClipRRect(
      borderRadius: br,
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: br,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Colors.white.withValues(alpha: opacity),
                Colors.white.withValues(alpha: opacity * 0.32),
              ],
            ),
          ),
          child: Padding(
            padding: padding ?? const EdgeInsets.all(18),
            child: child,
          ),
        ),
      ),
    );

    body = Stack(
      children: [
        body,
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(
              painter: _GlassEdgePainter(radius: radius, accent: accent),
            ),
          ),
        ),
        if (sheen)
          Positioned.fill(
            child: GlassSheen(
              radius: radius,
              animate: !MediaQuery.disableAnimationsOf(context),
            ),
          ),
      ],
    );

    if (elevated) {
      body = DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: br,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.45),
              blurRadius: 30,
              offset: const Offset(0, 14),
            ),
          ],
        ),
        child: body,
      );
    }

    if (onTap != null) {
      body = Pressable(onTap: onTap!, child: body);
    }

    if (margin != null) {
      return Padding(padding: margin!, child: body);
    }
    return body;
  }
}

class _GlassEdgePainter extends CustomPainter {
  final double radius;
  final Color accent;
  _GlassEdgePainter({required this.radius, required this.accent});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final br = BorderRadius.circular(radius);
    final rrect = RRect.fromRectAndRadius(
      rect.deflate(0.7),
      Radius.circular(radius),
    );

    final borderShader = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        Colors.white.withValues(alpha: 0.38),
        Colors.white.withValues(alpha: 0.06),
        accent.withValues(alpha: 0.20),
      ],
      stops: const [0.0, 0.58, 1.0],
    ).createShader(rect);

    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..shader = borderShader,
    );

    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)));
    final specRect = Rect.fromLTWH(0, 0, size.width * 0.75, size.height * 0.55);
    final spec = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Colors.white.withValues(alpha: 0.10), Colors.transparent],
    ).createShader(specRect);
    canvas.drawRect(specRect, Paint()..shader = spec);
    canvas.restore();
    // keep analyzer quiet about unused local
    br.hashCode;
  }

  @override
  bool shouldRepaint(covariant _GlassEdgePainter oldDelegate) =>
      oldDelegate.radius != radius || oldDelegate.accent != accent;
}

class Pressable extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  final double pressedScale;
  const Pressable({
    super.key,
    required this.child,
    required this.onTap,
    this.pressedScale = 0.972,
  });

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _down = true),
      onTapUp: (_) => setState(() => _down = false),
      onTapCancel: () => setState(() => _down = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _down ? widget.pressedScale : 1,
        duration: const Duration(milliseconds: 140),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

class GlassButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool primary;
  final bool expand;

  const GlassButton({
    super.key,
    required this.label,
    this.icon,
    this.onTap,
    this.primary = true,
    this.expand = false,
  });

  @override
  Widget build(BuildContext context) {
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[
          Icon(
            icon,
            size: 19,
            color: primary ? AppColors.ink : AppColors.goldLight,
          ),
          const SizedBox(width: 8),
        ],
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.title.copyWith(
              fontSize: 15.5,
              color: primary ? AppColors.ink : AppColors.textPrimary,
            ),
          ),
        ),
      ],
    );

    Widget child = Container(
      height: 54,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: primary
            ? const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppColors.goldLight, AppColors.gold],
              )
            : null,
        color: primary ? null : Colors.white.withValues(alpha: 0.07),
        border: primary
            ? null
            : Border.all(color: Colors.white.withValues(alpha: 0.16)),
        boxShadow: primary
            ? [
                BoxShadow(
                  color: AppColors.gold.withValues(alpha: 0.30),
                  blurRadius: 26,
                  offset: const Offset(0, 10),
                ),
              ]
            : null,
      ),
      child: content,
    );

    if (expand) child = SizedBox(width: double.infinity, child: child);
    return Pressable(onTap: onTap ?? () {}, child: child);
  }
}

class GlassIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final String? tooltip;
  final double size;

  const GlassIconButton({
    super.key,
    required this.icon,
    this.onTap,
    this.tooltip,
    this.size = 48,
  });

  @override
  Widget build(BuildContext context) {
    final button = SizedBox(
      width: size,
      height: size,
      child: GlassPanel(
        radius: 16,
        blur: 18,
        opacity: 0.07,
        elevated: false,
        padding: EdgeInsets.zero,
        onTap: onTap,
        child: Center(
          child: Icon(icon, size: 21, color: AppColors.textPrimary),
        ),
      ),
    );
    if (tooltip == null) return button;
    return Tooltip(message: tooltip!, child: button);
  }
}

class GlassNavBar extends StatelessWidget {
  final int index;
  final ValueChanged<int> onChanged;

  const GlassNavBar({super.key, required this.index, required this.onChanged});

  static const _items = <({IconData icon, String label})>[
    (icon: Icons.wb_twilight_rounded, label: 'اليوم'),
    (icon: Icons.auto_awesome_rounded, label: 'النور'),
    (icon: Icons.menu_book_rounded, label: 'الختمة'),
    (icon: Icons.mosque_rounded, label: 'الجامع'),
    (icon: Icons.tune_rounded, label: 'المزيد'),
  ];

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      radius: 30,
      blur: 30,
      opacity: 0.10,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      sheen: false,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: List.generate(_items.length, (i) {
          final selected = i == index;
          final item = _items[i];
          return Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onChanged(i),
              child: SizedBox(
                height: 54,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 320),
                      curve: Curves.easeOutCubic,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        color: selected
                            ? AppColors.gold.withValues(alpha: 0.16)
                            : Colors.transparent,
                      ),
                      child: Icon(
                        item.icon,
                        size: 21,
                        color: selected
                            ? AppColors.goldLight
                            : AppColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      item.label,
                      style: AppText.label.copyWith(
                        fontSize: 10.5,
                        color: selected
                            ? AppColors.textPrimary
                            : AppColors.textMuted,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

class ProgressRing extends StatelessWidget {
  final double value;
  final double size;
  final double stroke;
  final Widget? center;

  const ProgressRing({
    super.key,
    required this.value,
    this.size = 96,
    this.stroke = 7,
    this.center,
  });

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.clamp(0, 1)),
      duration: reduce ? Duration.zero : const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _RingPainter(value: v, stroke: stroke),
          child: Center(child: center),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double value;
  final double stroke;
  _RingPainter({required this.value, required this.stroke});

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = (size.shortestSide - stroke) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = Colors.white.withValues(alpha: 0.08),
    );

    if (value <= 0) return;

    final shader = const SweepGradient(
      startAngle: -1.5708,
      endAngle: 4.7124,
      colors: [AppColors.goldLight, AppColors.gold, AppColors.emerald],
      stops: [0.0, 0.6, 1.0],
    ).createShader(rect);

    canvas.drawArc(
      rect,
      -1.5708,
      6.2832 * value,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..shader = shader,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) =>
      oldDelegate.value != value || oldDelegate.stroke != stroke;
}

class GlassChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  const GlassChip({
    super.key,
    required this.label,
    this.selected = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: selected
              ? AppColors.gold.withValues(alpha: 0.18)
              : Colors.white.withValues(alpha: 0.05),
          border: Border.all(
            color: selected
                ? AppColors.gold.withValues(alpha: 0.55)
                : Colors.white.withValues(alpha: 0.10),
          ),
        ),
        child: Text(
          label,
          style: AppText.label.copyWith(
            color: selected ? AppColors.goldLight : AppColors.textSecondary,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  final String title;
  final String? action;
  final VoidCallback? onAction;
  const SectionTitle({
    super.key,
    required this.title,
    this.action,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12, top: 4),
      child: Row(
        children: [
          Text(title, style: AppText.title.copyWith(fontSize: 17)),
          const Spacer(),
          if (action != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.goldLight,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                minimumSize: const Size(48, 36),
              ),
              child: Text(
                action!,
                style: AppText.label.copyWith(color: AppColors.goldLight),
              ),
            ),
        ],
      ),
    );
  }
}

Future<T?> showGlassSheet<T>(BuildContext context, {required Widget child}) {
  final bottomSafe = MediaQuery.viewPaddingOf(context).bottom;
  return showModalBottomSheet<T>(
    context: context,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.55),
    isScrollControlled: true,
    builder: (context) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: GlassPanel(
        radius: 30,
        blur: 32,
        padding: EdgeInsets.fromLTRB(22, 14, 22, 26 + bottomSafe),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(height: 18),
            child,
          ],
        ),
      ),
    ),
  );
}

void showGlassToast(
  BuildContext context,
  String message, {
  IconData icon = Icons.check_circle_outline_rounded,
}) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      backgroundColor: Colors.transparent,
      elevation: 0,
      behavior: SnackBarBehavior.floating,
      duration: const Duration(milliseconds: 2200),
      padding: EdgeInsets.zero,
      content: GlassPanel(
        radius: 18,
        blur: 24,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: Row(
          children: [
            Icon(icon, size: 18, color: AppColors.goldLight),
            const SizedBox(width: 10),
            Expanded(
              child: Text(message, style: AppText.body.copyWith(fontSize: 14)),
            ),
          ],
        ),
      ),
    ),
  );
}

import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'app_tokens.dart';

/// How full the drum is relative to its rated capacity.
enum LoadLevel {
  /// Below 50 % - plenty of room left.
  good,

  /// 50 % up to and including 90 % - the sweet spot for washing quality.
  optimum,

  /// Above 90 % - close to (or beyond) the rated capacity.
  critical;

  static LoadLevel fromRatio(double ratio) {
    if (ratio > 0.9) return LoadLevel.critical;
    if (ratio >= 0.5) return LoadLevel.optimum;
    return LoadLevel.good;
  }
}

extension LoadLevelColors on LoadLevel {
  /// Solid accent colour for this level (green / yellow / red).
  Color get accent => switch (this) {
        LoadLevel.good => const Color(0xFF4ADE80),
        LoadLevel.optimum => const Color(0xFFFACC15),
        LoadLevel.critical => const Color(0xFFF87171),
      };
}

/// Basket graphic that fills with layered "fabric" as [currentWeight] grows.
///
/// * [currentWeight] and [maxCapacity] share the same unit (kg).
/// * The colour, icon and message follow [LoadLevel]: green below 50 %,
///   yellow from 50 % to 90 %, red above 90 % with a warning text.
/// * Every change of [currentWeight] is animated (fill height, colour and the
///   numeric read-out), so noisy real-time sensor updates feel smooth. The
///   animation is skipped when the platform requests reduced motion.
///
/// Status is never conveyed by colour alone - each level has its own icon and
/// text - and the whole widget is announced as a single semantics node
/// (as a live region while critical so the warning is spoken when it appears).
class LaundryWeightVisualizer extends StatelessWidget {
  const LaundryWeightVisualizer({
    super.key,
    required this.currentWeight,
    this.maxCapacity = 10.0,
    this.animationDuration = const Duration(milliseconds: 700),
    this.showReadout = true,
  });

  final double currentWeight;
  final double maxCapacity;
  final Duration animationDuration;

  /// Shows the "x.x / y.y kg" text and status chip under the basket.
  final bool showReadout;

  static const String warningText = 'น้ำหนักใกล้เกินพิกัดแล้ว!';
  static const String goodText = 'พร้อมซัก';
  static const String optimumText = 'โหลดกำลังดี';

  /// Weight as a fraction of capacity (unclamped above, never negative or NaN).
  static double ratioOf(double weight, double capacity) {
    if (weight.isNaN || capacity.isNaN || capacity <= 0) return 0;
    return math.max(0, weight / capacity);
  }

  static LoadLevel levelFor(double weight, double capacity) =>
      LoadLevel.fromRatio(ratioOf(weight, capacity));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final duration = reduceMotion ? Duration.zero : animationDuration;

    final safeMax = (maxCapacity.isNaN || maxCapacity <= 0) ? 1.0 : maxCapacity;
    final safeWeight =
        (currentWeight.isNaN || currentWeight < 0) ? 0.0 : currentWeight;
    final ratio = ratioOf(safeWeight, safeMax);
    final level = LoadLevel.fromRatio(ratio);
    final look = _LevelLook.of(level, isDark: isDark);

    final percent = (ratio * 100).round();
    final semanticsValue =
        '${safeWeight.toStringAsFixed(1)} จาก ${safeMax.toStringAsFixed(1)} กิโลกรัม, '
        '$percent เปอร์เซ็นต์, ${look.message}';

    return Semantics(
      container: true,
      liveRegion: level == LoadLevel.critical,
      label: 'น้ำหนักผ้า',
      value: semanticsValue,
      child: ExcludeSemantics(
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(end: safeWeight),
          duration: duration,
          curve: Curves.easeOutCubic,
          builder: (context, weight, _) {
            return TweenAnimationBuilder<Color?>(
              tween: ColorTween(end: look.fabric),
              duration: duration,
              builder: (context, fabric, _) {
                final fabricColor = fabric ?? look.fabric;
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AspectRatio(
                      aspectRatio: 1.05,
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: _BasketPainter(
                            ratio: ratioOf(weight, safeMax).clamp(0.0, 1.0),
                            fabric: fabricColor,
                            isDark: isDark,
                            labelColor: theme.colorScheme.onSurface
                                .withValues(alpha: 0.55),
                          ),
                        ),
                      ),
                    ),
                    if (showReadout) ...[
                      const SizedBox(height: 8),
                      _Readout(
                        weight: weight,
                        maxCapacity: safeMax,
                        look: look,
                        textTheme: theme.textTheme,
                        onSurface: theme.colorScheme.onSurface,
                      ),
                    ],
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _LevelLook {
  const _LevelLook({
    required this.fabric,
    required this.chipBackground,
    required this.chipForeground,
    required this.icon,
    required this.message,
  });

  final Color fabric;
  final Color chipBackground;
  final Color chipForeground;
  final IconData icon;
  final String message;

  static _LevelLook of(LoadLevel level, {required bool isDark}) {
    switch (level) {
      case LoadLevel.good:
        return _LevelLook(
          fabric: LoadLevel.good.accent,
          chipBackground:
              isDark ? const Color(0xFF14352A) : const Color(0xFFDCFCE7),
          chipForeground:
              isDark ? const Color(0xFFBBF7D0) : const Color(0xFF14532D),
          icon: Icons.check_circle_rounded,
          message: LaundryWeightVisualizer.goodText,
        );
      case LoadLevel.optimum:
        return _LevelLook(
          fabric: LoadLevel.optimum.accent,
          chipBackground:
              isDark ? const Color(0xFF3F3410) : const Color(0xFFFEF9C3),
          chipForeground:
              isDark ? const Color(0xFFFEF08A) : const Color(0xFF713F12),
          icon: Icons.thumb_up_alt_rounded,
          message: LaundryWeightVisualizer.optimumText,
        );
      case LoadLevel.critical:
        return _LevelLook(
          fabric: LoadLevel.critical.accent,
          chipBackground:
              isDark ? const Color(0xFF451A1A) : const Color(0xFFFEE2E2),
          chipForeground:
              isDark ? const Color(0xFFFECACA) : const Color(0xFF7F1D1D),
          icon: Icons.warning_amber_rounded,
          message: LaundryWeightVisualizer.warningText,
        );
    }
  }
}

class _Readout extends StatelessWidget {
  const _Readout({
    required this.weight,
    required this.maxCapacity,
    required this.look,
    required this.textTheme,
    required this.onSurface,
  });

  final double weight;
  final double maxCapacity;
  final _LevelLook look;
  final TextTheme textTheme;
  final Color onSurface;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: weight.toStringAsFixed(1),
                style: (textTheme.headlineSmall ?? const TextStyle()).copyWith(
                  fontWeight: FontWeight.w800,
                  color: onSurface,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              TextSpan(
                text: ' / ${maxCapacity.toStringAsFixed(1)} กก.',
                style: (textTheme.bodyMedium ?? const TextStyle()).copyWith(
                  color: onSurface.withValues(alpha: 0.65),
                ),
              ),
            ],
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: look.chipBackground,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(look.icon, size: 18, color: look.chipForeground),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  look.message,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: look.chipForeground,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _BasketPainter extends CustomPainter {
  _BasketPainter({
    required this.ratio,
    required this.fabric,
    required this.isDark,
    required this.labelColor,
  });

  final double ratio;
  final Color fabric;
  final bool isDark;
  final Color labelColor;

  static const int _layerCount = 8;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final wicker = isDark ? const Color(0xFF9A7B55) : const Color(0xFFC9A574);
    final wickerDark =
        isDark ? const Color(0xFF6E5638) : const Color(0xFFA8804F);

    final topY = h * 0.20;
    final bottomY = h * 0.94;
    final topHalf = w * 0.36;
    final bottomHalf = w * 0.27;
    final cx = w / 2;
    final bodyH = bottomY - topY;
    final r = w * 0.06;

    final body = Path()
      ..moveTo(cx - topHalf, topY)
      ..lineTo(cx - bottomHalf, bottomY - r)
      ..quadraticBezierTo(
          cx - bottomHalf + r * 0.1, bottomY, cx - bottomHalf + r, bottomY)
      ..lineTo(cx + bottomHalf - r, bottomY)
      ..quadraticBezierTo(
          cx + bottomHalf - r * 0.1, bottomY, cx + bottomHalf, bottomY - r)
      ..lineTo(cx + topHalf, topY)
      ..close();

    canvas.drawShadow(body, Colors.black.withValues(alpha: 0.35), 6, true);

    canvas.drawPath(
      body,
      Paint()..color = isDark ? AppColors.darkSurface : const Color(0xFFFFF8EE),
    );

    canvas.save();
    canvas.clipPath(body);
    _paintFabric(canvas, cx, topY, bottomY, bodyH, topHalf, bottomHalf);
    canvas.restore();

    _paintWeave(canvas, cx, topY, bottomY, topHalf, bottomHalf, wicker);
    _paintThresholds(canvas, cx, topY, bottomY, topHalf, bottomHalf);

    canvas.drawPath(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.014
        ..strokeJoin = StrokeJoin.round
        ..color = wickerDark,
    );

    final rim = RRect.fromLTRBR(
      cx - topHalf - w * 0.02,
      topY - h * 0.035,
      cx + topHalf + w * 0.02,
      topY + h * 0.02,
      Radius.circular(h * 0.03),
    );
    canvas.drawRRect(rim, Paint()..color = wicker);
    canvas.drawRRect(
      rim,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.01
        ..color = wickerDark,
    );

    final handle = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = w * 0.022
      ..color = wickerDark;
    for (final side in [-1.0, 1.0]) {
      final x = cx + side * (topHalf + w * 0.02);
      final path = Path()
        ..moveTo(x, topY - h * 0.005)
        ..cubicTo(
          x + side * w * 0.09, topY - h * 0.01,
          x + side * w * 0.09, topY + h * 0.14,
          x - side * w * 0.005, topY + h * 0.15,
        );
      canvas.drawPath(path, handle);
    }
  }

  void _paintFabric(Canvas canvas, double cx, double topY, double bottomY,
      double bodyH, double topHalf, double bottomHalf) {
    if (ratio <= 0) return;

    final surfaceY = bottomY - ratio * bodyH;
    final layerH = bodyH / _layerCount;
    final left = cx - topHalf - 4;
    final right = cx + topHalf + 4;

    final shades = <Color>[
      _shade(fabric, 0),
      _shade(fabric, -0.10),
      _shade(fabric, 0.10),
      _shade(fabric, -0.05),
    ];

    for (var i = 0; i < _layerCount + 1; i++) {
      final layerBottom = bottomY + 2 - i * layerH;
      if (layerBottom <= surfaceY) break;
      final layerTop = math.max(layerBottom - layerH, surfaceY);
      final isTop = layerTop == surfaceY;
      final amp = layerH * (isTop ? 0.16 : 0.10);

      final path = Path()..moveTo(left, layerBottom);
      const steps = 24;
      for (var s = 0; s <= steps; s++) {
        final t = s / steps;
        final x = left + (right - left) * t;
        final y = layerTop +
            amp * math.sin(t * math.pi * (2 + (i % 3)) + i * 1.3) +
            amp;
        path.lineTo(x, y);
      }
      path
        ..lineTo(right, layerBottom)
        ..close();

      canvas.drawPath(path, Paint()..color = shades[i % shades.length]);

      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = Colors.white.withValues(alpha: 0.35),
      );
    }
  }

  static Color _shade(Color c, double amount) {
    final hsl = HSLColor.fromColor(c);
    return hsl
        .withLightness((hsl.lightness + amount).clamp(0.0, 1.0))
        .toColor();
  }

  void _paintWeave(Canvas canvas, double cx, double topY, double bottomY,
      double topHalf, double bottomHalf, Color wicker) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..color = wicker.withValues(alpha: 0.55);

    const rows = 5;
    for (var i = 1; i <= rows; i++) {
      final t = i / (rows + 1);
      final y = topY + (bottomY - topY) * t;
      final half = topHalf + (bottomHalf - topHalf) * t;
      canvas.drawLine(Offset(cx - half, y), Offset(cx + half, y), paint);
    }

    const cols = 7;
    for (var i = 1; i < cols; i++) {
      final t = i / cols;
      final xTop = cx - topHalf + 2 * topHalf * t;
      final xBottom = cx - bottomHalf + 2 * bottomHalf * t;
      canvas.drawLine(Offset(xTop, topY), Offset(xBottom, bottomY), paint);
    }
  }

  void _paintThresholds(Canvas canvas, double cx, double topY, double bottomY,
      double topHalf, double bottomHalf) {
    final dash = Paint()
      ..strokeWidth = 1.6
      ..color = (isDark ? Colors.white : const Color(0xFF334155))
          .withValues(alpha: 0.55);

    for (final mark in const [0.5, 0.9]) {
      final t = 1 - mark;
      final y = topY + (bottomY - topY) * t;
      final half = topHalf + (bottomHalf - topHalf) * t;

      var x = cx - half;
      while (x < cx + half) {
        canvas.drawLine(
            Offset(x, y), Offset(math.min(x + 5, cx + half), y), dash);
        x += 10;
      }

      final tp = TextPainter(
        text: TextSpan(
          text: '${(mark * 100).round()}%',
          style: TextStyle(
            color: labelColor,
            fontSize: math.max(9, (bottomY - topY) * 0.055),
            fontWeight: FontWeight.w600,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(cx + half + 6, y - tp.height / 2));
    }
  }

  @override
  bool shouldRepaint(_BasketPainter old) =>
      old.ratio != ratio ||
      old.fabric != fabric ||
      old.isDark != isDark ||
      old.labelColor != labelColor;
}

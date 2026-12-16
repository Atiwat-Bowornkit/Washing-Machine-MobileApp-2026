import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'app_tokens.dart';

/// A washing-machine drum that fills with animated liquid.
///
/// * [progress] is the completed share of the wash cycle, 0-100 (clamped).
/// * [isSpinning] switches the drum into its spin-cycle look: the waves speed
///   up and turn choppy and the drum rotates quickly. The transition is eased
///   so the animation never jumps when the flag flips.
///
/// Rendering is done with a single [CustomPaint] driven by a [Ticker], so no
/// extra packages are required. When the platform requests reduced motion
/// (`MediaQuery.disableAnimations`) the ticker is muted and the liquid is
/// drawn as a still frame. The widget exposes one semantics node describing
/// the percentage and whether the drum is spinning.
class LiquidProgressBar extends StatefulWidget {
  const LiquidProgressBar({
    super.key,
    required this.progress,
    this.isSpinning = false,
    this.size,
    this.showLabel = true,
  });

  /// Wash cycle completion in percent (0-100). Out-of-range values are clamped.
  final double progress;

  /// True while the spin cycle is detected (e.g. from the current sensor).
  final bool isSpinning;

  /// Drum diameter. When null the widget fills the available square space,
  /// capped at [defaultSize] if either constraint is unbounded.
  final double? size;

  /// Shows the percentage and cycle phase text in the middle of the drum.
  final bool showLabel;

  static const double defaultSize = 220;

  @override
  State<LiquidProgressBar> createState() => _LiquidProgressBarState();
}

class _LiquidProgressBarState extends State<LiquidProgressBar>
    with SingleTickerProviderStateMixin {
  final _LiquidClock _clock = _LiquidClock();
  late final Ticker _ticker;
  Duration _last = Duration.zero;

  double get _level {
    final p = widget.progress;
    if (p.isNaN) return 0;
    return p.clamp(0.0, 100.0) / 100;
  }

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick)..start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ticker.muted = MediaQuery.disableAnimationsOf(context);
  }

  void _onTick(Duration elapsed) {
    var dt = (elapsed - _last).inMicroseconds / Duration.microsecondsPerSecond;
    _last = elapsed;
    // Guard against a long pause (app resumed, ticker unmuted) producing a jump.
    dt = dt.clamp(0.0, 0.05);
    _clock.advance(dt, spinning: widget.isSpinning);
  }

  @override
  void dispose() {
    _ticker.dispose();
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = _Palette.of(theme.brightness);
    final percent = (_level * 100).round();
    final phaseText = widget.isSpinning
        ? 'กำลังปั่นแห้ง'
        : percent >= 100
            ? 'ซักเสร็จแล้ว'
            : 'กำลังซัก';

    return Semantics(
      container: true,
      label: 'ความคืบหน้าการซัก',
      value: '$percent เปอร์เซ็นต์, $phaseText',
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final available =
                math.min(constraints.maxWidth, constraints.maxHeight);
            final bounded =
                constraints.hasBoundedWidth && constraints.hasBoundedHeight;
            final diameter = widget.size ??
                (bounded
                    ? available
                    : math.min(available, LiquidProgressBar.defaultSize));

            return SizedBox.square(
              dimension: diameter,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  RepaintBoundary(
                    child: TweenAnimationBuilder<double>(
                      tween: Tween<double>(end: _level),
                      duration: const Duration(milliseconds: 900),
                      curve: Curves.easeOutCubic,
                      builder: (context, level, _) => CustomPaint(
                        size: Size.square(diameter),
                        painter: _DrumPainter(
                          clock: _clock,
                          level: level,
                          palette: palette,
                        ),
                      ),
                    ),
                  ),
                  if (widget.showLabel)
                    _DrumLabel(
                      diameter: diameter,
                      percent: percent,
                      phaseText: phaseText,
                      color: palette.text,
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _DrumLabel extends StatelessWidget {
  const _DrumLabel({
    required this.diameter,
    required this.percent,
    required this.phaseText,
    required this.color,
  });

  final double diameter;
  final int percent;
  final String phaseText;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: diameter * 0.62,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '$percent%',
              style: TextStyle(
                color: color,
                fontSize: diameter * 0.22,
                fontWeight: FontWeight.w800,
                height: 1.1,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            Text(
              phaseText,
              style: TextStyle(
                color: color.withValues(alpha: 0.9),
                fontSize: diameter * 0.075,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Integrates wave phase and drum rotation over time. Speeds are eased towards
/// their target so toggling [LiquidProgressBar.isSpinning] accelerates the
/// liquid smoothly instead of jumping.
class _LiquidClock extends ChangeNotifier {
  static const double _idleWaveSpeed = 2.2; // rad/s
  static const double _spinWaveSpeed = 11.0;
  static const double _idleDrumSpeed = 0.5;
  static const double _spinDrumSpeed = 13.0;

  double wavePhase = 0;
  double drumAngle = 0;

  /// 0 = normal wash, 1 = full spin.
  double spin = 0;

  void advance(double dt, {required bool spinning}) {
    final target = spinning ? 1.0 : 0.0;
    // Ramp up faster than down: the drum accelerates quickly but coasts.
    final rate = spinning ? 3.0 : 1.5;
    spin += (target - spin) * (1 - math.exp(-rate * dt));

    wavePhase = (wavePhase +
            dt * _lerp(_idleWaveSpeed, _spinWaveSpeed, spin)) %
        (2 * math.pi);
    drumAngle = (drumAngle +
            dt * _lerp(_idleDrumSpeed, _spinDrumSpeed, spin)) %
        (2 * math.pi);
    notifyListeners();
  }
}

double _lerp(double a, double b, double t) => a + (b - a) * t;

class _Palette {
  const _Palette({
    required this.rimLight,
    required this.rimDark,
    required this.glass,
    required this.glassEdge,
    required this.waterTop,
    required this.waterBottom,
    required this.text,
    required this.drumMark,
  });

  final Color rimLight;
  final Color rimDark;
  final Color glass;
  final Color glassEdge;
  final Color waterTop;
  final Color waterBottom;
  final Color text;
  final Color drumMark;

  static _Palette of(Brightness brightness) {
    if (brightness == Brightness.dark) {
      return const _Palette(
        rimLight: AppColors.text3,
        rimDark: AppColors.darkSurface,
        glass: AppColors.darkBackground,
        glassEdge: AppColors.darkBorder,
        waterTop: Color(0xFF3B82F6),
        waterBottom: Color(0xFF1D4ED8),
        text: Color(0xFFFFFFFF),
        drumMark: Color(0xFFBFDBFE),
      );
    }
    return const _Palette(
      rimLight: Color(0xFFF8FAFC),
      rimDark: Color(0xFFCBD5E1),
      glass: Color(0xFFF1F7FF),
      glassEdge: Color(0xFFDCEBFF),
      waterTop: Color(0xFF9DD2FF),
      waterBottom: Color(0xFF5B9DF5),
      text: AppColors.ink,
      drumMark: Color(0xFFFFFFFF),
    );
  }
}

class _DrumPainter extends CustomPainter {
  _DrumPainter({
    required this.clock,
    required this.level,
    required this.palette,
  }) : super(repaint: clock);

  final _LiquidClock clock;
  final double level;
  final _Palette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final outerR = size.shortestSide / 2;
    final rim = outerR * 0.08;
    final innerR = outerR - rim;
    final glassRect = Rect.fromCircle(center: center, radius: innerR);

    canvas.drawCircle(
      center.translate(0, outerR * 0.05),
      outerR * 0.94,
      Paint()
        ..color = const Color(0xFF1E3A8A).withValues(alpha: 0.16)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, outerR * 0.08),
    );

    canvas.drawCircle(
      center,
      outerR,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [palette.rimLight, palette.rimDark],
        ).createShader(Rect.fromCircle(center: center, radius: outerR)),
    );

    canvas.drawCircle(
      center,
      innerR,
      Paint()
        ..shader = RadialGradient(
          colors: [palette.glass, palette.glassEdge],
          stops: const [0.55, 1],
        ).createShader(glassRect),
    );

    canvas.save();
    canvas.clipPath(Path()..addOval(glassRect));
    _paintWater(canvas, glassRect);
    _paintDrumMarks(canvas, center, innerR);
    canvas.restore();

    _paintGlare(canvas, center, innerR);

    canvas.drawCircle(
      center,
      innerR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1, outerR * 0.012)
        ..color = palette.rimDark.withValues(alpha: 0.6),
    );
  }

  void _paintWater(Canvas canvas, Rect glass) {
    if (level <= 0) return;

    final spin = clock.spin;
    final h = glass.height;
    final surface = glass.bottom - level * h;

    // Waves flatten at the extremes so 0% is empty and 100% is fully covered.
    final edgeFade = _smoothstep(0, 0.06, level) * _smoothstep(0, 0.06, 1 - level);
    final amp = h * _lerp(0.035, 0.05, spin) * edgeFade;
    final freq = _lerp(1.2, 2.6, spin);

    _wave(
      canvas,
      glass,
      surface: surface - h * 0.012,
      amplitude: amp * 0.8,
      frequency: freq * 0.85,
      phase: -clock.wavePhase * 0.8 + 1.7,
      paint: Paint()..color = palette.waterTop.withValues(alpha: 0.55),
    );

    _wave(
      canvas,
      glass,
      surface: surface,
      amplitude: amp,
      frequency: freq,
      phase: clock.wavePhase,
      paint: Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [palette.waterTop, palette.waterBottom],
        ).createShader(
          Rect.fromLTRB(glass.left, surface - amp, glass.right, glass.bottom),
        ),
    );
  }

  void _wave(
    Canvas canvas,
    Rect glass, {
    required double surface,
    required double amplitude,
    required double frequency,
    required double phase,
    required Paint paint,
  }) {
    const step = 4.0;
    final path = Path()..moveTo(glass.left, glass.bottom + 1);
    for (double x = glass.left; x <= glass.right + step; x += step) {
      final t = (x - glass.left) / glass.width;
      final y = surface + amplitude * math.sin(t * 2 * math.pi * frequency + phase);
      path.lineTo(x, y);
    }
    path
      ..lineTo(glass.right + step, glass.bottom + 1)
      ..close();
    canvas.drawPath(path, paint);
  }

  void _paintDrumMarks(Canvas canvas, Offset center, double innerR) {
    final spin = clock.spin;
    final angle = clock.drumAngle;

    final dot = Paint()..color = palette.drumMark.withValues(alpha: 0.5);
    const dots = 14;
    for (var i = 0; i < dots; i++) {
      final a = angle + i * 2 * math.pi / dots;
      canvas.drawCircle(
        center + Offset(math.cos(a), math.sin(a)) * innerR * 0.88,
        innerR * 0.02,
        dot,
      );
    }

    if (spin > 0.02) {
      final streak = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = innerR * 0.035
        ..color = palette.drumMark.withValues(alpha: 0.45 * spin);
      final r = innerR * 0.74;
      for (var i = 0; i < 3; i++) {
        canvas.drawArc(
          Rect.fromCircle(center: center, radius: r),
          angle * 1.0 + i * 2 * math.pi / 3,
          0.7,
          false,
          streak,
        );
      }
    }
  }

  void _paintGlare(Canvas canvas, Offset center, double innerR) {
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: innerR * 0.9),
      math.pi * 1.08,
      math.pi * 0.32,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = innerR * 0.055
        ..color = Colors.white.withValues(alpha: 0.55),
    );
  }

  static double _smoothstep(double edge0, double edge1, double x) {
    final t = ((x - edge0) / (edge1 - edge0)).clamp(0.0, 1.0);
    return t * t * (3 - 2 * t);
  }

  @override
  bool shouldRepaint(_DrumPainter old) =>
      old.level != level || old.palette != palette || old.clock != clock;
}

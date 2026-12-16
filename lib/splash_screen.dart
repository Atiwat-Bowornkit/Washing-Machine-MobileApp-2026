import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';

import 'app_initializer.dart';
import 'app_provider.dart';
import 'app_tokens.dart';
import 'auth_gate.dart';
import 'constants.dart';
import 'ui_kit.dart';

/// หน้า Loading ตอนเปิดแอป
/// ต่อจาก splash ของ Android (สีพื้น + โลโก้ตำแหน่งเดียวกัน) แล้วโหลดบริการต่างๆ ระหว่างแสดง
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  static const _minDisplay = Duration(milliseconds: 1600);
  static const _logo = AssetImage('assets/images/logo_round.png');

  late final AnimationController _ripple =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2400))..repeat();

  String _statusTh = 'กำลังเตรียมระบบ...';
  String _statusEn = 'Getting things ready...';

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    precacheImage(_logo, context);
  }

  Future<void> _start() async {
    await Future.wait([
      AppInitializer.ensureInitialized(onStatus: (th, en) {
        if (mounted) {
          setState(() {
            _statusTh = th;
            _statusEn = en;
          });
        }
      }),
      Future.delayed(_minDisplay),
    ]);
    if (!mounted) return;
    // เริ่มตัวเฝ้าเครื่องซักผ้า (ปิดรอบที่หมดเวลาให้อัตโนมัติ) หลัง Firebase พร้อม
    Provider.of<AppProvider>(context, listen: false).startWasherWatcher();
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 600),
        pageBuilder: (_, _, _) => const AuthGate(),
        transitionsBuilder: (_, animation, _, child) => FadeTransition(
          opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
          child: child,
        ),
      ),
    );
  }

  @override
  void dispose() {
    _ripple.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // ใช้ธีมของระบบให้ตรงกับ splash ของ Android (การตั้งค่าในแอปยังโหลดไม่เสร็จ)
    final isDark = MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    final appProvider = Provider.of<AppProvider>(context);
    final bg = isDark ? AppConstants.splashDark : AppConstants.splashLight;
    final textColor = isDark ? Colors.white : AppConstants.ink;
    final hint = isDark ? Colors.white60 : AppColors.text3;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
          .copyWith(statusBarColor: Colors.transparent, systemNavigationBarColor: bg),
      child: Scaffold(
        backgroundColor: bg,
        body: Stack(
          children: [
            // แสงสีฟ้าจางๆ ด้านบน
            Positioned(
              top: -120,
              left: -80,
              right: -80,
              child: Container(
                height: 360,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      AppConstants.accentColor.withValues(alpha: isDark ? 0.10 : 0.18),
                      AppConstants.accentColor.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // โลโก้ + วงคลื่นน้ำกระจายออก
                  SizedBox(
                    width: 260,
                    height: 260,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        AnimatedBuilder(
                          animation: _ripple,
                          builder: (_, _) => CustomPaint(
                            size: const Size(260, 260),
                            painter: _RipplePainter(_ripple.value, AppConstants.primaryTextOf(context), isDark),
                          ),
                        ),
                        Container(
                          width: 160,
                          height: 160,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: AppConstants.primaryTextOf(context).withValues(alpha: isDark ? 0.35 : 0.22),
                                blurRadius: 32,
                                offset: const Offset(0, 12),
                              ),
                            ],
                          ),
                          child: const Image(image: _logo, fit: BoxFit.contain),
                        )
                            .animate(onPlay: (c) => c.repeat(reverse: true))
                            .scaleXY(begin: 1.0, end: 1.04, duration: 1400.ms, curve: Curves.easeInOut),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'ซักผ้าจ้าว',
                    style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: textColor, letterSpacing: 0.3),
                  ).animate().fadeIn(duration: 500.ms, delay: 250.ms).slideY(begin: 0.3, end: 0, curve: Curves.easeOutCubic),
                  const SizedBox(height: 4),
                  Text(
                    appProvider.translate('ซักง่าย จองคิวได้ รู้ทุกสถานะ', 'Wash, queue & track — all in one'),
                    style: TextStyle(fontSize: 14, color: hint),
                  ).animate().fadeIn(duration: 500.ms, delay: 400.ms).slideY(begin: 0.3, end: 0, curve: Curves.easeOutCubic),
                ],
              ),
            ),
            // ตัวโหลด + สถานะ ด้านล่าง
            Positioned(
              left: 0,
              right: 0,
              bottom: MediaQuery.of(context).padding.bottom + 56,
              child: Column(
                children: [
                  const AppLoader(size: 40),
                  const SizedBox(height: 12),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 250),
                    child: Text(
                      appProvider.translate(_statusTh, _statusEn),
                      key: ValueKey(_statusTh),
                      style: TextStyle(fontSize: 12.5, color: hint),
                    ),
                  ),
                ],
              ).animate().fadeIn(duration: 400.ms, delay: 500.ms),
            ),
          ],
        ),
      ),
    );
  }
}

/// วงคลื่นน้ำ 2 วงขยายออกจากโลโก้แล้วจางหาย
class _RipplePainter extends CustomPainter {
  final double t;
  final Color color;
  final bool isDark;

  _RipplePainter(this.t, this.color, this.isDark);

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    const minR = 80.0;
    final maxR = size.width / 2;
    for (var i = 0; i < 2; i++) {
      final p = (t + i * 0.5) % 1.0;
      final r = minR + (maxR - minR) * Curves.easeOut.transform(p);
      final opacity = (1 - p) * (isDark ? 0.35 : 0.28);
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2 + 4 * (1 - p)
        ..color = color.withValues(alpha: math.max(0.0, opacity));
      canvas.drawCircle(center, r, paint);
    }
  }

  @override
  bool shouldRepaint(_RipplePainter old) => old.t != t || old.isDark != isDark;
}

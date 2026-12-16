import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';

import 'app_initializer.dart';
import 'app_provider.dart';
import 'app_tokens.dart';
import 'auth_gate.dart';
import 'constants.dart';
import 'sak_art.dart';

/// หน้า Loading ตอนเปิดแอป
/// ต่อจาก splash ของ Android (พื้นฟ้าเดียวกัน) แล้วโหลดบริการต่างๆ ระหว่างแสดง · mockup 01
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  static const _minDisplay = Duration(milliseconds: 1600);

  late final AnimationController _ripple =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2400))..repeat();

  String _statusTh = 'กำลังเตรียมระบบ...';
  String _statusEn = 'Getting things ready...';

  @override
  void initState() {
    super.initState();
    _start();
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
    final safeBottom = MediaQuery.paddingOf(context).bottom;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent, systemNavigationBarColor: bg),
      child: Scaffold(
        backgroundColor: bg,
        body: Stack(
          children: [
            // วงกลมตกแต่ง + ดวงอาทิตย์ (mockup 01)
            Positioned(left: -120, bottom: -140, child: _circle(380, Colors.white.withValues(alpha: 0.09))),
            Positioned(right: -90, top: 90, child: _circle(260, Colors.white.withValues(alpha: 0.07))),
            Positioned(
              right: 44,
              top: 120,
              child: Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.warm,
                  boxShadow: [BoxShadow(color: AppColors.warm.withValues(alpha: 0.18), spreadRadius: 14)],
                ),
              ),
            ),
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Mascot(
                    pose: MascotPose.wave,
                    size: 190,
                    shadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.18), blurRadius: 40, offset: const Offset(0, 20))],
                    semanticLabel: appProvider.translate('แรคคูนสักผ้าเจ้าโบกมือ', 'Sakphajao raccoon waving'),
                  )
                      .animate(onPlay: (c) => c.repeat(reverse: true))
                      .scaleXY(begin: 1.0, end: 1.03, duration: 1400.ms, curve: Curves.easeInOut),
                  const SizedBox(height: 26),
                  const Text(
                    'สักผ้าเจ้า',
                    style: TextStyle(fontSize: 34, fontWeight: FontWeight.w700, color: Colors.white, letterSpacing: -0.3),
                  ).animate().fadeIn(duration: 500.ms, delay: 250.ms).slideY(begin: 0.3, end: 0, curve: Curves.easeOutCubic),
                  const SizedBox(height: 18),
                  Text(
                    appProvider.translate('ซักง่าย จองคิวได้ รู้ทุกสถานะ', 'Wash, queue & track — all in one'),
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: AppColors.onPrimaryMuted),
                  ).animate().fadeIn(duration: 500.ms, delay: 400.ms).slideY(begin: 0.3, end: 0, curve: Curves.easeOutCubic),
                ],
              ),
            ),
            // จุดโหลด 3 จุด + สถานะ + เวอร์ชัน
            Positioned(
              left: 0,
              right: 0,
              bottom: safeBottom + 56,
              child: Column(
                children: [
                  AnimatedBuilder(
                    animation: _ripple,
                    builder: (_, _) => _LoadingDots(t: _ripple.value),
                  ),
                  const SizedBox(height: 14),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 250),
                    child: Text(
                      appProvider.translate(_statusTh, _statusEn),
                      key: ValueKey(_statusTh),
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.onPrimaryMuted),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    appProvider.translate('เวอร์ชัน ${AppConstants.appVersion}', 'Version ${AppConstants.appVersion}'),
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.onPrimaryMuted),
                  ),
                ],
              ).animate().fadeIn(duration: 400.ms, delay: 500.ms),
            ),
          ],
        ),
      ),
    );
  }

  static Widget _circle(double size, Color color) => IgnorePointer(
        child: Container(width: size, height: size, decoration: BoxDecoration(shape: BoxShape.circle, color: color)),
      );
}

/// จุดโหลด 3 จุด — จุดที่ทำงานเป็นสีเหลือง
class _LoadingDots extends StatelessWidget {
  final double t;
  const _LoadingDots({required this.t});

  @override
  Widget build(BuildContext context) {
    final active = (t * 3).floor() % 3;
    return Semantics(
      label: 'loading',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < 3; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i == active ? AppColors.warm : Colors.white.withValues(alpha: i == (active + 1) % 3 ? 0.5 : 0.3),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_stripe/flutter_stripe.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'firebase_options.dart';
import 'notification_service.dart';
import 'push_service.dart';

/// โหลดบริการทั้งหมดของแอป — ทำระหว่างแสดงหน้า Loading (SplashScreen)
/// เรียกซ้ำได้ จะทำงานจริงครั้งเดียว
class AppInitializer {
  AppInitializer._();

  static Future<void>? _future;

  /// [onStatus] รับข้อความ (ไทย, อังกฤษ) ไว้แสดงใต้ตัวโหลด
  static Future<void> ensureInitialized({void Function(String th, String en)? onStatus}) =>
      _future ??= _run(onStatus);

  static Future<void> _run(void Function(String th, String en)? onStatus) async {
    onStatus?.call('กำลังเตรียมระบบ...', 'Getting things ready...');
    try {
      await dotenv.load(fileName: '.env');
    } catch (e) {
      debugPrint('⚠️ Could not load .env file: $e');
    }

    // Firebase ต้องพร้อมก่อนเข้าหน้า Login / Home
    onStatus?.call('กำลังเชื่อมต่อเซิร์ฟเวอร์...', 'Connecting...');
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform)
            .timeout(const Duration(seconds: 15));
      }
    } catch (e) {
      debugPrint('⚠️ Firebase Init Error: $e');
    }

    // Supabase + Stripe ทำพร้อมกัน
    onStatus?.call('กำลังโหลดข้อมูล...', 'Loading...');
    await Future.wait([_initSupabase(), _initStripe()]);

    // แจ้งเตือน: ไม่ต้องรอ (อาจมี dialog ขอสิทธิ์ ไม่ให้ค้างหน้าโหลด)
    unawaited(NotificationService().init().catchError((e) => debugPrint('❌ Notification Init Error: $e')));
    unawaited(PushService.init().catchError((e) => debugPrint('❌ Push Init Error: $e')));
  }

  static Future<void> _initSupabase() async {
    try {
      await Supabase.initialize(
        url: dotenv.get('SUPABASE_URL', fallback: 'https://wiihkergvpvdjchiiklm.supabase.co'),
        anonKey: dotenv.get('SUPABASE_ANON_KEY', fallback: ''),
      ).timeout(const Duration(seconds: 10));
    } catch (e) {
      debugPrint('❌ Supabase Init Error: $e');
    }
  }

  static Future<void> _initStripe() async {
    final stripeKey = dotenv.get('STRIPE_PUBLISHABLE_KEY', fallback: '');
    if (stripeKey.isEmpty) return;
    Stripe.publishableKey = stripeKey;
    try {
      await Stripe.instance.applySettings().timeout(const Duration(seconds: 10));
    } catch (e) {
      debugPrint('❌ Stripe settings error: $e');
    }
  }
}

import 'package:flutter/material.dart';

import 'app_tokens.dart';

class AppConstants {
  // ฟอนต์เดียวทั้งแอป (ประกาศใน pubspec.yaml → flutter/fonts)
  static const String fontFamily = 'IBMPlexSansThai';

  // Firestore Collections
  static const String colUser = 'USER';
  static const String colWasher = 'WASHER';
  static const String colDormitory = 'DORMITORY';
  static const String colUsageHistory = 'USAGE_HISTORY';
  static const String colTopupHistory = 'TOPUP_HISTORY';
  static const String colNotification = 'NOTIFICATION';
  static const String colReport = 'REPORT';
  static const String colQueue = 'QUEUE'; // subcollection of WASHER/{id}
  static const String colWasherType = 'WASHER_TYPE';
  static const String colWasherBrand = 'WASHER_BRAND';

  // Load cell: weight (grams) at or above this means laundry is present
  // ต้องตรงกับ CLOTHES_ON_KG ในเฟิร์มแวร์ ESP32 (0.30 kg)
  static const double loadCellEmptyThresholdGrams = 30; // ค่าเริ่มต้น — ใช้ค่าจริงจาก ESP32 (load_cell/threshold_g) ถ้ามี

  /// น้ำหนักแบบอ่านง่าย: < 1 kg แสดงเป็นกรัม (ถุงเท้า 1 ข้าง ≈ 35 g)
  static String weightLabel(double kg, {bool thai = true}) {
    if (kg < 1) return '${(kg * 1000).round()} ${thai ? 'กรัม' : 'g'}';
    return '${kg.toStringAsFixed(1)} ${thai ? 'กก.' : 'kg'}';
  }

  // Realtime Database (ค่าเซนเซอร์จาก ESP32 ที่ path: washers/{Washer_ID})
  // Firebase Console → Realtime Database → คัดลอก URL มาใส่ (ต้องตรงกับ FIREBASE_DATABASE_URL ใน ESP32)
  static const String rtdbUrl =
      'https://washing-machine-web-default-rtdb.asia-southeast1.firebasedatabase.app';
  static const String rtdbWashers = 'washers';

  // ============================================================
  // โหมดสาธิต (Demo mode) — ย่อเวลาทั้งหมดให้สาธิตจบในไม่กี่นาที
  // ⚠️ ต้องตรงกับ DEMO_MODE ในเฟิร์มแวร์ ESP32 · ปิด (false) ก่อนใช้งานจริง
  // ============================================================
  static const bool demoMode = true;

  // Queue
  static const int maxQueuePerWasher = 5;

  /// เวลามาเริ่มซักเมื่อถึงคิว (จริง 10 นาที · สาธิต 1 นาที)
  static Duration get queueTurn => demoMode ? const Duration(minutes: 1) : const Duration(minutes: 10);
  static int get queueTurnMinutes => queueTurn.inMinutes;

  /// เวลาให้เอาผ้าออกหลังซักเสร็จ ก่อนเริ่มนับเวลาให้คิวถัดไป (จริง 5 นาที · สาธิต 30 วินาที)
  static Duration get clothesRemoveGrace => demoMode ? const Duration(seconds: 30) : const Duration(minutes: 5);

  /// แจ้งเตือนล่วงหน้า "อีก ... จะถึงคิว / จะซักเสร็จ" (จริง 10 นาที · สาธิต 30 วินาที)
  static Duration get notifyAhead => demoMode ? const Duration(seconds: 30) : const Duration(minutes: 10);

  // จำกัดการใช้งานต่อเนื่อง (ดู usage_limit.dart) — ต้องตรงกับ ESP32
  /// ซักต่อเนื่องได้ไม่เกิน (จริง 5 ชม. · สาธิต 3 นาที)
  static Duration get maxContinuous => demoMode ? const Duration(minutes: 3) : const Duration(hours: 5);

  /// พักเครื่อง / ว่างติดกันเท่านี้ = เริ่มนับใหม่ (จริง 30 นาที · สาธิต 1 นาที)
  static Duration get rest => demoMode ? const Duration(minutes: 1) : const Duration(minutes: 30);

  /// แสดงระยะเวลาเป็นข้อความสั้น เช่น "5 ชม." "30 นาที" "45 วินาที"
  static String durationLabel(Duration d, {bool thai = true}) {
    if (d.inSeconds < 60) return thai ? '${d.inSeconds} วินาที' : '${d.inSeconds} sec';
    if (d.inMinutes < 60 || d.inMinutes % 60 != 0) return thai ? '${d.inMinutes} นาที' : '${d.inMinutes} min';
    return thai ? '${d.inHours} ชม.' : '${d.inHours} h';
  }

  // QUEUE.Queue_status (number)
  // ---- Washer_status (number) ----
  // 0 ว่าง · 1 กำลังซัก · 2 ปิดปรับปรุง · 3 ขาดการเชื่อมต่อ
  static const int washerReady = 0;
  static const int washerBusy = 1;
  static const int washerMaintenance = 2;
  static const int washerOffline = 3;

  /// แปลง Washer_status เป็นตัวเลข — รับได้ทั้ง 1, "1" และค่าเก่า "busy" (ช่วงย้ายข้อมูล / WebApp เขียน string)
  static int washerStatusOf(dynamic value) {
    if (value is num) return value.toInt();
    if (value is String) {
      final n = int.tryParse(value.trim());
      if (n != null) return n;
      switch (value.trim()) {
        case 'busy':
          return washerBusy;
        case 'maintenance':
          return washerMaintenance;
        case 'offline':
          return washerOffline;
      }
    }
    return washerReady;
  }

  /// ค่าที่หมายถึง "กำลังซัก" ทุกแบบ — ใช้กับ query whereIn
  static const List<Object> washerBusyValues = [washerBusy, '1', 'busy'];

  static const int queueWaiting = 0;
  static const int queueActive = 1;
  static const int queueExpired = 2;
  static const int queueCancelled = 3;

  /// อ่าน Queue_status เป็นตัวเลข (รองรับข้อมูลเก่าที่ยังเป็น string)
  static int queueStatusOf(dynamic value) {
    if (value is num) return value.toInt();
    switch (value) {
      case 'active':
        return queueActive;
      case 'expired':
        return queueExpired;
      case 'cancelled':
        return queueCancelled;
      default:
        return queueWaiting;
    }
  }
  // ค่าเซนเซอร์ใน RTDB เก่ากว่านี้ = ESP32 ไม่ได้ส่งข้อมูล
  static const int sensorStaleSeconds = 30;

  // App Colors — ชุดสี A ฟ้าสด + แดดเหลือง · ค่าทั้งหมดอยู่ใน lib/app_tokens.dart
  // ⚠️ primaryColor เป็นสีโหมดสว่าง ถ้าใช้เป็นตัวอักษร/ไอคอน ให้ใช้ primaryTextOf(context)
  //    ถ้าใช้เป็นพื้นที่มีตัวอักษรขาว ให้ใช้ primaryOf(context) — โหมดมืดจะได้สีที่มองเห็น
  static const Color primaryColor = AppColors.primary; // #1769D6
  static const Color accentColor = AppColors.accent; // #0F55B8

  /// พื้นสีหลัก (ปุ่ม/การ์ดเด่น/ที่เลือกอยู่ — บนพื้นนี้ใช้ตัวอักษรขาว)
  static Color primaryOf(BuildContext context) => context.sak.primaryFill;

  /// สีหลักสำหรับตัวอักษร/ไอคอน/เส้นขอบ/พื้นจาง (withValues)
  static Color primaryTextOf(BuildContext context) => context.sak.primaryText;
  static const Color successColor = Color(0xFF22C55E); // Green 500
  static const Color warningColor = Color(0xFFF59E0B); // Amber 500
  static const Color errorColor = Color(0xFFEF4444);   // Red 500
  static const Color offlineColor = Color(0xFF94A3B8); // Slate 400 (Grey)
  
  static const Color backgroundColor = AppColors.background; // #F2F7FD
  static const Color surfaceColor = Colors.white;
  static const Color darkBackgroundColor = AppColors.darkBackground; // #0B1626
  static const Color darkSurfaceColor = AppColors.darkSurface; // #132238

  // Splash / หน้า Loading (ต้องตรงกับ android/app/src/main/res/values*/colors.xml)
  static const Color splashLight = AppColors.primary; // หน้า splash พื้นฟ้าเต็มจอ (mockup 01)
  static const Color splashDark = AppColors.darkPrimaryCard;

  /// เวอร์ชันที่แสดงในหน้า splash — ต้องแก้ให้ตรงกับ `version:` ใน pubspec.yaml เอง (ไม่มี package_info_plus)
  static const String appVersion = '1.0.0';

  // Neutrals
  static const Color ink = AppColors.ink; // #13304F
  static const Color borderLight = AppColors.divider; // #E3EBF5
  static const Color borderDark = AppColors.darkBorder; // #27415F

  // Standard Spacing
  static const double padding = 20.0;
  static const double borderRadius = 20.0;
  static const double cardRadius = AppRadius.card; // 20
  static const double buttonRadius = AppRadius.button; // 14

  static Color borderOf(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? borderDark : borderLight;

  /// Washer_duration (หน่วย "นาที") → วินาที
  /// รองรับทศนิยมไว้ทดสอบ เช่น 0.17 ≈ 10 วินาที, 0.5 = 30 วินาที (ต่ำสุด 5 วินาที)
  static int washDurationSeconds(dynamic value, {int fallbackMinutes = 30}) {
    double? minutes;
    if (value is num) {
      minutes = value.toDouble();
    } else if (value is String) {
      minutes = double.tryParse(value);
    }
    if (minutes == null || minutes <= 0) minutes = fallbackMinutes.toDouble();
    final seconds = (minutes * 60).round();
    return seconds < 5 ? 5 : seconds;
  }

  // Machine Status Configuration
  static const int offlineThresholdMinutes = 2;
}

import 'package:flutter/material.dart';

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
  static const double loadCellEmptyThresholdGrams = 300;

  // Realtime Database (ค่าเซนเซอร์จาก ESP32 ที่ path: washers/{Washer_ID})
  // Firebase Console → Realtime Database → คัดลอก URL มาใส่ (ต้องตรงกับ FIREBASE_DATABASE_URL ใน ESP32)
  static const String rtdbUrl =
      'https://washing-machine-web-default-rtdb.asia-southeast1.firebasedatabase.app';
  static const String rtdbWashers = 'washers';

  // Queue
  static const int maxQueuePerWasher = 5;
  static const int queueTurnMinutes = 10;

  // QUEUE.Queue_status (number)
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

  // App Colors - Professional Clean Theme
  static const Color primaryColor = Color(0xFF0891B2); // Cyan 600
  static const Color accentColor = Color(0xFF22D3EE);  // Cyan 400
  static const Color successColor = Color(0xFF22C55E); // Green 500
  static const Color warningColor = Color(0xFFF59E0B); // Amber 500
  static const Color errorColor = Color(0xFFEF4444);   // Red 500
  static const Color offlineColor = Color(0xFF94A3B8); // Slate 400 (Grey)
  
  static const Color backgroundColor = Color(0xFFF8FAFC); // Slate 50
  static const Color surfaceColor = Colors.white;
  static const Color darkBackgroundColor = Color(0xFF0F172A); // Slate 900
  static const Color darkSurfaceColor = Color(0xFF1E293B);    // Slate 800

  // Splash / หน้า Loading (ต้องตรงกับ android/app/src/main/res/values*/colors.xml)
  static const Color splashLight = Color(0xFFEEF8FB);
  static const Color splashDark = Color(0xFF0F172A);

  // Neutrals
  static const Color ink = Color(0xFF0F172A);             // Slate 900
  static const Color borderLight = Color(0xFFE2E8F0);     // Slate 200
  static const Color borderDark = Color(0xFF334155);      // Slate 700

  // Standard Spacing
  static const double padding = 20.0;
  static const double borderRadius = 20.0;
  static const double cardRadius = 14.0;
  static const double buttonRadius = 12.0;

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

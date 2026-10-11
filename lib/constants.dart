import 'package:flutter/material.dart';

class AppConstants {
  // Firestore Collections
  static const String colUser = 'USER';
  static const String colWasher = 'WASHER';
  static const String colDormitory = 'DORMITORY';
  static const String colUsageHistory = 'USAGE_HISTORY';
  static const String colTopupHistory = 'TOPUP_HISTORY';
  static const String colNotification = 'NOTIFICATION';
  static const String colReport = 'REPORT';
  static const String colQueue = 'QUEUE'; // subcollection of WASHER/{id}

  // Load cell: weight (grams) at or above this means laundry is present
  static const double loadCellEmptyThresholdGrams = 500;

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

  // Machine Status Configuration
  static const int offlineThresholdMinutes = 2;
}

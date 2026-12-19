import 'package:flutter/material.dart';

import 'app_tokens.dart';
import 'constants.dart';

/// ธีมของแอป (light/dark) — ใช้ใน main.dart และหน้า gallery (lib/dev/)
ThemeData buildAppTheme(Brightness brightness) {
  final isDark = brightness == Brightness.dark;
  final tokens = SakTokens.of(brightness);
  final surface = isDark ? AppConstants.darkSurfaceColor : AppConstants.surfaceColor;
  final border = isDark ? AppConstants.borderDark : AppConstants.borderLight;
  // fontFamily ที่ ThemeData → ทุก TextTheme / component ใช้ฟอนต์เดียวกัน
  final base = ThemeData(brightness: brightness, useMaterial3: true, fontFamily: AppConstants.fontFamily);
  final buttonShape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppConstants.buttonRadius));
  const buttonPadding = EdgeInsets.symmetric(horizontal: 18, vertical: 14);
  // ต้องใส่ fontFamily เอง: textStyle ของปุ่มแทนที่ค่า default ทั้งก้อน (ไม่สืบทอดจาก theme)
  const buttonText = TextStyle(fontFamily: AppConstants.fontFamily, fontSize: 15, fontWeight: FontWeight.w600);

  return base.copyWith(
    // ชุดสี A "ฟ้าสด + แดดเหลือง" — light: primary #1769D6 + ตัวอักษรขาว
    // dark: primary สว่าง (#7DB4F5) ให้ตัวอักษร/ไอคอน/TextButton อ่านออกบนพื้นมืด + ตัวอักษรบนมันใช้สีพื้นมืด
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.primary,
      primary: isDark ? AppColors.darkAccent : AppColors.primary,
      onPrimary: isDark ? AppColors.darkBackground : Colors.white,
      secondary: tokens.primaryText,
      surface: surface,
      brightness: brightness,
    ),
    extensions: [tokens],
    scaffoldBackgroundColor: isDark ? AppConstants.darkBackgroundColor : AppConstants.backgroundColor,
    cardColor: surface,
    dividerColor: border,
    splashFactory: InkSparkle.splashFactory,
    // เปลี่ยนหน้าแบบเดียวกันทั้งแอป: หน้าใหม่เลื่อนเข้าจากขวา หน้าเก่าเลื่อนตามเล็กน้อย (ไม่ซ้อนทะลุ)
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: CupertinoPageTransitionsBuilder(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
    }),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppConstants.cardRadius),
        side: BorderSide(color: border),
      ),
    ),
    dividerTheme: DividerThemeData(color: border, thickness: 1, space: 1),
    appBarTheme: AppBarTheme(
      elevation: 0,
      scrolledUnderElevation: 0,
      backgroundColor: Colors.transparent,
      centerTitle: true,
      titleTextStyle: TextStyle(
        fontFamily: AppConstants.fontFamily,
        fontSize: 17,
        fontWeight: FontWeight.w600,
        color: isDark ? Colors.white : AppConstants.ink,
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        elevation: 0,
        backgroundColor: tokens.primaryFill, // dark = accent #0F55B8 + ตัวอักษรขาว (7.0:1)
        foregroundColor: Colors.white,
        padding: buttonPadding,
        shape: buttonShape,
        textStyle: buttonText,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(padding: buttonPadding, shape: buttonShape, textStyle: buttonText),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        padding: buttonPadding,
        shape: buttonShape,
        textStyle: buttonText,
        side: BorderSide(color: border),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(shape: buttonShape, textStyle: buttonText),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppConstants.buttonRadius),
        borderSide: BorderSide(color: border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppConstants.buttonRadius),
        borderSide: BorderSide(color: border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppConstants.buttonRadius),
        borderSide: BorderSide(color: tokens.primaryText, width: 1.5),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppConstants.buttonRadius)),
    ),
  );
}

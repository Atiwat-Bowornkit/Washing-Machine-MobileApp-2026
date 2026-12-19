import 'package:flutter/material.dart';

/// Design tokens กลาง "Clean & Soft" — ดู Docs/Queue/Queue_UI_Plan_Stepper.md ข้อ 5
/// ชุดสี A "ฟ้าสด + แดดเหลือง" (16 ธ.ค. 2026) — ฟ้าเป็นสีหลัก เหลืองเป็นสีอุ่นใช้น้อย (≤ 10% ของจอ)
///
/// - ค่าคงที่ (AppColors / AppText / AppSpace / AppRadius / AppShadow) ใช้ได้ทุกที่
/// - ค่าที่ต่างกันระหว่าง light/dark ให้อ่านผ่าน `context.sak` (ThemeExtension ใน main.dart)
/// - คอนทราสต์ตรวจตาม WCAG AA แล้ว (ภาคผนวก A ในแผน) — text3 ใช้บนพื้นขาว (surface) เท่านั้น
class AppColors {
  AppColors._();

  // ---- แบรนด์ ----
  static const Color primary = Color(0xFF1769D6); // ปุ่มหลัก · การ์ดเด่น · หัวจอ · เมนูที่เลือก (ขาวบนนี้ 5.2:1)
  static const Color accent = Color(0xFF0F55B8); // ลิงก์ · ไอคอน · progress บนพื้นขาว (เข้มกว่า primary ให้อ่านง่าย)
  static const Color soft = Color(0xFFE6F0FC); // ปุ่มรอง · พื้นชิป · กล่องแจ้ง

  // ---- บนการ์ด primary ----
  static const Color onPrimary = Color(0xFFFFFFFF);
  static const Color onPrimaryMuted = Color(0xFFF0F6FF); // ตัวอักษรรองบนพื้นฟ้า (4.8:1 — DCEBFF ได้แค่ 4.3)
  static const Color onPrimaryTrack = Color(0x24FFFFFF); // ราง progress (ขาว 14%)
  static const Color onPrimaryFill = Color(0xFFFFC93C); // แถบ/วงแหวน progress บนพื้นฟ้า = เหลือง (warm)

  // ---- พื้น/ตัวอักษร (light) ----
  static const Color ink = Color(0xFF13304F);
  static const Color text2 = Color(0xFF4A6380);
  static const Color text3 = Color(0xFF566E88); // บนพื้นขาว 5.3:1 · บน background 4.9:1
  static const Color background = Color(0xFFF2F7FD);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color divider = Color(0xFFE3EBF5);
  static const Color ring = Color(0xFFD3DFEC);
  static const Color turnRing = warm; // วงการ์ด "ถึงคิว" (ตกแต่ง คู่กับหัวข้อ + ชิป)

  // ---- สีอุ่น (ใช้น้อย: ถึงคิว · นับถอยหลัง · badge) — ใช้ได้ทั้ง light/dark ----
  static const Color warm = Color(0xFFFFC93C);
  static const Color onWarm = Color(0xFF13304F); // ตัวอักษรบนพื้นเหลือง — ห้ามใช้ขาว
  static const Color highlight = Color(0xFFFFF1BF); // พื้นแถบ "ถึงคิวแล้ว"
  static const Color onHighlight = Color(0xFF7A4B00);

  // ---- dark ----
  static const Color darkBackground = Color(0xFF0B1626);
  static const Color darkSurface = Color(0xFF132238);
  static const Color darkPrimaryCard = Color(0xFF16345C); // การ์ด primary บนพื้นมืด (+ ขอบ darkBorder)
  static const Color darkBorder = Color(0xFF27415F);
  static const Color darkAccent = Color(0xFF7DB4F5); // ตัวอักษร/ไอคอน primary บนพื้นมืด
  static const Color darkInk = Color(0xFFEEF4FB);
  static const Color darkText2 = Color(0xFFC3D2E4);
  static const Color darkText3 = Color(0xFF8FA6C0);

  // ---- สถานะ (Hero A mockup) ----
  static const Color heroDot = Color(0xFF7DE3A0); // จุดเขียวบน Hero (ซัก/เสร็จ)
  static const Color success = Color(0xFF15803D); // ตัวอักษร/ป้าย "ว่าง · ทันที · เสร็จ" (ขาวบนนี้ 5.0:1)
  static const Color successSoft = Color(0xFFDCFCE7); // พื้นป้าย "ว่าง"
  static const Color neutralSoft = Color(0xFFEEF2F7); // พื้นป้าย "ปิด"

  // ---- ไอคอน duotone (assets/svg/icon_*.svg · SakIcon) — เส้น ink + พื้นฟ้าอ่อน + จุดเหลือง 1 จุด ----
  static const Color iconFill = Color(0xFFCFE2FA); // พื้นไอคอนปกติ
  static const Color iconFillActive = Color(0xFFBFD8F7); // พื้นไอคอนแท็บที่เลือก
  static const Color iconFillMuted = neutralSoft; // พื้นไอคอนแท็บที่ไม่เลือก / แจ้งเตือนที่อ่านแล้ว
  static const Color iconDotMuted = Color(0xFFCBD6E2); // จุดของแท็บที่ไม่เลือก
  static const Color iconDotRead = Color(0xFFFFE08A); // จุดของแจ้งเตือนที่อ่านแล้ว

  // ---- อันตราย ----
  static const Color danger = Color(0xFFB91C1C);
  static const Color dangerBorder = Color(0xFFFECACA);
}

/// โทนของชิปสถานะ — ใช้คู่กับไอคอน + ข้อความเสมอ (ไม่สื่อด้วยสีอย่างเดียว)
enum StatusTone { free, washing, warn, maint, offline, step }

class ToneColors {
  final Color background;
  final Color foreground;
  const ToneColors(this.background, this.foreground);
}

/// แบบสีของไอคอน duotone: ปกติ · แท็บที่เลือก · แท็บที่ไม่เลือก · แจ้งเตือนที่อ่านแล้ว · เส้นอย่างเดียว (ดาว "ยังไม่บันทึก")
enum DuoIconVariant { normal, active, inactive, read, outline }

/// สีที่ใช้แทนสีเดิมในไฟล์ SVG ของไอคอน duotone
class DuoIconColors {
  final Color stroke; // แทน #13304F (เส้น + จุดทึบเล็ก)
  final Color fill; // แทน #CFE2FA (พื้นฟ้าอ่อน)
  final Color dot; // แทน #FFC93C (จุดเหลือง)
  final Color inner; // แทน #FFFFFF (ช่องขาวด้านใน เช่น ประตูเครื่องซัก)
  const DuoIconColors({required this.stroke, required this.fill, required this.dot, required this.inner});
}

/// ขนาดตัวอักษร (ฟอนต์มาจาก ThemeData.fontFamily)
class AppText {
  AppText._();
  static const List<FontFeature> tabular = [FontFeature.tabularFigures()];

  /// เฉพาะเลขคิว / นับถอยหลัง
  static const TextStyle display = TextStyle(fontSize: 64, fontWeight: FontWeight.w700, height: 1.0, letterSpacing: -1.2, fontFeatures: tabular);
  static const TextStyle h1 = TextStyle(fontSize: 28, fontWeight: FontWeight.w700, height: 1.2);
  static const TextStyle h2 = TextStyle(fontSize: 22, fontWeight: FontWeight.w700, height: 1.3);
  static const TextStyle title = TextStyle(fontSize: 17, fontWeight: FontWeight.w600, height: 1.4);
  static const TextStyle body = TextStyle(fontSize: 15, fontWeight: FontWeight.w400, height: 1.5);
  static const TextStyle caption = TextStyle(fontSize: 13, fontWeight: FontWeight.w500, height: 1.5);
  static const TextStyle small = TextStyle(fontSize: 12, fontWeight: FontWeight.w500, height: 1.4);
}

class AppSpace {
  AppSpace._();
  static const double xs = 4, sm = 8, md = 12, lg = 16, xl = 20, xxl = 24, xxxl = 32;

  /// ขอบซ้ายขวาของหน้าจอ (จอแคบกว่า 360 ใช้ 16)
  static double gutterOf(BuildContext context) => MediaQuery.sizeOf(context).width < 360 ? 16 : 20;
}

class AppRadius {
  AppRadius._();
  static const double button = 14, tab = 16, card = 20, chip = 999;
}

class AppShadow {
  AppShadow._();
  static const List<BoxShadow> card = [
    BoxShadow(color: Color(0x0A13304F), blurRadius: 2, offset: Offset(0, 1)),
    BoxShadow(color: Color(0x0F13304F), blurRadius: 24, offset: Offset(0, 8)),
  ];

  /// dark mode ไม่ใช้เงา (มองไม่เห็น) — ใช้ขอบแทน
  static List<BoxShadow> cardOf(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? const [] : card;
}

/// ระยะเวลาแอนิเมชัน — คืน Duration.zero เมื่อเปิด "ลดการเคลื่อนไหว" ในเครื่อง
class AppMotion {
  final bool reduce;
  const AppMotion._(this.reduce);

  static AppMotion of(BuildContext context) => AppMotion._(MediaQuery.disableAnimationsOf(context));

  static const Curve curve = Curves.easeOutCubic;
  Duration get short => reduce ? Duration.zero : const Duration(milliseconds: 200);
  Duration get medium => reduce ? Duration.zero : const Duration(milliseconds: 320);
  Duration get pulse => const Duration(milliseconds: 1600);
}

/// ค่าที่ต่างกันระหว่าง light/dark — ลงทะเบียนใน `buildAppTheme` (app_theme.dart)
@immutable
class SakTokens extends ThemeExtension<SakTokens> {
  final Color primaryFill; // พื้นปุ่มหลัก/การ์ดเด่นที่มีตัวอักษรขาว
  final Color primaryText; // ไอคอน/ลิงก์/ตัวเลขเน้น บนพื้นปกติ
  final Color heroCard; // การ์ด primary
  final Color? heroBorder;
  final Color soft;
  final Color onSoft;
  final Color background;
  final Color surface;
  final Color ink;
  final Color text2;
  final Color text3; // บน surface เท่านั้น
  final Color divider;
  final Color ring;
  final bool isDark;

  const SakTokens({
    required this.primaryFill,
    required this.primaryText,
    required this.heroCard,
    required this.heroBorder,
    required this.soft,
    required this.onSoft,
    required this.background,
    required this.surface,
    required this.ink,
    required this.text2,
    required this.text3,
    required this.divider,
    required this.ring,
    required this.isDark,
  });

  static const SakTokens light = SakTokens(
    primaryFill: AppColors.primary,
    primaryText: AppColors.accent,
    heroCard: AppColors.primary,
    heroBorder: null,
    soft: AppColors.soft,
    onSoft: AppColors.accent, // 6.0:1 (primary ได้แค่ 4.5)
    background: AppColors.background,
    surface: AppColors.surface,
    ink: AppColors.ink,
    text2: AppColors.text2,
    text3: AppColors.text3,
    divider: AppColors.divider,
    ring: AppColors.ring,
    isDark: false,
  );

  static const SakTokens dark = SakTokens(
    primaryFill: AppColors.accent,
    primaryText: AppColors.darkAccent,
    heroCard: AppColors.darkPrimaryCard,
    heroBorder: AppColors.darkBorder,
    soft: Color(0x14FFFFFF),
    onSoft: AppColors.darkInk,
    background: AppColors.darkBackground,
    surface: AppColors.darkSurface,
    ink: AppColors.darkInk,
    text2: AppColors.darkText2,
    text3: AppColors.darkText3,
    divider: AppColors.darkBorder,
    ring: Color(0x3DFFFFFF),
    isDark: true,
  );

  static SakTokens of(Brightness b) => b == Brightness.dark ? dark : light;

  /// สีไอคอน duotone (SakIcon) — dark mode ไม่มีใน mockup: เส้นสว่าง + พื้นการ์ดฟ้าเข้ม + จุดเหลืองคงเดิม
  DuoIconColors duoIcon(DuoIconVariant v) {
    if (isDark) {
      return switch (v) {
        DuoIconVariant.normal =>
          const DuoIconColors(stroke: AppColors.darkInk, fill: AppColors.darkPrimaryCard, dot: AppColors.warm, inner: AppColors.darkSurface),
        DuoIconVariant.active =>
          const DuoIconColors(stroke: AppColors.darkAccent, fill: AppColors.darkPrimaryCard, dot: AppColors.warm, inner: AppColors.darkSurface),
        DuoIconVariant.inactive =>
          const DuoIconColors(stroke: AppColors.darkText3, fill: Color(0x14FFFFFF), dot: AppColors.darkBorder, inner: AppColors.darkSurface), // จุดต้องต่างจากเส้น (เหรียญ ฿)
        DuoIconVariant.read =>
          const DuoIconColors(stroke: AppColors.darkText3, fill: Color(0x14FFFFFF), dot: Color(0x99FFC93C), inner: AppColors.darkSurface),
        DuoIconVariant.outline =>
          const DuoIconColors(stroke: AppColors.darkText3, fill: Colors.transparent, dot: Colors.transparent, inner: Colors.transparent),
      };
    }
    return switch (v) {
      DuoIconVariant.normal =>
        const DuoIconColors(stroke: AppColors.ink, fill: AppColors.iconFill, dot: AppColors.warm, inner: AppColors.surface),
      DuoIconVariant.active =>
        const DuoIconColors(stroke: AppColors.primary, fill: AppColors.iconFillActive, dot: AppColors.warm, inner: AppColors.surface),
      DuoIconVariant.inactive =>
        const DuoIconColors(stroke: AppColors.text2, fill: AppColors.iconFillMuted, dot: AppColors.iconDotMuted, inner: AppColors.surface),
      DuoIconVariant.read =>
        const DuoIconColors(stroke: AppColors.text2, fill: AppColors.iconFillMuted, dot: AppColors.iconDotRead, inner: AppColors.surface),
      // mockup ใช้ #8CA0B8 (บนขาว 2.7:1) → ใช้ text3 ให้ผ่าน 3:1 ของ UI component
      DuoIconVariant.outline =>
        const DuoIconColors(stroke: AppColors.text3, fill: Colors.transparent, dot: Colors.transparent, inner: Colors.transparent),
    };
  }

  /// สีชิปสถานะ (ค่าตาม Queue_UI_5_Concepts.html `.c-*`)
  ToneColors tone(StatusTone t) {
    if (isDark) {
      switch (t) {
        case StatusTone.free:
          return const ToneColors(Color(0xFF14532D), Color(0xFFBBF7D0));
        case StatusTone.washing:
          return const ToneColors(AppColors.darkPrimaryCard, AppColors.darkAccent);
        case StatusTone.warn:
          return const ToneColors(Color(0xFF78350F), Color(0xFFFDE68A));
        case StatusTone.maint:
          return const ToneColors(Color(0xFF334155), Color(0xFFCBD5E1));
        case StatusTone.offline:
          return const ToneColors(Color(0xFF7F1D1D), Color(0xFFFECACA));
        case StatusTone.step:
          return const ToneColors(Color(0x14FFFFFF), AppColors.darkAccent);
      }
    }
    switch (t) {
      case StatusTone.free:
        return const ToneColors(Color(0xFFDCFCE7), Color(0xFF166534));
      case StatusTone.washing:
        return const ToneColors(AppColors.soft, AppColors.accent); // info
      case StatusTone.warn:
        return const ToneColors(AppColors.highlight, AppColors.onHighlight); // warning
      case StatusTone.maint:
        return const ToneColors(Color(0xFFF1F5F9), Color(0xFF475569));
      case StatusTone.offline:
        return const ToneColors(Color(0xFFFEE2E2), Color(0xFFB91C1C));
      case StatusTone.step:
        return const ToneColors(AppColors.soft, AppColors.accent);
    }
  }

  @override
  SakTokens copyWith({
    Color? primaryFill,
    Color? primaryText,
    Color? heroCard,
    Color? heroBorder,
    Color? soft,
    Color? onSoft,
    Color? background,
    Color? surface,
    Color? ink,
    Color? text2,
    Color? text3,
    Color? divider,
    Color? ring,
    bool? isDark,
  }) =>
      SakTokens(
        primaryFill: primaryFill ?? this.primaryFill,
        primaryText: primaryText ?? this.primaryText,
        heroCard: heroCard ?? this.heroCard,
        heroBorder: heroBorder ?? this.heroBorder,
        soft: soft ?? this.soft,
        onSoft: onSoft ?? this.onSoft,
        background: background ?? this.background,
        surface: surface ?? this.surface,
        ink: ink ?? this.ink,
        text2: text2 ?? this.text2,
        text3: text3 ?? this.text3,
        divider: divider ?? this.divider,
        ring: ring ?? this.ring,
        isDark: isDark ?? this.isDark,
      );

  @override
  SakTokens lerp(ThemeExtension<SakTokens>? other, double t) {
    if (other is! SakTokens) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    return SakTokens(
      primaryFill: c(primaryFill, other.primaryFill),
      primaryText: c(primaryText, other.primaryText),
      heroCard: c(heroCard, other.heroCard),
      heroBorder: Color.lerp(heroBorder, other.heroBorder, t),
      soft: c(soft, other.soft),
      onSoft: c(onSoft, other.onSoft),
      background: c(background, other.background),
      surface: c(surface, other.surface),
      ink: c(ink, other.ink),
      text2: c(text2, other.text2),
      text3: c(text3, other.text3),
      divider: c(divider, other.divider),
      ring: c(ring, other.ring),
      isDark: t < 0.5 ? isDark : other.isDark,
    );
  }
}

extension SakTokensContext on BuildContext {
  /// token ตามธีมปัจจุบัน (fallback = light ถ้ายังไม่ได้ลงทะเบียน)
  SakTokens get sak => Theme.of(this).extension<SakTokens>() ?? SakTokens.light;
}

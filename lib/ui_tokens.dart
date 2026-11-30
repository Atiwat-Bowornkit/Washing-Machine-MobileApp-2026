import 'dart:async';

import 'package:flutter/material.dart';

import 'app_tokens.dart';

/// สี / เงา / ชิ้นส่วนของดีไซน์ "Clean & Soft" (หน้าคิว · หน้ากำลังซัก)
class UiTokens {
  UiTokens._();

  // ค่ามาจาก app_tokens.dart (แก้สีที่คอนทราสต์ไม่ผ่าน WCAG AA แล้ว · ดูภาคผนวก A ในแผน)
  static const Color navy = AppColors.primary; // การ์ดหลัก · ปุ่มหลัก
  static const Color accent = AppColors.accent; // ไอคอน · ลิงก์ · ขั้นที่ผ่านแล้ว
  static const Color soft = AppColors.soft; // พื้นไอคอน · ปุ่มรอง
  static const Color onNavyMuted = AppColors.onPrimaryMuted; // ตัวอักษรรองบนการ์ดกรมท่า
  static const Color onNavyTrack = AppColors.onPrimaryTrack; // ราง progress บนการ์ดกรมท่า
  static const Color onNavyFill = AppColors.onPrimaryFill; // แถบ progress บนการ์ดกรมท่า
  static const Color background = AppColors.background;
  static const Color text2 = AppColors.text2;
  static const Color text3 = AppColors.text3; // บนพื้นขาวเท่านั้น
  static const Color divider = AppColors.divider;
  static const Color ring = AppColors.ring;

  // สถานะ (ตาม Queue_UI_5_Concepts.html .c-*)
  static const Color turnYellow = AppColors.turnRing; // ขอบการ์ด "ถึงคิว"
  static const Color turnChipBg = Color(0xFFFEF3C7);
  static const Color turnChipText = Color(0xFF92400E); // 6.4:1
  static const Color infoChipBg = Color(0xFFDBEAFE);
  static const Color infoChipText = Color(0xFF1D4ED8); // 5.5:1
  static const Color successChipBg = Color(0xFFDCFCE7);
  static const Color successText = Color(0xFF166534);
  static const Color restChipBg = Color(0xFFFEF3C7); // เดิม #EFE4DF/#8D6E63 = 3.7:1 ไม่ผ่าน
  static const Color rest = Color(0xFF92400E);
  static const Color greyChipBg = Color(0xFFF1F5F9);
  static const Color dangerText = AppColors.danger;
  static const Color dangerBorder = AppColors.dangerBorder;
  static const Color dangerBg = Color(0xFFFEF6F6);

  static const List<BoxShadow> shadow = AppShadow.card;

  static bool isDark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;
  static Color backgroundOf(BuildContext c) => c.sak.background;
  static Color surfaceOf(BuildContext c) => Theme.of(c).cardColor;
  /// ตัวอักษรรอง — ใช้ text2 (#475569) เพราะ text3 บนพื้น #F5F7FA ได้แค่ 4.4:1
  static Color mutedOf(BuildContext c) => isDark(c) ? AppColors.darkText3 : text2;

  /// "07:32"
  static String mmss(int seconds) {
    if (seconds < 0) seconds = 0;
    final h = seconds ~/ 3600;
    final m = (seconds % 3600) ~/ 60;
    final s = seconds % 60;
    final mm = m.toString().padLeft(2, '0');
    final ss = s.toString().padLeft(2, '0');
    return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
  }
}

/// ปุ่มวงกลมขาว 44×44 (ย้อนกลับ / ช่วยเหลือ / แจ้งปัญหา)
class RoundIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  const RoundIconButton({super.key, required this.icon, this.onPressed, this.tooltip});

  @override
  Widget build(BuildContext context) {
    final button = Material(
      color: UiTokens.surfaceOf(context),
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: SizedBox(width: 44, height: 44, child: Icon(icon, size: 22)),
      ),
    );
    return Container(
      decoration: const BoxDecoration(shape: BoxShape.circle, boxShadow: UiTokens.shadow),
      child: tooltip != null ? Tooltip(message: tooltip!, child: button) : button,
    );
  }
}

/// แถบความคืบหน้าโค้งมน
class SoftProgressBar extends StatelessWidget {
  final double value;
  final Color track;
  final Color fill;
  final double height;
  const SoftProgressBar({
    super.key,
    required this.value,
    this.track = UiTokens.onNavyTrack,
    this.fill = UiTokens.onNavyFill,
    this.height = 10,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: SizedBox(
        height: height,
        child: Stack(
          children: [
            Container(color: track),
            FractionallySizedBox(
              widthFactor: value.clamp(0.0, 1.0),
              child: Container(
                decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(999)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// ชิปสถานะ (มุมขวาบนของการ์ด)
class StatusChip extends StatelessWidget {
  final String label;
  final IconData? icon;
  final Color background;
  final Color foreground;
  final bool dot; // จุดสีแทนไอคอน
  const StatusChip({
    super.key,
    required this.label,
    required this.background,
    required this.foreground,
    this.icon,
    this.dot = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dot)
            Container(width: 8, height: 8, decoration: BoxDecoration(color: foreground, shape: BoxShape.circle))
          else if (icon != null)
            Icon(icon, size: 16, color: foreground),
          if (dot || icon != null) const SizedBox(width: 6),
          Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: foreground)),
        ],
      ),
    );
  }
}

/// สร้าง widget ใหม่ทุก 1 วินาที (นับถอยหลัง) · [onDone] เรียกครั้งเดียวเมื่อถึง [until]
class Ticker extends StatefulWidget {
  final Widget Function(BuildContext context, DateTime now) builder;
  final DateTime? until;
  final VoidCallback? onDone;
  const Ticker({super.key, required this.builder, this.until, this.onDone});

  @override
  State<Ticker> createState() => _TickerState();
}

class _TickerState extends State<Ticker> {
  Timer? _timer;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {});
      final until = widget.until;
      if (!_done && until != null && !until.isAfter(DateTime.now())) {
        _done = true;
        widget.onDone?.call();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, DateTime.now());
}

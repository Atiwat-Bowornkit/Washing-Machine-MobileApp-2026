import 'dart:async';

import 'package:flutter/material.dart';

import 'constants.dart';

/// สี / เงา / ชิ้นส่วนของดีไซน์ "Clean & Soft" (หน้าคิว · หน้ากำลังซัก)
class UiTokens {
  UiTokens._();

  static const Color navy = Color(0xFF101725); // การ์ดหลัก · ปุ่มหลัก
  static const Color accent = Color(0xFF204A87); // ไอคอน · ลิงก์ · ขั้นที่ผ่านแล้ว
  static const Color soft = Color(0xFFE9EEF6); // พื้นไอคอน · ปุ่มรอง
  static const Color onNavyMuted = Color(0xFFC9D5E8); // ตัวอักษรรองบนการ์ดกรมท่า
  static const Color onNavyTrack = Color(0x1FFFFFFF); // ราง progress บนการ์ดกรมท่า
  static const Color onNavyFill = Color(0xFF9DB7E0); // แถบ progress บนการ์ดกรมท่า
  static const Color background = Color(0xFFF5F7FA);
  static const Color text2 = Color(0xFF475569);
  static const Color text3 = Color(0xFF64748B);
  static const Color divider = Color(0xFFE8EDF3);
  static const Color ring = Color(0xFFCBD5E1);

  // สถานะ
  static const Color turnYellow = Color(0xFFF2C94C); // ขอบการ์ด "ถึงคิว"
  static const Color turnChipBg = Color(0xFFFBEFC5);
  static const Color turnChipText = Color(0xFF8A5A00);
  static const Color infoChipBg = Color(0xFFDCE8FA);
  static const Color successChipBg = Color(0xFFDCFCE7);
  static const Color successText = Color(0xFF166534);
  static const Color restChipBg = Color(0xFFEFE4DF);
  static const Color rest = Color(0xFF8D6E63);
  static const Color greyChipBg = Color(0xFFF1F5F9);
  static const Color dangerText = Color(0xFFB42318);
  static const Color dangerBorder = Color(0xFFF5C2C0);
  static const Color dangerBg = Color(0xFFFEF6F6);

  static const List<BoxShadow> shadow = [
    BoxShadow(color: Color(0x0A0F172A), blurRadius: 2, offset: Offset(0, 1)),
    BoxShadow(color: Color(0x0F0F172A), blurRadius: 24, offset: Offset(0, 8)),
  ];

  static bool isDark(BuildContext c) => Theme.of(c).brightness == Brightness.dark;
  static Color backgroundOf(BuildContext c) => isDark(c) ? AppConstants.darkBackgroundColor : background;
  static Color surfaceOf(BuildContext c) => Theme.of(c).cardColor;
  static Color mutedOf(BuildContext c) => isDark(c) ? const Color(0xFF94A3B8) : text3;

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

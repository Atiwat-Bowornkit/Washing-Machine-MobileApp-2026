import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'app_tokens.dart';

/// ภาพวาดเส้นหมึก (assets/svg) — ใช้แทน "ไอคอนเส้นในกล่องสีพาสเทล"
/// ดู Docs/UI/CLAUDE_UI_TASK.md Phase 2 · ภาพเป็นแบบ "สติกเกอร์" (พื้นขาว เส้น ink) ทั้ง light/dark
class SakArt {
  SakArt._();

  static const String _dir = 'assets/svg';

  static Widget _svg(String name, double width, double height, String? label) {
    final pic = SvgPicture.asset('$_dir/$name.svg', width: width, height: height, fit: BoxFit.contain);
    return label == null ? ExcludeSemantics(child: pic) : Semantics(label: label, image: true, child: pic);
  }

  /// เครื่องซักผ้า (สัดส่วน 52:60) + ป้ายมุมขวาบน เช่น "05", "10น.", "เสร็จ", "!"
  static Widget washer({
    double size = 40,
    bool water = false,
    String? badge,
    Color badgeColor = AppColors.warm,
    Color badgeTextColor = AppColors.onWarm,
    String? semanticLabel,
  }) {
    final h = size * 60 / 52;
    final art = _svg(water ? 'washer_water' : 'washer', size, h, semanticLabel);
    if (badge == null) return SizedBox(width: size, height: h, child: art);
    return SizedBox(
      width: size,
      height: h,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          art,
          Positioned(right: -8, top: -6, child: CornerBadge(text: badge, color: badgeColor, textColor: badgeTextColor)),
        ],
      ),
    );
  }

  /// เครื่องที่มีผ้า / เครื่องว่าง (หน้า 16)
  static Widget washerClothes({required bool hasClothes, double size = 52, String? semanticLabel}) =>
      _svg(hasClothes ? 'washer_clothes' : 'washer_empty', size, size * 60 / 52, semanticLabel);

  /// เหรียญ ฿ (ตัวอักษร ฿ ซ้อนด้วย Text เพราะ flutter_svg วาดแท็ก `text` ภาษาไทยไม่แน่นอน)
  static Widget coin({double size = 40, String? semanticLabel}) => SizedBox(
        width: size,
        height: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            _svg('coin', size, size, semanticLabel),
            Align(
              alignment: const Alignment(0, -0.05),
              child: ExcludeSemantics(
                child: Text('฿',
                    style: TextStyle(fontSize: size * 16 / 44, fontWeight: FontWeight.w700, color: AppColors.ink, height: 1)),
              ),
            ),
          ],
        ),
      );

  /// ตั๋วคิว (สัดส่วน 50:40) — เลขคิวอยู่ฝั่งขวาของเส้นประ
  static Widget ticket({String? number, double size = 44, String? semanticLabel}) {
    final h = size * 40 / 50;
    return SizedBox(
      width: size,
      height: h,
      child: Stack(
        children: [
          _svg('ticket', size, h, semanticLabel),
          if (number != null)
            Positioned(
              left: size * 17 / 50,
              right: size * 4 / 50,
              top: 0,
              bottom: 0,
              child: Center(
                child: ExcludeSemantics(
                  child: Text(number,
                      maxLines: 1,
                      style: TextStyle(fontSize: size * 16 / 50, fontWeight: FontWeight.w700, color: AppColors.ink, height: 1)),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// ตึกหอพัก — ใช้แทนรูปหอที่ไม่มีภาพ
  static Widget building({double size = 44, String? semanticLabel}) => _svg('building', size, size, semanticLabel);

  /// ตึก + ดาวมุมขวาบน (หอพักที่บันทึก)
  static Widget savedBuilding({double size = 44, String? semanticLabel}) => SizedBox(
        width: size,
        height: size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            _svg('building', size, size, semanticLabel),
            Positioned(right: -size * 0.12, top: -size * 0.12, child: star(size: size * 0.48)),
          ],
        ),
      );

  /// ป้ายรหัสเครื่อง (ปุ่ม "กรอกรหัสเครื่อง")
  static Widget tagCode({double size = 44, String code = '204 105', String? semanticLabel}) => SizedBox(
        width: size,
        height: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            _svg('tag_code', size, size, semanticLabel),
            Transform.rotate(
              angle: -0.1047, // -6°
              child: ExcludeSemantics(
                child: Text(code,
                    style: TextStyle(
                        fontSize: size * 11 / 44,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.5,
                        color: AppColors.ink,
                        height: 1)),
              ),
            ),
          ],
        ),
      );

  static Widget scanPhone({double size = 44, String? semanticLabel}) => _svg('scan_phone', size, size, semanticLabel);

  /// ซองจดหมาย (สัดส่วน 150:118) — หน้า 04
  static Widget envelope({double size = 120, String? semanticLabel}) =>
      _svg('envelope', size, size * 118 / 150, semanticLabel);

  static Widget star({double size = 20, String? semanticLabel}) => _svg('star', size, size, semanticLabel);
}

/// ป้ายมุมภาพ: มุม 6 · ขอบขาว 2 · ตัวอักษร 11/700
class CornerBadge extends StatelessWidget {
  final String text;
  final Color color;
  final Color textColor;
  const CornerBadge({super.key, required this.text, this.color = AppColors.warm, this.textColor = AppColors.onWarm});

  @override
  Widget build(BuildContext context) => Container(
        constraints: const BoxConstraints(minWidth: 22),
        height: 20,
        padding: const EdgeInsets.symmetric(horizontal: 5),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: Colors.white, width: 2),
        ),
        child: Text(text, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: textColor, height: 1.1)),
      );
}

enum MascotPose { wave, happy, clock, confused, sleep }

/// มาสคอตแรคคูน ในวงกลม (ตัดล่าง) — ใช้เฉพาะหน้า 01, 02, 16, 22, 26, 28 หน้าละไม่เกิน 1 ตัว
class Mascot extends StatelessWidget {
  final MascotPose pose;

  /// เส้นผ่านศูนย์กลางวงกลม
  final double size;

  /// ความกว้างตัวมาสคอตเทียบวงกลม (mockup 150/190 ≈ 0.79)
  final double scale;
  final Color background;
  final Color? border;
  final double borderWidth;
  final List<BoxShadow>? shadow;
  final String? semanticLabel;

  const Mascot({
    super.key,
    required this.pose,
    this.size = 120,
    this.scale = 0.79,
    this.background = Colors.white,
    this.border,
    this.borderWidth = 0,
    this.shadow,
    this.semanticLabel,
  });

  /// มาสคอตเปล่า (ไม่มีวงกลม)
  static Widget bare(MascotPose pose, {double width = 120}) => ExcludeSemantics(
        child: SvgPicture.asset('${SakArt._dir}/mascot_${pose.name}.svg', width: width, height: width * 250 / 220),
      );

  @override
  Widget build(BuildContext context) {
    final w = size * scale;
    final circle = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: background,
        border: border == null ? null : Border.all(color: border!, width: borderWidth),
        boxShadow: shadow,
      ),
      child: ClipOval(
        child: Align(
          alignment: Alignment.bottomCenter,
          child: SvgPicture.asset('${SakArt._dir}/mascot_${pose.name}.svg', width: w, height: w * 250 / 220),
        ),
      ),
    );
    return semanticLabel == null
        ? ExcludeSemantics(child: circle)
        : Semantics(label: semanticLabel, image: true, child: ExcludeSemantics(child: circle));
  }
}

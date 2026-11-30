import 'package:flutter/material.dart';

import 'app_tokens.dart';
import 'constants.dart';
import 'step_stack.dart' show SecondTicker, formatMmss;

/// ปุ่มมาตรฐาน "Clean & Soft" — พื้นที่กดสูงอย่างน้อย 44 px ทุกปุ่ม (ปุ่มหลัก 52 · ปุ่มด่วน 60)

ButtonStyle _base({required Color bg, required Color fg, BorderSide? side, double height = 52, double fontSize = 15}) =>
    ButtonStyle(
      minimumSize: WidgetStatePropertyAll(Size(64, height)),
      padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: AppSpace.lg)),
      elevation: const WidgetStatePropertyAll(0),
      shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.button))),
      side: side == null ? null : WidgetStatePropertyAll(side),
      backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? bg.withValues(alpha: 0.45) : bg),
      foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.disabled) ? fg.withValues(alpha: 0.7) : fg),
      overlayColor: WidgetStatePropertyAll(fg.withValues(alpha: 0.08)),
      // ต้องใส่ fontFamily เอง (textStyle ของปุ่มแทนที่ค่า default ทั้งก้อน)
      textStyle: WidgetStatePropertyAll(TextStyle(fontFamily: AppConstants.fontFamily, fontSize: fontSize, fontWeight: FontWeight.w600)),
    );

Widget _label(String text, IconData? icon, bool busy, Color fg) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (busy)
          SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5, color: fg))
        else if (icon != null)
          Icon(icon, size: 20),
        if (busy || icon != null) const SizedBox(width: AppSpace.sm),
        Flexible(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center)),
      ],
    );

/// ปุ่มหลัก (พื้นกรมท่า ตัวอักษรขาว)
class PrimaryButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool busy;
  const PrimaryButton({super.key, required this.label, this.icon, this.onPressed, this.busy = false});

  @override
  Widget build(BuildContext context) {
    final tk = context.sak;
    return SizedBox(
      width: double.infinity,
      child: TextButton(
        style: _base(bg: tk.primaryFill, fg: Colors.white),
        onPressed: busy ? null : onPressed,
        child: _label(label, icon, busy, Colors.white),
      ),
    );
  }
}

/// ปุ่มรอง (พื้น Soft)
class SoftButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  const SoftButton({super.key, required this.label, this.icon, this.onPressed});

  @override
  Widget build(BuildContext context) {
    final tk = context.sak;
    return SizedBox(
      width: double.infinity,
      child: TextButton(style: _base(bg: tk.soft, fg: tk.onSoft), onPressed: onPressed, child: _label(label, icon, false, tk.onSoft)),
    );
  }
}

/// ปุ่มอันตราย (ยกเลิกคิว) — ขาว ขอบแดงอ่อน ตัวแดง
class DangerButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool compact; // ปุ่มรองขนาด 44
  const DangerButton({super.key, required this.label, this.onPressed, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final tk = context.sak;
    final fg = tk.isDark ? const Color(0xFFFCA5A5) : AppColors.danger;
    return SizedBox(
      width: double.infinity,
      child: TextButton(
        style: compact
            ? _base(bg: Colors.transparent, fg: fg, height: 44)
            : _base(
                bg: tk.isDark ? Colors.transparent : tk.surface,
                fg: fg,
                side: BorderSide(color: tk.isDark ? const Color(0x66FCA5A5) : AppColors.dangerBorder),
              ),
        onPressed: onPressed,
        child: _label(label, null, false, fg),
      ),
    );
  }
}

/// ปุ่มด่วน "เริ่มซักผ้า · เหลือ mm:ss" — สูง 60 · วงกระพริบรอบปุ่ม (นิ่งเมื่อเปิดลดการเคลื่อนไหว)
class UrgentButton extends StatefulWidget {
  final String label; // ข้อความก่อนเวลา เช่น "เริ่มซักผ้า"
  final String Function(String mmss)? withTime; // เช่น (t) => 'เริ่มซักผ้า · เหลือ $t'
  final IconData icon;
  final VoidCallback? onPressed;
  final DateTime? until;
  const UrgentButton({super.key, required this.label, this.withTime, this.icon = Icons.play_arrow_rounded, this.onPressed, this.until});

  @override
  State<UrgentButton> createState() => _UrgentButtonState();
}

class _UrgentButtonState extends State<UrgentButton> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 800));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.of(context).reduce) {
      _c.stop();
      _c.value = 0;
    } else if (!_c.isAnimating) {
      _c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tk = context.sak;
    Widget text(String s) => _label(s, widget.icon, false, Colors.white);
    final until = widget.until;
    final label = until == null || widget.withTime == null
        ? text(widget.label)
        : SecondTicker(builder: (_, now) => text(widget.withTime!(formatMmss(until.difference(now).inSeconds))));

    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        final t = Curves.easeInOut.transform(_c.value);
        return DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.button),
            boxShadow: [
              BoxShadow(color: AppColors.accent.withValues(alpha: 0.30 - 0.20 * t), spreadRadius: 4 + 6 * t),
              if (!tk.isDark) const BoxShadow(color: Color(0x59101725), blurRadius: 28, offset: Offset(0, 12)),
            ],
          ),
          child: child,
        );
      },
      child: SizedBox(
        width: double.infinity,
        child: TextButton(
          style: _base(bg: tk.primaryFill, fg: Colors.white, height: 60, fontSize: 17),
          onPressed: widget.onPressed,
          child: label,
        ),
      ),
    );
  }
}

/// ลิงก์ข้อความ (สูง ≥ 44) เช่น "พบปัญหากับเครื่องนี้? แจ้งปัญหา"
class InlineLinkButton extends StatelessWidget {
  final String prefix;
  final String link;
  final VoidCallback onPressed;
  const InlineLinkButton({super.key, this.prefix = '', required this.link, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final tk = context.sak;
    return TextButton(
      style: TextButton.styleFrom(minimumSize: const Size(44, 44), padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm)),
      onPressed: onPressed,
      child: Text.rich(
        TextSpan(children: [
          TextSpan(text: prefix, style: TextStyle(color: tk.text2, fontWeight: FontWeight.w400)),
          TextSpan(text: link, style: TextStyle(color: tk.primaryText, fontWeight: FontWeight.w600)),
        ]),
        style: AppText.caption,
        textAlign: TextAlign.center,
      ),
    );
  }
}

/// แถบปุ่มติดล่างจอ (+ ไล่สีจางด้านบน ตาม .bottom ในดีไซน์)
class BottomActionBar extends StatelessWidget {
  final List<Widget> children;
  const BottomActionBar({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    final bg = context.sak.background;
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [bg, bg, bg.withValues(alpha: 0)],
          stops: const [0, 0.78, 1],
        ),
      ),
      padding: EdgeInsets.fromLTRB(AppSpace.gutterOf(context), AppSpace.xxl, AppSpace.gutterOf(context), AppSpace.md + MediaQuery.paddingOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(height: AppSpace.sm),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// ปุ่มไอคอนกลม 44×44 (แถบบน: ย้อนกลับ / ช่วยเหลือ / แจ้งปัญหา)
class RoundIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  const RoundIconButton({super.key, required this.icon, this.onPressed, this.tooltip});

  @override
  Widget build(BuildContext context) {
    final tk = context.sak;
    final button = Material(
      color: tk.surface,
      shape: CircleBorder(side: tk.isDark ? BorderSide(color: tk.divider) : BorderSide.none),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: SizedBox(width: 44, height: 44, child: Icon(icon, size: 22, color: tk.ink)),
      ),
    );
    return Container(
      decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: AppShadow.cardOf(context)),
      child: Semantics(
        button: true,
        label: tooltip,
        child: tooltip != null ? Tooltip(message: tooltip!, child: button) : button,
      ),
    );
  }
}

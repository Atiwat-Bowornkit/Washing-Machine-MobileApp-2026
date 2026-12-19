import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'app_provider.dart';
import 'app_tokens.dart';
import 'constants.dart';

/// Component กลางของดีไซน์ "Hero A" — ดู Docs/UI/CLAUDE_UI_TASK.md Phase 3
/// ค่าวัดจาก mockup 390×844 (1 px = 1 logical px)

/// สีพื้น Hero (light = primary · dark = darkPrimaryCard)
Color heroColorOf(BuildContext context) => context.sak.isDark ? AppColors.darkPrimaryCard : AppColors.primary;

List<BoxShadow> _cardShadow(BuildContext context) => context.sak.isDark
    ? const []
    : const [
        BoxShadow(color: Color(0x0D13304F), blurRadius: 2, offset: Offset(0, 1)),
        BoxShadow(color: Color(0x1A13304F), blurRadius: 32, offset: Offset(0, 12)),
      ];

List<BoxShadow> _softShadow(BuildContext context) => context.sak.isDark
    ? const []
    : const [
        BoxShadow(color: Color(0x0A13304F), blurRadius: 2, offset: Offset(0, 1)),
        BoxShadow(color: Color(0x1213304F), blurRadius: 20, offset: Offset(0, 6)),
      ];

// ============================================================
// HeroHeader — พื้นฟ้า มุมล่าง 32 + วงกลมตกแต่ง 2 วง
// ============================================================
class HeroHeader extends StatelessWidget {
  /// ความสูงตาม mockup (ไม่รวมแถบสถานะ — บวกให้เอง)
  final double height;
  final Widget child;
  final EdgeInsets padding;
  final double radius;
  const HeroHeader({
    super.key,
    required this.height,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(20, 16, 20, 0),
    this.radius = 32,
  });

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: ClipRRect(
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(radius)),
        child: Container(
          width: double.infinity,
          height: height + top,
          color: heroColorOf(context),
          child: Stack(
            children: [
              const Positioned(left: -90, bottom: -130, child: _Bubble(size: 280, alpha: 0.09)),
              Positioned(right: -70, top: 50 + top, child: const _Bubble(size: 200, alpha: 0.07)),
              // กว้างเต็ม Hero — ไม่งั้น Stack ให้ constraint หลวม แล้ว Column หดเท่าลูกที่กว้างสุดและชิดซ้าย (ไอคอนไม่อยู่กลาง)
              SizedBox(
                width: double.infinity,
                child: Padding(
                  padding: padding.add(EdgeInsets.only(top: top)),
                  child: DefaultTextStyle.merge(style: const TextStyle(color: Colors.white), child: child),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  final double size;
  final double alpha;
  const _Bubble({required this.size, required this.alpha});
  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: alpha)),
        ),
      );
}

// ============================================================
// HeroPage — โครงหน้า: Hero + เนื้อหาเลื่อนขึ้นทับ Hero + ปุ่มล่าง
// ============================================================
class HeroPage extends StatelessWidget {
  final double heroHeight;
  final Widget hero;
  final EdgeInsets heroPadding;

  /// เนื้อหาเลื่อนขึ้นทับ Hero กี่ px (OverlapCard 40–56 · ห้ามทับข้อความใน Hero)
  final double overlap;
  final List<Widget> children;
  final Widget? bottom;
  final Widget? bottomNavigationBar;
  final Future<void> Function()? onRefresh;
  final EdgeInsets contentPadding;
  const HeroPage({
    super.key,
    required this.heroHeight,
    required this.hero,
    required this.children,
    this.heroPadding = const EdgeInsets.fromLTRB(20, 16, 20, 0),
    this.overlap = 48,
    this.bottom,
    this.bottomNavigationBar,
    this.onRefresh,
    this.contentPadding = const EdgeInsets.only(bottom: 24),
  });

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    Widget scroll = SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      child: Stack(
        children: [
          HeroHeader(height: heroHeight, padding: heroPadding, child: hero),
          Padding(
            padding: EdgeInsets.only(top: top + heroHeight - overlap).add(contentPadding),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
          ),
        ],
      ),
    );
    if (onRefresh != null) scroll = RefreshIndicator(onRefresh: onRefresh!, edgeOffset: top, child: scroll);
    // ซ่อนปุ่มล่าง (BottomCta) ตอนแป้นพิมพ์เปิด ไม่ให้ลอยตามแป้นพิมพ์มาบังช่องกรอก — ปัดลงเพื่อปิดแป้นพิมพ์แล้วปุ่มกลับมา
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Scaffold(
      backgroundColor: context.sak.background,
      body: scroll,
      bottomNavigationBar: (bottom != null && keyboardOpen) ? null : (bottom ?? bottomNavigationBar),
    );
  }
}

// ============================================================
// HeroTopBar / HeroIconButton
// ============================================================
class HeroTopBar extends StatelessWidget {
  final Widget? leading;
  final String? title;
  final Widget? trailing;
  const HeroTopBar({super.key, this.leading, this.title, this.trailing});

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 44,
        child: Row(
          children: [
            leading ?? const SizedBox(width: 44),
            const SizedBox(width: 8),
            Expanded(
              child: title == null
                  ? const SizedBox.shrink()
                  : Text(title!,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: Colors.white)),
            ),
            const SizedBox(width: 8),
            trailing ?? const SizedBox(width: 44),
          ],
        ),
      );
}

class HeroIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final bool badge;
  final String? tooltip;
  final double iconSize;
  const HeroIconButton(this.icon, {super.key, this.onTap, this.badge = false, this.tooltip, this.iconSize = 22});

  /// ปุ่มย้อนกลับมาตรฐาน
  static Widget back(BuildContext context, {VoidCallback? onTap}) {
    final t = Provider.of<AppProvider>(context, listen: false);
    return HeroIconButton(
      Icons.chevron_left_rounded,
      iconSize: 26,
      tooltip: t.translate('ย้อนกลับ', 'Back'),
      onTap: onTap ?? () => Navigator.maybePop(context),
    );
  }

  /// ปุ่มปิด (X)
  static Widget close(BuildContext context, {VoidCallback? onTap}) {
    final t = Provider.of<AppProvider>(context, listen: false);
    return HeroIconButton(
      Icons.close_rounded,
      tooltip: t.translate('ปิด', 'Close'),
      onTap: onTap ?? () => Navigator.maybePop(context),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hero = heroColorOf(context);
    Widget b = Material(
      color: Colors.white.withValues(alpha: 0.14),
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(width: 44, height: 44, child: Icon(icon, size: iconSize, color: Colors.white)),
      ),
    );
    if (badge) {
      b = Stack(clipBehavior: Clip.none, children: [
        b,
        Positioned(
          top: 10,
          right: 11,
          child: IgnorePointer(
            child: Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(
                color: AppColors.warm,
                shape: BoxShape.circle,
                border: Border.all(color: hero, width: 2),
              ),
            ),
          ),
        ),
      ]);
    }
    return Semantics(button: true, label: tooltip, child: tooltip == null ? b : Tooltip(message: tooltip!, child: b));
  }
}

/// ปุ่มข้อความในแถบบนของ Hero (เช่น "อ่านทั้งหมด")
class HeroTextButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  const HeroTextButton(this.label, {super.key, this.onTap});
  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white.withValues(alpha: 0.14),
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minWidth: 44),
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            alignment: Alignment.center,
            child: Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white)),
          ),
        ),
      );
}

// ============================================================
// HeroChip / StatusPill
// ============================================================
class HeroChip extends StatelessWidget {
  final String label;
  final Color dotColor;
  const HeroChip(this.label, {super.key, this.dotColor = AppColors.warm});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(AppRadius.chip)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 8, height: 8, decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle)),
            const SizedBox(width: 6),
            Flexible(
              child: Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white)),
            ),
          ],
        ),
      );
}

/// ป้ายเหลืองบน Hero เช่น "ถ้าจองตอนนี้ ได้คิวที่ 2" / "หลังเติม ฿350.00"
class WarmPill extends StatelessWidget {
  final String text;
  const WarmPill(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(color: AppColors.warm, borderRadius: BorderRadius.circular(AppRadius.chip)),
        child: Text(text, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.onWarm, fontFeatures: AppText.tabular)),
      );
}

class StatusPill extends StatelessWidget {
  final String text;
  final StatusTone tone;
  const StatusPill(this.text, {super.key, required this.tone});

  @override
  Widget build(BuildContext context) {
    // style guide (รอบ 2): ป้ายมุมเต็ม · padding 4/12 · 12/700 · ไม่มีจุดนำหน้า — สีเป็นตัวช่วย ข้อความบอกสถานะเสมอ
    final c = context.sak.tone(tone);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(color: c.background, borderRadius: BorderRadius.circular(AppRadius.chip)),
      child: Text(text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: c.foreground, fontFeatures: AppText.tabular)),
    );
  }
}

// ============================================================
// StepBar4 — จองคิว → รอคิว → ถึงคิว → ซัก
// ============================================================
class StepBar4 extends StatelessWidget {
  /// 0 จองคิว · 1 รอคิว · 2 ถึงคิว · 3 ซัก
  final int current;
  const StepBar4({super.key, required this.current});

  @override
  Widget build(BuildContext context) {
    final t = Provider.of<AppProvider>(context);
    final labels = [
      t.translate('จองคิว', 'Book'),
      t.translate('รอคิว', 'Wait'),
      t.translate('ถึงคิว', 'Your turn'),
      t.translate('ซัก', 'Wash'),
    ];
    return Semantics(
      label: t.translate('ขั้นที่ ${current + 1} จาก 4 · ${labels[current]}', 'Step ${current + 1} of 4 · ${labels[current]}'),
      child: ExcludeSemantics(
        child: Row(
          children: [
            for (var i = 0; i < 4; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      height: 4,
                      decoration: BoxDecoration(
                        color: i < current
                            ? Colors.white
                            : i == current
                                ? AppColors.warm
                                : Colors.white.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(AppRadius.chip),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(labels[i],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: i == current ? FontWeight.w700 : FontWeight.w500,
                          color: i <= current ? Colors.white : AppColors.onPrimaryMuted.withValues(alpha: 0.8),
                        )),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ============================================================
// การ์ด
// ============================================================
/// การ์ดขาวมุม 24 ที่วางทับขอบ Hero (ใช้ใน HeroPage.children ตัวแรก — HeroPage เลื่อนขึ้นให้)
class OverlapCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final EdgeInsets margin;
  const OverlapCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin = const EdgeInsets.symmetric(horizontal: 20),
  });

  @override
  Widget build(BuildContext context) {
    final tk = context.sak;
    return Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: tk.surface,
        borderRadius: BorderRadius.circular(24),
        border: tk.isDark ? Border.all(color: tk.divider) : null,
        boxShadow: _cardShadow(context),
      ),
      child: child,
    );
  }
}

/// การ์ดขาวมุม 24 เงาเบา
class SoftCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final EdgeInsets margin;
  final Color? color;
  final Color? borderColor;
  final double borderWidth;
  final VoidCallback? onTap;
  final double radius;
  const SoftCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin = const EdgeInsets.symmetric(horizontal: 20),
    this.color,
    this.borderColor,
    this.borderWidth = 1,
    this.onTap,
    this.radius = 24,
  });

  @override
  Widget build(BuildContext context) {
    final tk = context.sak;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: borderColor != null
          ? BorderSide(color: borderColor!, width: borderWidth)
          : (tk.isDark ? BorderSide(color: tk.divider) : BorderSide.none),
    );
    return Padding(
      padding: margin,
      child: DecoratedBox(
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(radius), boxShadow: _softShadow(context)),
        child: Material(
          color: color ?? tk.surface,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
        ),
      ),
    );
  }
}

/// หัวข้อการ์ด 15/700
class CardTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const CardTitle(this.text, {super.key, this.trailing});
  @override
  Widget build(BuildContext context) => Row(
        children: [
          Expanded(child: Text(text, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: context.sak.ink))),
          ?trailing,
        ],
      );
}

/// หัวข้อช่องกรอก 13/600 (เหนือช่อง)
class FieldLabel extends StatelessWidget {
  final String text;
  const FieldLabel(this.text, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6, left: 2),
        child: Text(text, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: context.sak.ink)),
      );
}

// ============================================================
// BottomCta — ปุ่มชิดล่างจอ (thumb zone)
// ============================================================
class BottomCta extends StatelessWidget {
  final List<Widget> children;
  const BottomCta({super.key, required this.children});

  @override
  Widget build(BuildContext context) {
    final bg = context.sak.background;
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [bg.withValues(alpha: 0), bg],
          stops: const [0, 0.22],
        ),
      ),
      padding: EdgeInsets.fromLTRB(20, 12, 20, 24 + MediaQuery.paddingOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// ปุ่มขอบ (outline) สูง 52 — ปุ่มรองในหน้า Hero ("กลับหน้าแรก", "บันทึก QR")
class OutlineCtaButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final Color? foreground;
  final Color? borderColor;
  const OutlineCtaButton({super.key, required this.label, this.icon, this.onPressed, this.foreground, this.borderColor});

  @override
  Widget build(BuildContext context) {
    final tk = context.sak;
    final fg = foreground ?? tk.ink;
    return SizedBox(
      height: 52,
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          backgroundColor: tk.surface,
          foregroundColor: fg,
          side: BorderSide(color: borderColor ?? tk.ring),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.button)),
          textStyle: const TextStyle(fontFamily: AppConstants.fontFamily, fontSize: 15, fontWeight: FontWeight.w600),
        ),
        onPressed: onPressed,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[Icon(icon, size: 20), const SizedBox(width: 8)],
            Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis)),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// StatGrid — 3–4 ช่อง คั่นเส้นตั้ง
// ============================================================
class StatItem {
  final String label;
  final String value;
  const StatItem(this.label, this.value);
}

class StatGrid extends StatelessWidget {
  final List<StatItem> items;
  final EdgeInsets margin;
  final bool card;
  const StatGrid({super.key, required this.items, this.margin = const EdgeInsets.symmetric(horizontal: 20), this.card = true});

  @override
  Widget build(BuildContext context) {
    final tk = context.sak;
    final row = IntrinsicHeight(
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) VerticalDivider(width: 1, thickness: 1, color: tk.divider),
            Expanded(
              child: Semantics(
                label: '${items[i].label} ${items[i].value}',
                child: ExcludeSemantics(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(items[i].label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: tk.text2)),
                      const SizedBox(height: 4),
                      Text(items[i].value,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: tk.ink, fontFeatures: AppText.tabular)),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
    if (!card) return row;
    return OverlapCard(margin: margin, padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8), child: row);
  }
}

// ============================================================
// ตัวเลขบน Hero
// ============================================================
class CountdownBig extends StatelessWidget {
  final String text;
  final double fontSize;
  final Color color;
  const CountdownBig(this.text, {super.key, this.fontSize = 64, this.color = AppColors.warm});
  @override
  Widget build(BuildContext context) => Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: fontSize, fontWeight: FontWeight.w700, height: 1.05, color: color, fontFeatures: AppText.tabular, letterSpacing: -1),
      );
}

/// เวลาที่ใช้ซักตัวใหญ่ (หน้า 14/14b): "ใช้เวลาซัก" + **45** (72/700 warm) + "นาที" (26) + บรรทัดเวลาเสร็จ
/// น้อยกว่า 1 นาที (demoMode) แสดงเป็นวินาที ไม่งั้นจะขึ้น "0 นาที"
class BigDuration extends StatelessWidget {
  final int seconds;
  final String label;
  final String? caption;
  const BigDuration({super.key, required this.seconds, required this.label, this.caption});

  @override
  Widget build(BuildContext context) {
    final t = Provider.of<AppProvider>(context);
    final s = seconds < 0 ? 0 : seconds;
    final underMinute = s < 60;
    final value = underMinute ? s : (s / 60).round();
    final unit = underMinute ? t.translate('วินาที', 'sec') : t.translate('นาที', 'min');
    const sub = TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: AppColors.onPrimaryMuted);
    return Semantics(
      container: true,
      label: '$label $value $unit${caption == null ? '' : ' · $caption'}',
      child: ExcludeSemantics(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, textAlign: TextAlign.center, style: sub),
            Text.rich(
              TextSpan(children: [
                TextSpan(text: '$value', style: const TextStyle(fontSize: 72, letterSpacing: -1)),
                TextSpan(text: ' $unit', style: const TextStyle(fontSize: 26)),
              ]),
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w700, height: 1.05, color: AppColors.warm, fontFeatures: AppText.tabular),
            ),
            if (caption != null) Text(caption!, textAlign: TextAlign.center, style: sub),
          ],
        ),
      ),
    );
  }
}

/// ป้ายใต้ตัวเลขบน Hero (หน้า 14/14b) · padding 8/14 · มุม 14 · ไอคอน 16 · 13/600
enum HeroNoteTone {
  /// พื้น highlight ตัวอักษร onHighlight — "เริ่มก่อน HH:MM น. ไม่งั้นคิวจะส่งต่อ…"
  highlight,

  /// พื้นขาว 14% ตัวอักษรขาว — "ไม่ต้องจองคิว ใส่ผ้า ปิดฝา…"
  glass,
}

class HeroNote extends StatelessWidget {
  final IconData icon;
  final String text;
  final HeroNoteTone tone;
  const HeroNote({super.key, required this.icon, required this.text, this.tone = HeroNoteTone.highlight});

  @override
  Widget build(BuildContext context) {
    final hl = tone == HeroNoteTone.highlight;
    final fg = hl ? AppColors.onHighlight : Colors.white;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: hl ? AppColors.highlight : Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(child: Icon(icon, size: 16, color: fg)),
          const SizedBox(width: 8),
          Flexible(
            child: Text(text,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: fg, fontFeatures: AppText.tabular)),
          ),
        ],
      ),
    );
  }
}

/// วงแหวนเวลาซัก 230 · เส้น 12 · ราง ขาว 16% · แถบ warm หัวมน
class HeroRing extends StatelessWidget {
  final double progress;
  final String topLabel;
  final String time;
  final String bottomLabel;
  final double size;
  const HeroRing({
    super.key,
    required this.progress,
    required this.topLabel,
    required this.time,
    required this.bottomLabel,
    this.size = 230,
  });

  @override
  Widget build(BuildContext context) => Semantics(
        label: '$topLabel $time · $bottomLabel',
        child: ExcludeSemantics(
          child: SizedBox(
            width: size,
            height: size,
            child: CustomPaint(
              painter: _RingPainter(progress.clamp(0.0, 1.0)),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(topLabel, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: AppColors.onPrimaryMuted)),
                    Text(time,
                        style: const TextStyle(
                            fontSize: 52, fontWeight: FontWeight.w700, color: Colors.white, height: 1.15, fontFeatures: AppText.tabular)),
                    Text(bottomLabel, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: AppColors.onPrimaryMuted)),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
}

class _RingPainter extends CustomPainter {
  final double progress;
  _RingPainter(this.progress);
  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 12.0;
    final rect = Offset.zero & size;
    final r = rect.deflate(stroke / 2);
    canvas.drawArc(
        r,
        0,
        math.pi * 2,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..color = Colors.white.withValues(alpha: 0.16));
    if (progress > 0) {
      canvas.drawArc(
          r,
          -math.pi / 2,
          math.pi * 2 * progress,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = stroke
            ..strokeCap = StrokeCap.round
            ..color = AppColors.warm);
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.progress != progress;
}

// ============================================================
// HighlightBanner — แถบเหลืองอ่อน "ถึงคิวแล้ว" / ข้อความเตือน
// ============================================================
class HighlightBanner extends StatelessWidget {
  final String text;
  final IconData? icon;
  final String? actionLabel;
  final VoidCallback? onAction;
  const HighlightBanner({super.key, required this.text, this.icon, this.actionLabel, this.onAction});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(color: AppColors.highlight, borderRadius: BorderRadius.circular(20)),
        child: Row(
          children: [
            if (icon != null) ...[Icon(icon, size: 18, color: AppColors.onHighlight), const SizedBox(width: 10)],
            Expanded(
              child: Text(text, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.onHighlight, height: 1.45)),
            ),
            if (actionLabel != null) ...[
              const SizedBox(width: 10),
              SizedBox(
                height: 44,
                child: TextButton(
                  style: TextButton.styleFrom(
                    backgroundColor: AppColors.ink,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    textStyle: const TextStyle(fontFamily: AppConstants.fontFamily, fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                  onPressed: onAction,
                  child: Text(actionLabel!),
                ),
              ),
            ],
          ],
        ),
      );
}

/// บรรทัดข้อความมีไอคอนเล็กนำหน้า (เช่น "เราจะแจ้งเตือนเมื่อใกล้ถึงคิว …")
class InfoLine extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color? iconColor;
  const InfoLine(this.icon, this.text, {super.key, this.iconColor});
  @override
  Widget build(BuildContext context) {
    final tk = context.sak;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: iconColor ?? tk.primaryText),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: TextStyle(fontSize: 13, color: tk.text2, height: 1.45))),
        ],
      ),
    );
  }
}

/// เวลาแบบไทย "HH:MM น." / "HH:MM"
String thaiTime(DateTime t, AppProvider p) {
  final s = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  return p.translate('$s น.', s);
}

import 'dart:async';

import 'package:flutter/material.dart';

import 'app_tokens.dart';
import 'ui_kit.dart';

/// ชิ้นส่วน "การ์ดซ้อนตามขั้นตอน" (แบบ 4) — ดู Docs/Queue/Queue_UI_Plan_Stepper.md ข้อ 4
///
/// StepStack ─┬ ป้าย "ขั้นที่ N จาก 4"
///            ├ DoneStepTab × n (ขั้นที่ผ่านแล้ว)
///            ├ การ์ดหน้า (StepCard) + PeekLayers (ขอบการ์ดขั้นถัดไป)
///            └ บรรทัด "ถัดไป: …"
/// ข้อความทั้งหมดส่งเข้ามาจากหน้าที่เรียกใช้ (รองรับ 2 ภาษา)

// ============================================================
// ข้อมูล
// ============================================================
class DoneStepData {
  final String label;
  final String? time; // จัดรูปแบบแล้ว เช่น "14:02 น."
  const DoneStepData(this.label, [this.time]);
}

enum StepCardTone {
  preview, // ขาว — ยังไม่ผูกมัด (ขั้น 1)
  committed, // กรมท่า — จองแล้ว / กำลังซัก
  action, // กรมท่า + วงเหลือง — ต้องทำเดี๋ยวนี้ (ถึงคิว)
  paused, // ขาว ขอบประ — เดินต่อไม่ได้ (ปิดปรับปรุง / ขาดการเชื่อมต่อ / โหลดไม่สำเร็จ)
}

extension StepCardToneX on StepCardTone {
  bool get onDark => this == StepCardTone.committed || this == StepCardTone.action;
}

// ============================================================
// SecondTicker — rebuild ทุกวินาที (ตรงกับขอบวินาทีของนาฬิกา ไม่ drift)
// ============================================================
class SecondTicker extends StatefulWidget {
  final Widget Function(BuildContext context, DateTime now) builder;
  final DateTime? until;
  final VoidCallback? onDone;
  const SecondTicker({super.key, required this.builder, this.until, this.onDone});

  @override
  State<SecondTicker> createState() => _SecondTickerState();
}

class _SecondTickerState extends State<SecondTicker> {
  Timer? _timer;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  @override
  void didUpdateWidget(covariant SecondTicker old) {
    super.didUpdateWidget(old);
    if (old.until != widget.until) _done = false;
  }

  void _schedule() {
    final now = DateTime.now();
    _timer = Timer(Duration(milliseconds: 1000 - now.millisecond + 5), () {
      if (!mounted) return;
      final until = widget.until;
      if (!_done && until != null && !until.isAfter(DateTime.now())) {
        _done = true;
        widget.onDone?.call();
      }
      setState(() {});
      _schedule();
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

/// "07:32" · "1:02:05"
String formatMmss(int seconds) {
  if (seconds < 0) seconds = 0;
  final h = seconds ~/ 3600;
  final mm = ((seconds % 3600) ~/ 60).toString().padLeft(2, '0');
  final ss = (seconds % 60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
}

// ============================================================
// StepStack
// ============================================================
class StepStack extends StatefulWidget {
  final int current; // 1–4 (ใช้หาทิศทางแอนิเมชัน)
  final String? caption; // "ขั้นที่ 2 จาก 4" / "หยุดชั่วคราว" (null = ไม่แสดง)
  final List<DoneStepData> done;
  final String? compactDoneSeparator; // รวมแถบ ✓ เป็นแถบเดียวเมื่อจอเตี้ย (null = ไม่รวม)
  final Widget front;
  final int peeks; // 0–2
  final bool hintNext; // ขอบการ์ดถัดไปมีเส้นเหลือง (บอกใบ้ "ถึงคิว")
  final String? nextHint;
  final Object contentKey; // เปลี่ยนเนื้อหาในขั้นเดียวกัน → crossfade

  const StepStack({
    super.key,
    required this.current,
    required this.front,
    required this.contentKey,
    this.caption,
    this.done = const [],
    this.compactDoneSeparator = ' · ',
    this.peeks = 0,
    this.hintNext = false,
    this.nextHint,
  });

  @override
  State<StepStack> createState() => _StepStackState();
}

class _StepStackState extends State<StepStack> {
  bool _forward = true;

  @override
  void didUpdateWidget(covariant StepStack old) {
    super.didUpdateWidget(old);
    if (old.current != widget.current) _forward = widget.current > old.current;
  }

  @override
  Widget build(BuildContext context) {
    final tk = context.sak;
    final motion = AppMotion.of(context);
    final short = MediaQuery.sizeOf(context).height < 700;
    final done = widget.done;

    List<Widget> tabs;
    if (short && done.length >= 2 && widget.compactDoneSeparator != null) {
      final text = done.map((d) => d.time == null ? d.label : '${d.label} ${d.time}').join(widget.compactDoneSeparator!);
      tabs = [DoneStepTab(label: text)];
    } else {
      tabs = [
        for (var i = 0; i < done.length; i++) ...[
          if (i > 0) const SizedBox(height: AppSpace.sm),
          DoneStepTab(label: done[i].label, time: done[i].time),
        ],
      ];
    }

    final card = AnimatedSize(
      duration: motion.medium,
      curve: AppMotion.curve,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: motion.short,
        layoutBuilder: (current, previous) => Stack(alignment: Alignment.topCenter, children: [...previous, ?current]),
        child: KeyedSubtree(key: ValueKey(widget.contentKey), child: widget.front),
      ),
    );

    final stack = AnimatedSwitcher(
      duration: motion.medium,
      switchInCurve: AppMotion.curve,
      switchOutCurve: Curves.easeInCubic,
      layoutBuilder: (current, previous) => Stack(alignment: Alignment.topCenter, children: [...previous, ?current]),
      transitionBuilder: (child, animation) {
        final incoming = child.key == ValueKey('step-${widget.current}');
        final dir = _forward ? 1.0 : -1.0;
        final begin = incoming ? Offset(0, 0.06 * dir) : Offset(0, -0.04 * dir);
        Widget w = SlideTransition(position: Tween(begin: begin, end: Offset.zero).animate(animation), child: child);
        if (!incoming) w = ScaleTransition(scale: Tween(begin: 0.96, end: 1.0).animate(animation), child: w);
        return FadeTransition(opacity: animation, child: w);
      },
      child: Column(
        key: ValueKey('step-${widget.current}'),
        children: [
          card,
          PeekLayers(count: widget.peeks, hintNext: widget.hintNext),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.caption != null) ...[
          Semantics(
            header: true,
            child: Text(widget.caption!, style: AppText.caption.copyWith(color: tk.text2)),
          ),
          const SizedBox(height: AppSpace.sm),
        ],
        AnimatedSize(
          duration: motion.medium,
          curve: AppMotion.curve,
          alignment: Alignment.topCenter,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ...tabs,
              if (tabs.isNotEmpty) const SizedBox(height: AppSpace.md),
            ],
          ),
        ),
        stack,
        if (widget.nextHint != null) ...[
          const SizedBox(height: AppSpace.sm),
          Text(widget.nextHint!, textAlign: TextAlign.center, style: AppText.caption.copyWith(color: tk.text2)),
        ],
      ],
    );
  }
}

// ============================================================
// DoneStepTab — ขั้นที่ผ่านแล้ว (พับเก็บ)
// ============================================================
class DoneStepTab extends StatelessWidget {
  final String label;
  final String? time;
  const DoneStepTab({super.key, required this.label, this.time});

  @override
  Widget build(BuildContext context) {
    final tk = context.sak;
    return Semantics(
      label: '✓ $label${time != null ? ' $time' : ''}',
      excludeSemantics: true,
      child: Container(
        constraints: const BoxConstraints(minHeight: 52),
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg, vertical: AppSpace.sm),
        decoration: BoxDecoration(
          color: tk.surface,
          borderRadius: BorderRadius.circular(AppRadius.tab),
          boxShadow: AppShadow.cardOf(context),
          border: tk.isDark ? Border.all(color: tk.divider) : null,
        ),
        child: Row(
          children: [
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(color: tk.primaryText, shape: BoxShape.circle),
              child: Icon(Icons.check_rounded, size: 15, color: tk.isDark ? AppColors.primary : Colors.white),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(label, style: AppText.body.copyWith(fontWeight: FontWeight.w600, color: tk.ink), maxLines: 2, overflow: TextOverflow.ellipsis),
            ),
            if (time != null) ...[
              const SizedBox(width: AppSpace.sm),
              Text(time!, style: AppText.caption.copyWith(color: tk.text3)),
            ],
          ],
        ),
      ),
    );
  }
}

// ============================================================
// StepCard — การ์ดหน้า 4 บทบาท
// ============================================================
class StepCard extends StatelessWidget {
  final StepCardTone tone;
  final Widget? title;
  final Widget? chip;
  final List<Widget> children;
  final double gap;
  const StepCard({super.key, required this.tone, this.title, this.chip, this.children = const [], this.gap = 14});

  @override
  Widget build(BuildContext context) {
    final tk = context.sak;
    final onDark = tone.onDark;
    final BoxDecoration deco;
    switch (tone) {
      case StepCardTone.preview:
      case StepCardTone.paused:
        deco = BoxDecoration(
          color: tk.surface,
          borderRadius: BorderRadius.circular(AppRadius.card),
          boxShadow: AppShadow.cardOf(context),
          border: tk.isDark && tone == StepCardTone.preview ? Border.all(color: tk.divider) : null,
        );
      case StepCardTone.committed:
      case StepCardTone.action:
        deco = BoxDecoration(
          color: tk.heroCard,
          borderRadius: BorderRadius.circular(AppRadius.card),
          border: tk.heroBorder != null && tone == StepCardTone.committed ? Border.all(color: tk.heroBorder!) : null,
          boxShadow: [
            if (tone == StepCardTone.action) const BoxShadow(color: AppColors.turnRing, spreadRadius: 4),
            if (!tk.isDark) const BoxShadow(color: Color(0x38101725), blurRadius: 32, offset: Offset(0, 16)),
          ],
        );
    }

    final header = (title != null || chip != null)
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: DefaultTextStyle.merge(
                  style: TextStyle(color: onDark ? AppColors.onPrimaryMuted : tk.text2),
                  child: title ?? const SizedBox.shrink(),
                ),
              ),
              if (chip != null) ...[const SizedBox(width: AppSpace.sm), chip!],
            ],
          )
        : null;

    Widget content = Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpace.xl),
      decoration: deco,
      child: DefaultTextStyle.merge(
        style: TextStyle(color: onDark ? Colors.white : tk.ink),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ?header,
            for (final c in children) ...[SizedBox(height: gap), c],
          ],
        ),
      ),
    );

    if (tone == StepCardTone.paused) {
      content = CustomPaint(foregroundPainter: _DashedBorder(color: tk.isDark ? Colors.white38 : AppColors.ring), child: content);
    }
    return Semantics(container: true, liveRegion: tone == StepCardTone.action, child: content);
  }
}

class _DashedBorder extends CustomPainter {
  final Color color;
  _DashedBorder({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(AppRadius.card)).deflate(0.75);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (final metric in (Path()..addRRect(rrect)).computeMetrics()) {
      for (double d = 0; d < metric.length; d += 10) {
        canvas.drawPath(metric.extractPath(d, d + 5), paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedBorder old) => old.color != color;
}

/// หัวข้อบนการ์ด: เล็ก (ป้ายขั้น) หรือใหญ่ (ถึงคิว / หยุดชั่วคราว)
class StepCardTitle extends StatelessWidget {
  final String text;
  final bool large;
  final bool onDark;
  const StepCardTitle(this.text, {super.key, this.large = false, this.onDark = false});

  @override
  Widget build(BuildContext context) {
    final tk = context.sak;
    return Semantics(
      header: true,
      child: Text(
        text,
        style: large
            ? AppText.h2.copyWith(color: onDark ? Colors.white : tk.ink)
            : AppText.caption.copyWith(color: onDark ? AppColors.onPrimaryMuted : tk.text2),
      ),
    );
  }
}

// ============================================================
// PeekLayers — ขอบการ์ดขั้นถัดไป
// ============================================================
class PeekLayers extends StatelessWidget {
  final int count;
  final bool hintNext;
  const PeekLayers({super.key, required this.count, this.hintNext = false});

  @override
  Widget build(BuildContext context) {
    if (count <= 0) return const SizedBox.shrink();
    final tk = context.sak;
    Widget layer(int i) {
      final first = i == 0;
      return Transform.translate(
        offset: Offset(0, -2.0 * (i + 1)),
        child: Container(
          height: first ? 14 : 12,
          margin: EdgeInsets.symmetric(horizontal: first ? 14 : 28),
          clipBehavior: Clip.antiAlias,
          alignment: Alignment.topCenter,
          decoration: BoxDecoration(
            color: tk.surface.withValues(alpha: first ? 1 : 0.7),
            borderRadius: const BorderRadius.vertical(bottom: Radius.circular(AppRadius.card)),
            boxShadow: AppShadow.cardOf(context),
            border: tk.isDark ? Border.all(color: tk.divider) : null,
          ),
          // เส้นเหลืองบอกใบ้ว่าขั้นถัดไปคือ "ถึงคิว" (ตกแต่ง)
          child: first && hintNext ? Container(height: 2, color: AppColors.turnRing) : null,
        ),
      );
    }

    return ExcludeSemantics(
      child: Column(children: [for (var i = 0; i < count.clamp(0, 2); i++) layer(i)]),
    );
  }
}

// ============================================================
// StatSplit — คำตอบ 2 วินาที: ซ้าย "คิวที่" | ขวา "ซักได้กี่โมง"
// ============================================================
class StatSplit extends StatelessWidget {
  final String leftLabel;
  final String leftValue;
  final String? leftUnit;
  final String rightLabel;
  final String rightValue;
  final String? rightSub;
  final bool onDark;
  final String? semanticsLabel; // ประโยคเดียวสำหรับ screen reader

  const StatSplit({
    super.key,
    required this.leftLabel,
    required this.leftValue,
    this.leftUnit,
    required this.rightLabel,
    required this.rightValue,
    this.rightSub,
    this.onDark = false,
    this.semanticsLabel,
  });

  @override
  Widget build(BuildContext context) {
    final tk = context.sak;
    final strong = onDark ? Colors.white : tk.ink;
    final muted = onDark ? AppColors.onPrimaryMuted : tk.text3;
    final line = onDark ? AppColors.onPrimaryTrack : tk.divider;

    final row = IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.38),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(leftLabel, style: AppText.caption.copyWith(color: muted)),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(leftValue, style: AppText.display.copyWith(color: strong)),
                      if (leftUnit != null) ...[
                        const SizedBox(width: 4),
                        Text(leftUnit!, style: AppText.body.copyWith(color: muted)),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpace.lg),
          Container(width: 1, color: line),
          const SizedBox(width: AppSpace.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(rightLabel, style: AppText.caption.copyWith(color: muted), maxLines: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(rightValue, style: AppText.h1.copyWith(color: strong, fontFeatures: AppText.tabular)),
                ),
                if (rightSub != null) Text(rightSub!, style: AppText.caption.copyWith(color: muted), maxLines: 2, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
        ],
      ),
    );

    return Semantics(
      label: semanticsLabel ?? '$leftLabel $leftValue${leftUnit != null ? ' $leftUnit' : ''}, $rightLabel $rightValue',
      excludeSemantics: true,
      child: row,
    );
  }
}

// ============================================================
// CountdownText — นับถอยหลังตัวใหญ่ (ประกาศ screen reader ทุก 1 นาที ไม่ใช่ทุกวินาที)
// ============================================================
class CountdownText extends StatelessWidget {
  final DateTime until;
  final TextStyle style;
  final VoidCallback? onDone;
  final String Function(Duration left)? semanticsLabel;
  const CountdownText({super.key, required this.until, required this.style, this.onDone, this.semanticsLabel});

  @override
  Widget build(BuildContext context) {
    return SecondTicker(
      until: until,
      onDone: onDone,
      builder: (context, now) {
        final left = until.difference(now);
        final mins = (left.inSeconds / 60).ceil();
        final minuteLeft = Duration(minutes: mins < 0 ? 0 : mins);
        return Semantics(
          liveRegion: true,
          label: semanticsLabel?.call(minuteLeft) ?? formatMmss(minuteLeft.inSeconds),
          excludeSemantics: true,
          child: FittedBox(fit: BoxFit.scaleDown, child: Text(formatMmss(left.inSeconds), style: style.copyWith(fontFeatures: AppText.tabular))),
        );
      },
    );
  }
}

// ============================================================
// StepProgressBar
// ============================================================
class StepProgressBar extends StatelessWidget {
  final double value;
  final bool onDark;
  final double height;
  const StepProgressBar({super.key, required this.value, this.onDark = false, this.height = 10});

  @override
  Widget build(BuildContext context) {
    final tk = context.sak;
    final v = value.isNaN ? 0.0 : value.clamp(0.0, 1.0);
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.chip),
        child: Container(
          height: height,
          color: onDark ? AppColors.onPrimaryTrack : tk.divider,
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: v,
            child: Container(
              decoration: BoxDecoration(
                color: onDark ? AppColors.onPrimaryFill : tk.primaryText,
                borderRadius: BorderRadius.circular(AppRadius.chip),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================
// NoteRow — ข้อความแจ้ง (บนพื้น Soft หรือบนการ์ดกรมท่า)
// ============================================================
class NoteRow extends StatelessWidget {
  final IconData icon;
  final String text;
  final bool onDark;
  final int maxLines;
  const NoteRow({super.key, required this.icon, required this.text, this.onDark = false, this.maxLines = 2});

  @override
  Widget build(BuildContext context) {
    final tk = context.sak;
    final fg = onDark ? Colors.white : tk.primaryText;
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: onDark ? AppColors.onPrimaryMuted : fg),
        const SizedBox(width: 10),
        Expanded(child: Text(text, maxLines: maxLines, overflow: TextOverflow.ellipsis, style: AppText.caption.copyWith(color: fg))),
      ],
    );
    if (onDark) return row;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(color: tk.soft, borderRadius: BorderRadius.circular(AppRadius.button)),
      child: row,
    );
  }
}

// ============================================================
// StepChip — ชิปสถานะ (ไอคอน + ข้อความเสมอ)
// ============================================================
enum StepChipKind { step, free, washing, rest, maint, offline, turn, full, waitingHead, hurry }

class StepChip extends StatelessWidget {
  final StepChipKind kind;
  final String label;
  const StepChip({super.key, required this.kind, required this.label});

  static (StatusTone, IconData) _style(StepChipKind k) => switch (k) {
        StepChipKind.step => (StatusTone.step, Icons.add_rounded),
        StepChipKind.free => (StatusTone.free, Icons.check_circle_outline_rounded),
        StepChipKind.washing => (StatusTone.washing, Icons.autorenew_rounded),
        StepChipKind.rest => (StatusTone.warn, Icons.coffee_outlined),
        StepChipKind.maint => (StatusTone.maint, Icons.build_outlined),
        StepChipKind.offline => (StatusTone.offline, Icons.wifi_off_rounded),
        StepChipKind.turn => (StatusTone.warn, Icons.notifications_active_outlined),
        StepChipKind.full => (StatusTone.warn, Icons.groups_outlined),
        StepChipKind.waitingHead => (StatusTone.washing, Icons.hourglass_top_rounded),
        StepChipKind.hurry => (StatusTone.offline, Icons.warning_amber_rounded),
      };

  @override
  Widget build(BuildContext context) {
    final (tone, icon) = _style(kind);
    final c = context.sak.tone(tone);
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 6, 12, 6),
      decoration: BoxDecoration(color: c.background, borderRadius: BorderRadius.circular(AppRadius.chip)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: c.foreground),
          const SizedBox(width: 6),
          Flexible(
            child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.caption.copyWith(fontWeight: FontWeight.w600, color: c.foreground, height: 1.2)),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// StackSkeleton — โครงสำรับตอนกำลังโหลด
// ============================================================
class StackSkeleton extends StatelessWidget {
  const StackSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    const content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SkeletonBox(width: 110, height: 14),
        SizedBox(height: AppSpace.md),
        SkeletonBox(height: 220, radius: AppRadius.card),
        SizedBox(height: AppSpace.xl),
        SkeletonBox(height: 72, radius: AppRadius.card),
      ],
    );
    // แสงวิ่ง (shimmer) ปิดเมื่อเปิด "ลดการเคลื่อนไหว"
    return Semantics(
      label: 'กำลังโหลด',
      child: AppMotion.of(context).reduce ? content : const Shimmer(child: content),
    );
  }
}

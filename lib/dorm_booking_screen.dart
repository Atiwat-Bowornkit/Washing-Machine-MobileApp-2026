import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import 'animations.dart';
import 'app_buttons.dart';
import 'app_provider.dart';
import 'app_tokens.dart';
import 'constants.dart';
import 'dorm_booking_service.dart';
import 'dorm_booking_ui.dart';
import 'queue_screen.dart';
import 'step_stack.dart';

/// หน้าจองคิวระดับหอ (เต็มจอ · ขั้นที่ 1 ของสำรับ) — แทน bottom sheet เดิม
///
/// ระบบเลือกเครื่องที่ได้ซักเร็วที่สุดให้ (DormBookingService.preview / book ใช้ตัวเลือกเดียวกัน)
/// จองสำเร็จ → แทนที่หน้านี้ด้วยหน้าคิวของเครื่องที่ได้ (กดย้อนกลับแล้วกลับไปหน้าเดิม)
class DormBookingScreen extends StatefulWidget {
  final String dormId;
  final String dormName;
  const DormBookingScreen({super.key, required this.dormId, required this.dormName});

  @override
  State<DormBookingScreen> createState() => _DormBookingScreenState();
}

class _DormBookingScreenState extends State<DormBookingScreen> {
  final String _uid = FirebaseAuth.instance.currentUser?.uid ?? '';
  int _count = 1;
  bool _booking = false;
  String? _error;
  late Future<BookingPlan> _preview = DormBookingService.preview(widget.dormId, _uid, _count);

  static final _hm = DateFormat('HH:mm');

  void _setCount(int c) {
    HapticFeedback.selectionClick();
    setState(() {
      _count = c;
      _error = null;
      _preview = DormBookingService.preview(widget.dormId, _uid, c);
    });
  }

  void _reload() => setState(() {
        _error = null;
        _preview = DormBookingService.preview(widget.dormId, _uid, _count);
      });

  Future<void> _confirm(AppProvider t) async {
    if (_booking) return;
    setState(() {
      _booking = true;
      _error = null;
    });
    try {
      final result = await DormBookingService.book(widget.dormId, _uid, _count);
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      final first = result.slots.first;
      final msg = result.partial
          ? t.translate('ได้ ${result.slots.length} จาก ${result.requested} เครื่อง (เครื่องอื่นเต็ม)',
              'Got ${result.slots.length} of ${result.requested} machines (others are full)')
          : first.startNow
              ? t.translate('จอง${first.washerName}แล้ว มาเริ่มซักภายใน ${AppConstants.durationLabel(AppConstants.queueTurn)}',
                  'Reserved ${first.washerName}. Start within ${AppConstants.durationLabel(AppConstants.queueTurn, thai: false)}')
              : t.translate('จองคิวสำเร็จ เราจะแจ้งเตือนเมื่อใกล้ถึงคิว', "You're in! We'll notify you before your turn");
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(msg),
        backgroundColor: result.partial ? AppConstants.warningColor : AppConstants.successColor,
      ));
      Navigator.pushReplacement(
        context,
        smoothRoute(QueueScreen(
          washerId: first.washerId,
          washerName: first.washerName,
          dormitoryId: widget.dormId,
          location: first.location,
          price: first.price,
          durationMinutes: first.durationMinutes,
        )),
      );
    } on BookingException catch (e) {
      final p = await _preview.catchError((_) => const BookingPlan(slots: [], requested: 0, alreadyBooked: 0, limit: 0));
      if (mounted) {
        setState(() {
          _error = bookingErrorText(t, e.code, limit: p.limit);
          _booking = false;
          _preview = DormBookingService.preview(widget.dormId, _uid, _count); // แสดงข้อมูลล่าสุด
        });
      }
    } catch (e) {
      debugPrint('book error: $e');
      if (mounted) {
        setState(() {
          _error = bookingErrorText(t, 'other');
          _booking = false;
        });
      }
    }
  }

  String _at(AppProvider t, DateTime d) => t.translate('${_hm.format(d)} น.', _hm.format(d));

  @override
  Widget build(BuildContext context) {
    final t = Provider.of<AppProvider>(context);
    final tk = context.sak;
    final gutter = AppSpace.gutterOf(context);

    return Scaffold(
      backgroundColor: tk.background,
      body: SafeArea(
        bottom: false,
        child: FutureBuilder<BookingPlan>(
          future: _preview,
          builder: (context, snap) {
            final plan = snap.data;
            final loading = snap.connectionState != ConnectionState.done;
            final canBook = !loading && plan != null && plan.slots.isNotEmpty && !_booking;

            return Column(
              children: [
                // แถบบน
                Padding(
                  padding: EdgeInsets.fromLTRB(gutter - 4, 8, gutter - 4, 12),
                  child: Row(
                    children: [
                      RoundIconButton(
                        icon: Icons.chevron_left_rounded,
                        tooltip: t.translate('ย้อนกลับ', 'Back'),
                        onPressed: _booking ? null : () => Navigator.maybePop(context),
                      ),
                      Expanded(
                        child: Text(
                          widget.dormName.isEmpty ? t.translate('จองคิว', 'Book') : t.translate('จองคิว · ${widget.dormName}', 'Book · ${widget.dormName}'),
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.title.copyWith(color: tk.ink),
                        ),
                      ),
                      const SizedBox(width: 44),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(gutter, 4, gutter, AppSpace.xxl),
                    physics: const BouncingScrollPhysics(),
                    children: [
                      StepStack(
                        current: 1,
                        caption: t.translate('ขั้นที่ 1 จาก 4', 'Step 1 of 4'),
                        contentKey: loading ? 'loading' : '${plan?.slots.length}-${snap.hasError}',
                        front: _front(context, t, plan, loading, snap.hasError),
                        peeks: plan != null && plan.slots.isNotEmpty ? 2 : 0,
                        nextHint: t.translate('ถัดไป: รอคิว → ถึงคิว → ซัก', 'Next: wait → your turn → wash'),
                      ),
                      if (plan != null && plan.limit > 1) ...[
                        const SizedBox(height: AppSpace.xl),
                        _CountCard(
                          t: t,
                          count: _count,
                          remaining: plan.remaining,
                          limit: plan.limit,
                          enabled: !_booking,
                          onChanged: _setCount,
                        ),
                      ],
                      const SizedBox(height: AppSpace.lg),
                      _RulesCard(t: t),
                      if (_error != null) ...[
                        const SizedBox(height: AppSpace.lg),
                        _ErrorNote(text: _error!),
                      ],
                    ],
                  ),
                ),
                BottomActionBar(
                  children: [
                    if (!loading && (snap.hasError || plan == null))
                      PrimaryButton(label: t.translate('ลองใหม่', 'Try again'), icon: Icons.refresh_rounded, onPressed: _reload)
                    else
                      PrimaryButton(
                        label: _booking
                            ? t.translate('กำลังจอง...', 'Booking...')
                            : (_count > 1 ? t.translate('ยืนยันจองคิว $_count เครื่อง', 'Book $_count machines') : t.translate('ยืนยันจองคิว', 'Confirm')),
                        icon: Icons.event_available_rounded,
                        busy: _booking,
                        onPressed: canBook ? () => _confirm(t) : null,
                      ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// การ์ดหน้า: คิวที่ได้ + เวลาที่ได้ซัก (คำตอบ 2 วินาที)
  Widget _front(BuildContext context, AppProvider t, BookingPlan? plan, bool loading, bool hasError) {
    final tk = context.sak;
    if (loading) {
      return const StepCard(
        tone: StepCardTone.preview,
        children: [SizedBox(height: 120, child: Center(child: CircularProgressIndicator(strokeWidth: 2.5)))],
      );
    }
    if (hasError || plan == null || plan.slots.isEmpty) {
      final (String text, IconData icon, StatusTone tone) = (hasError || plan == null)
          ? (bookingErrorText(t, 'other'), Icons.cloud_off_rounded, StatusTone.offline)
          : plan.remaining == 0
              ? (bookingErrorText(t, 'limit_reached', limit: plan.limit), Icons.check_circle_outline_rounded, StatusTone.step)
              : (bookingErrorText(t, plan.limit == 0 ? 'no_washer' : 'all_full'), Icons.do_not_disturb_on_outlined, StatusTone.warn);
      final c = tk.tone(tone);
      return StepCard(
        tone: StepCardTone.paused,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(color: c.background, shape: BoxShape.circle),
                child: Icon(icon, color: c.foreground),
              ),
              const SizedBox(width: AppSpace.md),
              Expanded(child: Text(text, style: AppText.body.copyWith(color: tk.ink, fontWeight: FontWeight.w600))),
            ],
          ),
        ],
      );
    }

    final first = plan.slots.first;
    final now = DateTime.now();
    return StepCard(
      tone: StepCardTone.preview,
      title: Align(alignment: Alignment.centerLeft, child: StepChip(kind: StepChipKind.step, label: t.translate('จองคิว', 'Book'))),
      chip: first.startNow
          ? StepChip(kind: StepChipKind.free, label: t.translate('ว่างตอนนี้', 'Free now'))
          : first.restBefore
              ? StepChip(kind: StepChipKind.rest, label: t.translate('รวมพักเครื่อง', 'Incl. rest'))
              : null,
      children: [
        StatSplit(
          leftLabel: t.translate('ถ้าจองตอนนี้ ได้คิวที่', 'Book now, spot'),
          leftValue: '${first.position}',
          rightLabel: t.translate('ซักได้ประมาณ', 'Wash around'),
          rightValue: first.startNow ? t.translate('ตอนนี้', 'Now') : _at(t, first.start.isBefore(now) ? now : first.start),
          rightSub: [
            first.washerName,
            if (first.location.isNotEmpty) first.location,
            if (first.price > 0) '฿${first.price}',
          ].join(' · '),
        ),
        if (first.startNow)
          NoteRow(
            icon: Icons.timer_outlined,
            text: t.translate('มาเริ่มซักภายใน ${AppConstants.durationLabel(AppConstants.queueTurn)} หลังจอง',
                'Start within ${AppConstants.durationLabel(AppConstants.queueTurn, thai: false)} after booking'),
          ),
        // จองหลายเครื่อง: เครื่องถัด ๆ ไป
        for (final s in plan.slots.skip(1)) _SlotRow(slot: s, at: s.startNow ? t.translate('ว่างตอนนี้', 'Free now') : _at(t, s.start), t: t),
        if (plan.partial)
          NoteRow(
            icon: Icons.info_outline_rounded,
            text: t.translate('ว่างแค่ ${plan.slots.length} เครื่อง จะได้เท่าที่ว่าง', 'Only ${plan.slots.length} available — you get what is free'),
          ),
      ],
    );
  }
}

/// เครื่องที่ 2, 3, … ที่จะได้ (กรณีจองหลายเครื่อง)
class _SlotRow extends StatelessWidget {
  final BookingSlot slot;
  final String at;
  final AppProvider t;
  const _SlotRow({required this.slot, required this.at, required this.t});

  @override
  Widget build(BuildContext context) {
    final tk = context.sak;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(color: tk.soft, borderRadius: BorderRadius.circular(AppRadius.button)),
      child: Row(
        children: [
          Icon(Icons.local_laundry_service_rounded, size: 20, color: tk.primaryText),
          const SizedBox(width: 10),
          Expanded(
            child: Text(slot.washerName, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppText.body.copyWith(color: tk.ink, fontWeight: FontWeight.w600)),
          ),
          Text(t.translate('คิวที่ ${slot.position} · $at', 'Spot ${slot.position} · $at'), style: AppText.caption.copyWith(color: tk.text2)),
        ],
      ),
    );
  }
}

/// เลือกจำนวนเครื่อง (จองได้ไม่เกินจำนวนเครื่องที่เปิดใช้ในหอ)
class _CountCard extends StatelessWidget {
  final AppProvider t;
  final int count;
  final int remaining;
  final int limit;
  final bool enabled;
  final ValueChanged<int> onChanged;
  const _CountCard({required this.t, required this.count, required this.remaining, required this.limit, required this.enabled, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final tk = context.sak;
    Widget step(IconData icon, String label, VoidCallback? onTap) => IconButton.outlined(
          tooltip: label,
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          onPressed: onTap,
          icon: Icon(icon, size: 20),
        );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.lg, vertical: AppSpace.md),
      decoration: BoxDecoration(
        color: tk.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        boxShadow: AppShadow.cardOf(context),
        border: tk.isDark ? Border.all(color: tk.divider) : null,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t.translate('จำนวนเครื่อง', 'Machines'), style: AppText.body.copyWith(color: tk.ink, fontWeight: FontWeight.w600)),
                Text(t.translate('จองได้อีก $remaining จาก $limit เครื่อง', '$remaining of $limit left to book'), style: AppText.caption.copyWith(color: tk.text3)),
              ],
            ),
          ),
          step(Icons.remove_rounded, t.translate('ลดจำนวน', 'Fewer'), enabled && count > 1 ? () => onChanged(count - 1) : null),
          Semantics(
            label: t.translate('$count เครื่อง', '$count machines'),
            excludeSemantics: true,
            child: SizedBox(
              width: 44,
              child: Text('$count', textAlign: TextAlign.center, style: AppText.h2.copyWith(color: tk.ink, fontFeatures: AppText.tabular)),
            ),
          ),
          step(Icons.add_rounded, t.translate('เพิ่มจำนวน', 'More'), enabled && count < remaining ? () => onChanged(count + 1) : null),
        ],
      ),
    );
  }
}

/// กติกาการจอง (ข้อความเดิมจาก bottom sheet)
class _RulesCard extends StatelessWidget {
  final AppProvider t;
  const _RulesCard({required this.t});

  @override
  Widget build(BuildContext context) {
    final tk = context.sak;
    final turn = AppConstants.durationLabel(AppConstants.queueTurn);
    final turnEn = AppConstants.durationLabel(AppConstants.queueTurn, thai: false);
    Widget rule(IconData icon, String text) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 18, color: tk.primaryText),
              const SizedBox(width: 10),
              Expanded(child: Text(text, style: AppText.caption.copyWith(color: tk.text2, fontWeight: FontWeight.w400))),
            ],
          ),
        );
    return Container(
      padding: const EdgeInsets.fromLTRB(AppSpace.lg, AppSpace.md, AppSpace.lg, AppSpace.md),
      decoration: BoxDecoration(
        color: tk.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        boxShadow: AppShadow.cardOf(context),
        border: tk.isDark ? Border.all(color: tk.divider) : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t.translate('ก่อนจอง', 'Before you book'), style: AppText.body.copyWith(color: tk.ink, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          rule(Icons.notifications_active_outlined, t.translate('แจ้งเตือนเมื่อใกล้ถึงคิว และเมื่อถึงคิว', "We'll notify you before and when it's your turn")),
          rule(Icons.timer_outlined, t.translate('ถึงคิวแล้วมีเวลา $turn มาเริ่มซัก', 'You have $turnEn to start once it is your turn')),
          rule(Icons.redo_rounded, t.translate('ไม่มาตามเวลา คิวจะถูกส่งต่อให้คนถัดไป', "If you don't show up, your spot passes on")),
          rule(Icons.cancel_outlined, t.translate('ยกเลิกได้ตลอด ไม่เสียเงิน · จ่ายตอนเริ่มซัก', 'Cancel anytime for free · pay when you start')),
        ],
      ),
    );
  }
}

class _ErrorNote extends StatelessWidget {
  final String text;
  const _ErrorNote({required this.text});

  @override
  Widget build(BuildContext context) {
    final c = context.sak.tone(StatusTone.offline);
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(AppSpace.md),
        decoration: BoxDecoration(color: c.background, borderRadius: BorderRadius.circular(AppRadius.button)),
        child: Row(
          children: [
            Icon(Icons.error_outline_rounded, size: 20, color: c.foreground),
            const SizedBox(width: AppSpace.sm),
            Expanded(child: Text(text, style: AppText.caption.copyWith(color: c.foreground))),
          ],
        ),
      ),
    );
  }
}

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
import 'hero_kit.dart';
import 'queue_screen.dart';
import 'sak_art.dart';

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

    return FutureBuilder<BookingPlan>(
      future: _preview,
      builder: (context, snap) {
        final plan = snap.data;
        final loading = snap.connectionState != ConnectionState.done;
        final canBook = !loading && plan != null && plan.slots.isNotEmpty && !_booking;
        final first = (plan != null && plan.slots.isNotEmpty) ? plan.slots.first : null;
        final now = DateTime.now();

        return PopScope(
          canPop: !_booking,
          child: HeroPage(
            heroHeight: 334,
            overlap: 40,
            hero: Column(
              children: [
                HeroTopBar(
                  leading: HeroIconButton.back(context, onTap: _booking ? () {} : null),
                  title: widget.dormName.isEmpty ? t.translate('จองคิว', 'Book') : t.translate('จองคิว · ${widget.dormName}', 'Book · ${widget.dormName}'),
                ),
                const SizedBox(height: 14),
                const StepBar4(current: 0),
                const SizedBox(height: 22),
                if (loading)
                  const Padding(
                    padding: EdgeInsets.only(top: 30),
                    child: SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white)),
                  )
                else if (first == null)
                  Padding(
                    padding: const EdgeInsets.only(top: 18),
                    child: Text(
                      (snap.hasError || plan == null)
                          ? bookingErrorText(t, 'other')
                          : plan.remaining == 0
                              ? bookingErrorText(t, 'limit_reached', limit: plan.limit)
                              : bookingErrorText(t, plan.limit == 0 ? 'no_washer' : 'all_full'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: Colors.white, height: 1.45),
                    ),
                  )
                else ...[
                  Text(t.translate('ซักได้ประมาณ', 'You can wash around'),
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: AppColors.onPrimaryMuted)),
                  const SizedBox(height: 2),
                  CountdownBig(
                    first.startNow ? t.translate('ตอนนี้', 'Now') : _at(t, first.start.isBefore(now) ? now : first.start),
                    fontSize: 52,
                    color: Colors.white,
                  ),
                  const SizedBox(height: 10),
                  WarmPill(
                    first.startNow
                        ? t.translate('มีเครื่องว่าง · มาเริ่มซักภายใน ${AppConstants.durationLabel(AppConstants.queueTurn)}',
                            'Free now · start within ${AppConstants.durationLabel(AppConstants.queueTurn, thai: false)}')
                        : t.translate('ถ้าจองตอนนี้ ได้คิวที่ ${first.position}', 'Book now → spot #${first.position}'),
                  ),
                ],
              ],
            ),
            bottom: BottomCta(children: [
              if (!loading && (snap.hasError || plan == null))
                PrimaryButton(label: t.translate('ลองใหม่', 'Try again'), icon: Icons.refresh_rounded, onPressed: _reload)
              else
                PrimaryButton(
                  label: _booking
                      ? t.translate('กำลังจอง...', 'Booking...')
                      : (_count > 1 ? t.translate('ยืนยันจองคิว $_count เครื่อง', 'Book $_count machines') : t.translate('ยืนยันจองคิว', 'Confirm booking')),
                  busy: _booking,
                  onPressed: canBook ? () => _confirm(t) : null,
                ),
            ]),
            children: [
              if (plan != null && plan.slots.isNotEmpty) ...[
                OverlapCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _CountRow(
                        t: t,
                        count: _count,
                        remaining: plan.remaining,
                        limit: plan.limit,
                        enabled: !_booking && plan.limit > 1,
                        onChanged: _setCount,
                      ),
                      const SizedBox(height: 14),
                      for (final s in plan.slots) ...[
                        _SlotRow(slot: s, at: s.startNow ? t.translate('ว่างตอนนี้', 'Free now') : _at(t, s.start), t: t),
                        if (s != plan.slots.last) const SizedBox(height: 8),
                      ],
                      if (plan.partial) ...[
                        const SizedBox(height: 10),
                        InfoLine(
                          Icons.info_outline_rounded,
                          t.translate('ว่างแค่ ${plan.slots.length} เครื่อง จะได้เท่าที่ว่าง', 'Only ${plan.slots.length} available — you get what is free'),
                        ),
                      ],
                      if (first != null && first.restBefore) ...[
                        const SizedBox(height: 6),
                        InfoLine(Icons.coffee_outlined, t.translate('เวลานี้รวมช่วงพักเครื่องแล้ว', 'This time includes a machine rest')),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 14),
              ] else
                const SizedBox(height: 40),
              _RulesCard(t: t),
              if (_error != null) ...[
                const SizedBox(height: 14),
                Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: _ErrorNote(text: _error!)),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// เครื่องที่จะได้ (พื้น soft · ภาพเครื่อง · คิวที่ · เวลา)
class _SlotRow extends StatelessWidget {
  final BookingSlot slot;
  final String at;
  final AppProvider t;
  const _SlotRow({required this.slot, required this.at, required this.t});

  @override
  Widget build(BuildContext context) {
    final tk = context.sak;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(color: tk.soft, borderRadius: BorderRadius.circular(16)),
      child: Row(
        children: [
          SakArt.washer(size: 30),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(slot.washerName,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: tk.ink)),
                Text(
                  t.translate('คิวที่ ${slot.position} · ระบบเลือกเครื่องที่ได้ซักเร็วสุด', 'Spot ${slot.position} · soonest machine picked for you'),
                  style: TextStyle(fontSize: 12, color: tk.text2, height: 1.4),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(at, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: tk.primaryText, fontFeatures: AppText.tabular)),
        ],
      ),
    );
  }
}

/// เลือกจำนวนเครื่อง (จองได้ไม่เกินจำนวนเครื่องที่เปิดใช้ในหอ)
class _CountRow extends StatelessWidget {
  final AppProvider t;
  final int count;
  final int remaining;
  final int limit;
  final bool enabled;
  final ValueChanged<int> onChanged;
  const _CountRow({required this.t, required this.count, required this.remaining, required this.limit, required this.enabled, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final tk = context.sak;
    Widget step(IconData icon, String label, VoidCallback? onTap, {bool filled = false}) => Semantics(
          button: true,
          label: label,
          child: Material(
            color: filled ? tk.soft : tk.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: filled ? BorderSide.none : BorderSide(color: tk.ring),
            ),
            child: InkWell(
              customBorder: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              onTap: onTap,
              child: SizedBox(
                width: 44,
                height: 44,
                child: Icon(icon, size: 20, color: onTap == null ? tk.text3 : (filled ? tk.onSoft : tk.text2)),
              ),
            ),
          ),
        );
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t.translate('จำนวนเครื่อง', 'Machines'), style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: tk.ink)),
              Text(t.translate('จองได้อีก $remaining จาก $limit เครื่อง', '$remaining of $limit left to book'),
                  style: TextStyle(fontSize: 12, color: tk.text2)),
            ],
          ),
        ),
        step(Icons.remove_rounded, t.translate('ลดจำนวน', 'Fewer'), enabled && count > 1 ? () => onChanged(count - 1) : null),
        Semantics(
          label: t.translate('$count เครื่อง', '$count machines'),
          excludeSemantics: true,
          child: SizedBox(
            width: 76,
            child: Text(t.translate('$count เครื่อง', '$count'),
                textAlign: TextAlign.center, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: tk.ink, fontFeatures: AppText.tabular)),
          ),
        ),
        step(Icons.add_rounded, t.translate('เพิ่มจำนวน', 'More'), enabled && count < remaining ? () => onChanged(count + 1) : null, filled: true),
      ],
    );
  }
}

/// กติกาการจอง — เครื่องหมายถูกสีเขียว
class _RulesCard extends StatelessWidget {
  final AppProvider t;
  const _RulesCard({required this.t});

  @override
  Widget build(BuildContext context) {
    final tk = context.sak;
    final turn = AppConstants.durationLabel(AppConstants.queueTurn);
    final turnEn = AppConstants.durationLabel(AppConstants.queueTurn, thai: false);
    final check = tk.isDark ? tk.tone(StatusTone.free).foreground : AppColors.success;
    Widget rule(String text) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.check_rounded, size: 18, color: check),
              const SizedBox(width: 10),
              Expanded(child: Text(text, style: TextStyle(fontSize: 13, color: tk.text2, height: 1.45))),
            ],
          ),
        );
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CardTitle(t.translate('ก่อนจอง', 'Before you book')),
          const SizedBox(height: 6),
          rule(t.translate('แจ้งเตือนเมื่อใกล้ถึงคิว และเมื่อถึงคิว', "We'll notify you before and when it's your turn")),
          rule(t.translate('ถึงคิวแล้วมีเวลา $turn มาเริ่มซัก ไม่มาตามเวลาคิวจะถูกส่งต่อ',
              'You have $turnEn to start once it is your turn, or your spot passes on')),
          rule(t.translate('ยกเลิกได้ตลอด ไม่เสียเงิน · จ่ายตอนเริ่มซัก', 'Cancel anytime for free · pay when you start')),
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

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import 'animations.dart';
import 'app_provider.dart';
import 'constants.dart';
import 'dorm_booking_service.dart';
import 'dorm_booking_screen.dart';
import 'queue_screen.dart';
import 'queue_service.dart';
import 'usage_limit.dart';

// ============================================================
// ข้อความผลการจอง
// ============================================================
String bookingErrorText(AppProvider t, String code, {int limit = 0}) {
  switch (code) {
    case 'limit_reached':
      return t.translate('คุณจองครบ $limit เครื่องของหอนี้แล้ว', 'You already hold a spot on all $limit machines here');
    case 'all_full':
      return t.translate('คิวเต็มทุกเครื่อง ลองใหม่อีกครั้งภายหลัง', 'Every machine is full. Please try again later');
    case 'no_washer':
      return t.translate('ยังไม่มีเครื่องที่เปิดใช้งานในหอนี้', 'No machines are available in this dormitory');
    case 'contention':
      return t.translate('มีคนจองพร้อมกันหลายคน กรุณาลองอีกครั้ง', 'Many people are booking right now. Please try again');
    default:
      return t.translate('จองคิวไม่สำเร็จ ตรวจสอบอินเทอร์เน็ตแล้วลองใหม่', 'Could not book. Check your connection and try again');
  }
}

// ============================================================
// หน้าจองคิว (เต็มจอ) — lib/dorm_booking_screen.dart
// ============================================================
/// เปิดหน้าจองคิวระดับหอ · จองสำเร็จ → ไปหน้าคิวของเครื่องที่ได้
Future<void> openDormBooking(BuildContext context, {required String dormId, required String dormName}) async {
  if (FirebaseAuth.instance.currentUser == null) return;
  await Navigator.push(context, smoothRoute(DormBookingScreen(dormId: dormId, dormName: dormName)));
}

// ============================================================
// การ์ด "จองคิวซักผ้า" ด้านบนหน้าหอพัก
// ============================================================
class DormBookingCard extends StatelessWidget {
  final String dormId;
  final String dormName;
  final List<QueryDocumentSnapshot> washers; // เครื่องทั้งหมดในหอ (จาก stream ของหน้าหอ)

  const DormBookingCard({super.key, required this.dormId, required this.dormName, required this.washers});

  @override
  Widget build(BuildContext context) {
    final t = Provider.of<AppProvider>(context);
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    final now = DateTime.now();

    final data = washers.map((d) => (d.data() as Map<String, dynamic>?) ?? <String, dynamic>{}).toList();
    final usable = data.where((w) => !DormBookingService.isMaintenance(w) && !DormBookingService.isOffline(w, now)).toList();
    final free = usable
        .where((w) =>
            !DormBookingService.isBusy(w, now) &&
            DormBookingService.queueCountOf(w) == 0 &&
            UsageLimit.restingUntil(w, now) == null)
        .length;
    // เวลาที่เร็วที่สุดที่จะได้ซัก ถ้าจองตอนนี้ (รวมช่วงพักเครื่องแล้ว)
    QueueSlotEstimate? earliest;
    for (final w in usable) {
      final c = DormBookingService.queueCountOf(w);
      if (c >= AppConstants.maxQueuePerWasher) continue;
      final est = UsageLimit.project(w, c + 1, now).last;
      if (earliest == null || est.start.isBefore(earliest.start)) earliest = est;
    }
    final String? earliestText = earliest == null
        ? null
        : earliest.start.difference(now).inMinutes < 1
            ? t.translate('ซักได้ทันที', 'Wash right now')
            : t.translate('ซักได้เร็วสุดประมาณ ${DateFormat('HH:mm').format(earliest.start)} น.${earliest.restBefore ? ' ☕' : ''}',
                'Earliest wash ~${DateFormat('HH:mm').format(earliest.start)}${earliest.restBefore ? ' ☕' : ''}');
    final waiting = usable.fold<int>(0, (s, w) => s + DormBookingService.queueCountOf(w));
    final allFull = usable.isNotEmpty && usable.every((w) => DormBookingService.queueCountOf(w) >= AppConstants.maxQueuePerWasher);
    final limit = DormBookingService.enabledCount(data);
    final ids = washers.map((d) => d.id).toSet();

    return StreamBuilder<List<MyQueueRef>>(
      stream: DormBookingService.watchMyQueues(uid),
      builder: (context, snap) {
        final mine = (snap.data ?? const <MyQueueRef>[]).where((q) => ids.contains(q.washerId)).length;
        final reachedLimit = limit > 0 && mine >= limit;

        final String buttonText;
        final bool enabled;
        if (usable.isEmpty) {
          buttonText = t.translate('ยังไม่มีเครื่องที่เปิดใช้งาน', 'No machine available');
          enabled = false;
        } else if (reachedLimit) {
          buttonText = t.translate('คุณจองครบแล้ว', 'All booked');
          enabled = false;
        } else if (allFull) {
          buttonText = t.translate('คิวเต็มทุกเครื่อง', 'All queues full');
          enabled = false;
        } else {
          buttonText = free > 0 ? t.translate('จองเครื่องว่าง', 'Reserve a free machine') : t.translate('จองคิว', 'Join queue');
          enabled = true;
        }

        return Container(
          margin: const EdgeInsets.only(bottom: 16),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: LinearGradient(
              colors: [AppConstants.primaryTextOf(context).withValues(alpha: 0.14), AppConstants.primaryTextOf(context).withValues(alpha: 0.04)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            border: Border.all(color: AppConstants.primaryTextOf(context).withValues(alpha: 0.22)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(color: AppConstants.primaryOf(context), borderRadius: BorderRadius.circular(12)),
                    child: const Icon(Icons.event_available_rounded, color: Colors.white, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(t.translate('จองคิวซักผ้า', 'Book a washer'),
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                        Text(
                          t.translate('ว่าง $free เครื่อง · รอคิว $waiting คน', '$free free · $waiting waiting'),
                          style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12.5),
                        ),
                        if (earliestText != null && !reachedLimit)
                          Text(
                            earliestText,
                            style: TextStyle(
                                color: AppConstants.primaryTextOf(context), fontSize: 12.5, fontWeight: FontWeight.w600),
                          ),
                      ],
                    ),
                  ),
                  if (mine > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppConstants.primaryTextOf(context).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        t.translate('จองแล้ว $mine/$limit', 'Booked $mine/$limit'),
                        style: TextStyle(color: AppConstants.primaryTextOf(context), fontWeight: FontWeight.w600, fontSize: 12),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: ElevatedButton.icon(
                  onPressed: enabled
                      ? () {
                          HapticFeedback.selectionClick();
                          openDormBooking(context, dormId: dormId, dormName: dormName);
                        }
                      : null,
                  icon: const Icon(Icons.add_task_rounded, size: 20),
                  label: Text(buttonText),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// ============================================================
// "คิวของฉัน" ในหน้าแรก
// ============================================================
class MyQueuesSection extends StatefulWidget {
  const MyQueuesSection({super.key});

  @override
  State<MyQueuesSection> createState() => _MyQueuesSectionState();
}

/// ฟังทุกเครื่องที่ฉันมีคิว (WASHER + QUEUE/{uid}) แล้วเรียงตามเวลาที่จะได้ซัก
class _MyQueuesSectionState extends State<MyQueuesSection> {
  final String? _uid = FirebaseAuth.instance.currentUser?.uid;
  StreamSubscription<List<MyQueueRef>>? _refSub;
  List<MyQueueRef> _refs = const [];
  final Map<String, StreamSubscription> _subs = {};
  final Map<String, Map<String, dynamic>?> _washer = {};
  final Map<String, DocumentSnapshot<Map<String, dynamic>>?> _queue = {};
  Timer? _tick; // อัปเดตเวลา "อีก x นาที" ทุก 30 วิ
  bool _leavingAll = false;

  /// ยกเลิกทุกคิวที่ถืออยู่ (ทุกเครื่อง) — QueueService.leaveAll
  Future<void> _confirmLeaveAll(AppProvider t, int count) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t.translate('ยกเลิกทั้งหมด $count คิว?', 'Cancel all $count spots?')),
        content: Text(t.translate('คิวทุกเครื่องจะถูกยกเลิก และส่งต่อให้คนถัดไป', 'All your spots will be released to the next people')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(t.translate('ไม่ยกเลิก', 'Keep'))),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppConstants.errorColor),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(t.translate('ยกเลิกทั้งหมด', 'Cancel all')),
          ),
        ],
      ),
    );
    final uid = _uid;
    if (ok != true || uid == null || !mounted) return;
    setState(() => _leavingAll = true);
    try {
      final n = await QueueService.leaveAll(uid);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(t.translate('ยกเลิกแล้ว $n คิว', 'Cancelled $n spots')),
          backgroundColor: AppConstants.offlineColor,
        ));
      }
    } catch (e) {
      debugPrint('leaveAll error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(t.translate('ยกเลิกไม่สำเร็จ กรุณาลองใหม่', 'Could not cancel. Please try again')),
          backgroundColor: AppConstants.errorColor,
        ));
      }
    } finally {
      if (mounted) setState(() => _leavingAll = false);
    }
  }

  @override
  void initState() {
    super.initState();
    final uid = _uid;
    if (uid == null) return;
    _refSub = DormBookingService.watchMyQueues(uid).listen((refs) {
      _syncSubs(refs);
      if (mounted) setState(() => _refs = refs);
    });
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  void _syncSubs(List<MyQueueRef> refs) {
    final ids = refs.map((r) => r.washerId).toSet();
    for (final id in _subs.keys.where((k) => !ids.contains(k) && !k.startsWith('q:')).toList()) {
      _subs.remove(id)?.cancel();
      _subs.remove('q:$id')?.cancel();
      _washer.remove(id);
      _queue.remove(id);
    }
    final db = FirebaseFirestore.instance;
    for (final id in ids) {
      if (_subs.containsKey(id)) continue;
      final wRef = db.collection(AppConstants.colWasher).doc(id);
      _subs[id] = wRef.snapshots().listen((d) {
        if (mounted) setState(() => _washer[id] = d.data());
      });
      _subs['q:$id'] = wRef.collection(AppConstants.colQueue).doc(_uid).snapshots().listen((d) {
        // คิวหมดแล้ว (หมดเวลา / ถูกลบ) แต่ USER.Active_queues ยังค้าง → ล้าง key ทิ้ง
        if (!d.exists && !d.metadata.isFromCache) {
          db.collection(AppConstants.colUser).doc(_uid).update({'Active_queues.$id': FieldValue.delete()}).catchError((_) {});
        }
        if (mounted) setState(() => _queue[id] = d);
      });
    }
  }

  @override
  void dispose() {
    _refSub?.cancel();
    for (final s in _subs.values) {
      s.cancel();
    }
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Provider.of<AppProvider>(context);
    final now = DateTime.now();

    final items = <_MyQueueItem>[];
    for (final r in _refs) {
      final w = _washer[r.washerId];
      final q = _queue[r.washerId]?.data();
      if (w == null || q == null) continue;
      final pos = (q['Queue_position'] as num?)?.toInt() ?? 1;
      final active = AppConstants.queueStatusOf(q['Queue_status']) == AppConstants.queueActive;
      final slots = UsageLimit.project(w, pos < 1 ? 1 : pos, now);
      final resting = DormBookingService.isBusy(w, now) ? null : UsageLimit.restingUntil(w, now);
      items.add(_MyQueueItem(
        ref: r,
        washer: w,
        position: pos,
        active: active,
        start: active ? now : slots.last.start,
        restBefore: slots.take(pos < 1 ? 1 : pos).any((s) => s.restBefore),
        restingUntil: resting,
      ));
    }
    if (items.isEmpty) return const SizedBox.shrink();
    // ถึงคิวแล้วขึ้นก่อน แล้วเรียงตามเวลาที่จะได้ซัก
    items.sort((a, b) {
      if (a.active != b.active) return a.active ? -1 : 1;
      return a.start.compareTo(b.start);
    });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 12, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(t.translate('คิวของฉัน', 'My queue'),
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, letterSpacing: -0.2)),
              ),
              if (items.length > 1)
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: AppConstants.errorColor),
                  onPressed: _leavingAll ? null : () => _confirmLeaveAll(t, items.length),
                  icon: _leavingAll
                      ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.clear_all_rounded, size: 18),
                  label: Text(t.translate('ยกเลิกทั้งหมด', 'Cancel all')),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        for (final it in items)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
            child: _MyQueueTile(item: it, t: t),
          ),
      ],
    );
  }
}

class _MyQueueItem {
  final MyQueueRef ref;
  final Map<String, dynamic> washer;
  final int position;
  final bool active;
  final DateTime start; // เวลาที่คาดว่าจะได้ซัก
  final bool restBefore; // มีช่วงพักเครื่องก่อนถึงคิวฉัน
  final DateTime? restingUntil; // เครื่องกำลังพักอยู่ตอนนี้
  const _MyQueueItem({
    required this.ref,
    required this.washer,
    required this.position,
    required this.active,
    required this.start,
    required this.restBefore,
    required this.restingUntil,
  });
}

class _MyQueueTile extends StatelessWidget {
  final _MyQueueItem item;
  final AppProvider t;
  const _MyQueueTile({required this.item, required this.t});

  @override
  Widget build(BuildContext context) {
    final w = item.washer;
    final name = (w['Washer_name'] as String?) ?? 'เครื่องซักผ้า';
    final location = (w['Washer_location'] as String?) ?? '';
    final at = DateFormat('HH:mm').format(item.start);
    const restColor = Color(0xFF8D6E63);

    final Color color;
    final IconData icon;
    final String subtitle;
    if (item.active) {
      color = AppConstants.successColor;
      icon = Icons.celebration_rounded;
      subtitle = t.translate('ถึงคิวแล้ว! ไปเริ่มซักได้เลย', "It's your turn! Go start washing");
    } else if (item.position == 1 && item.restingUntil != null) {
      color = restColor;
      icon = Icons.coffee_rounded;
      final until = DateFormat('HH:mm').format(item.restingUntil!);
      subtitle = t.translate('คิวแรก · เครื่องพักถึง $until น.', 'First · machine resting until $until');
    } else {
      color = AppConstants.primaryTextOf(context);
      icon = Icons.hourglass_top_rounded;
      subtitle = t.translate('คิวที่ ${item.position} · ซักได้ประมาณ $at น.${item.restBefore ? ' ☕' : ''}',
          'Spot #${item.position} · ~$at${item.restBefore ? ' ☕' : ''}');
    }

    return Material(
      color: Theme.of(context).cardColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppConstants.cardRadius),
        side: BorderSide(color: color.withValues(alpha: 0.35)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          final duration = AppConstants.washDurationSeconds(w['Washer_duration']);
          Navigator.push(
            context,
            smoothRoute(QueueScreen(
              washerId: item.ref.washerId,
              washerName: name,
              dormitoryId: item.ref.dormId,
              location: location,
              price: int.tryParse(w['Washer_price']?.toString() ?? '') ?? 0,
              durationMinutes: (duration / 60).ceil(),
            )),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
                child: Icon(icon, color: color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(location.isNotEmpty ? '$name · $location' : name,
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text(subtitle, style: TextStyle(color: color, fontSize: 12.5, fontWeight: FontWeight.w500)),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: Theme.of(context).hintColor),
            ],
          ),
        ),
      ),
    );
  }
}

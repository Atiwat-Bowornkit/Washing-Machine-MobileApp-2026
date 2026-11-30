import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_dashboard/constants.dart';
import 'package:smart_dashboard/queue_view_state.dart';

/// ยืนยันว่าการตัดสินสถานะหน้าคิว (ย้ายมาจาก queue_screen.dart) ให้ผลตามกติกาเดิมครบ 9 สถานะ
void main() {
  final now = DateTime(2026, 11, 30, 14, 0);
  Timestamp ts(Duration d) => Timestamp.fromDate(now.add(d));
  const me = 'me';

  QueueEntry entry(String uid, {int status = 0, Duration? expiresIn, Duration createdAgo = const Duration(minutes: 5)}) =>
      QueueEntry(uid, {
        'Queue_User_ID': uid,
        'Queue_status': status,
        'Queue_created_at': ts(-createdAgo),
        if (expiresIn != null) 'Queue_expires_at': ts(expiresIn),
      });

  QueueViewState run(Map<String, dynamic> washer, [List<QueueEntry> queue = const []]) =>
      QueueViewState.compute(washer: washer, queue: queue, uid: me, now: now);

  Map<String, dynamic> busy() => {'Washer_status': 1, 'Washer_finish_time': ts(const Duration(minutes: 10))};
  const ready = <String, dynamic>{'Washer_status': 0};

  test('(1) เครื่องว่าง ไม่มีคิว → free', () {
    final s = run(ready);
    expect(s.mode, QueueMode.free);
    expect(s.step, 1);
    expect(s.booked, isFalse);
  });

  test('(2) กำลังซัก ยังไม่จอง → canJoin + ETA = เวลาซักเสร็จ', () {
    final s = run(busy());
    expect(s.mode, QueueMode.canJoin);
    expect(s.step, 1);
    expect(s.etaAt, now.add(const Duration(minutes: 10)));
  });

  test('(2) เครื่องว่างแต่มีคิวคนอื่น → canJoin', () {
    expect(run(ready, [entry('a', status: 1, expiresIn: const Duration(minutes: 1))]).mode, QueueMode.canJoin);
  });

  test('(3) คิวครบ ${AppConstants.maxQueuePerWasher} → full', () {
    final q = [for (var i = 0; i < AppConstants.maxQueuePerWasher; i++) entry('u$i')];
    expect(run(busy(), q).mode, QueueMode.full);
  });

  test('(4) อยู่ในคิวที่ 2 → waiting', () {
    final s = run(busy(), [entry('a'), entry(me)]);
    expect(s.mode, QueueMode.waiting);
    expect(s.step, 2);
    expect(s.position, 2);
    expect(s.myDocId, me);
  });

  test('(5) คิวแรก เครื่องยังซัก → next', () {
    final s = run(busy(), [entry(me)]);
    expect(s.mode, QueueMode.next);
    expect(s.step, 2);
    expect(s.position, 1);
  });

  test('(7) ถึงคิว + นับเวลา → myTurnTimed', () {
    final s = run(ready, [entry(me, status: 1, expiresIn: const Duration(minutes: 1))]);
    expect(s.mode, QueueMode.myTurnTimed);
    expect(s.step, 3);
    expect(s.myExpiresAt, now.add(const Duration(minutes: 1)));
  });

  test('(7) ถึงคิว ยังไม่เปิดนับเวลา → myTurn', () {
    expect(run(ready, [entry(me)]).mode, QueueMode.myTurn);
  });

  test('(8) ปิดปรับปรุง ชนะทุกสถานะ (แม้จองไว้)', () {
    final s = run({'Washer_status': 2}, [entry(me)]);
    expect(s.mode, QueueMode.unavailable);
    expect(s.isMaintenance, isTrue);
    expect(s.booked, isTrue);
  });

  test('(8) ขาดการเชื่อมต่อ: status 3 หรือ last_seen เกินกำหนด', () {
    expect(run({'Washer_status': 3}).mode, QueueMode.unavailable);
    final stale = run({
      'Washer_status': 0,
      'Washer_last_seen': ts(Duration(minutes: -AppConstants.offlineThresholdMinutes)),
    });
    expect(stale.mode, QueueMode.unavailable);
    expect(stale.isOffline, isTrue);
  });

  // ใช้ต่อเนื่องครบกำหนด: streak = maxContinuous, รอบละ 1 นาที, เพิ่งจบรอบ 10 วินาทีที่แล้ว
  Map<String, dynamic> tired() => {
        'Washer_status': 0,
        'Washer_duration': 1,
        'Run_streak_seconds': AppConstants.maxContinuous.inSeconds,
        'Last_cycle_end_at': ts(const Duration(seconds: -10)),
      };

  test('(6) เครื่องพัก ยังไม่จอง → resting', () {
    final s = run(tired());
    expect(s.mode, QueueMode.resting);
    expect(s.step, 1);
    expect(s.restUntil, now.add(const Duration(seconds: -10)).add(AppConstants.rest));
  });

  test('(6) เครื่องพัก เราเป็นคิวแรก (ยังไม่ active) → resting ขั้น 2', () {
    final s = run(tired(), [entry(me)]);
    expect(s.mode, QueueMode.resting);
    expect(s.step, 2);
  });

  test('ปิดปรับปรุงชนะพักเครื่อง', () {
    expect(run({...tired(), 'Washer_status': 2}).mode, QueueMode.unavailable);
  });

  test('สถานะ busy ค้าง (เลยเวลาเสร็จแล้ว) → ถือว่าว่าง', () {
    final s = run({'Washer_status': 1, 'Washer_finish_time': ts(const Duration(minutes: -1))});
    expect(s.isBusy, isFalse);
    expect(s.mode, QueueMode.free);
  });

  test('Washer_status แบบ string เดิม ("busy") ยังอ่านได้', () {
    expect(run({'Washer_status': 'busy', 'Washer_finish_time': ts(const Duration(minutes: 5))}).mode, QueueMode.canJoin);
  });
}

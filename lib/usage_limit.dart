import 'package:cloud_firestore/cloud_firestore.dart';

import 'constants.dart';

/// กติกาจำกัดการใช้งานต่อเนื่องของเครื่องซักผ้า
///
/// - นับ "เวลาซักสะสม" (เฉพาะเวลาซักจริง) ของช่วงใช้งานต่อเนื่อง → WASHER.Run_streak_seconds
/// - ถ้าเครื่องว่างติดกัน ≥ 30 นาที → เริ่มนับใหม่ (ถือว่าได้พักแล้ว)
/// - รอบไหนจะทำให้เวลาสะสมเกิน 5 ชม. → ต้องพักเครื่อง 30 นาทีก่อนเริ่มรอบนั้น
///
/// ข้อมูลที่ใช้ (WASHER):
///   Run_streak_seconds : เวลาซักสะสม (รวมรอบปัจจุบันแล้ว — เขียนตอนเริ่มซัก)
///   Last_cycle_end_at  : เวลาจบของรอบล่าสุด (เขียนตอนเริ่มซัก = เวลาที่คาดว่าจะเสร็จ)
///   Washer_duration    : นาทีต่อรอบ
class UsageLimit {
  UsageLimit._();

  static Duration get maxContinuous => AppConstants.maxContinuous;
  static Duration get rest => AppConstants.rest;

  static DateTime? _lastEnd(Map<String, dynamic> w) => (w['Last_cycle_end_at'] as Timestamp?)?.toDate();

  static int _streakSeconds(Map<String, dynamic> w) => (w['Run_streak_seconds'] as num?)?.toInt() ?? 0;

  /// เวลาซักสะสมที่ยังนับอยู่ ณ เวลา [at] (0 ถ้าว่างมาแล้ว ≥ 30 นาที)
  static int effectiveStreak(Map<String, dynamic> w, DateTime at) {
    final lastEnd = _lastEnd(w);
    if (lastEnd == null || !at.isBefore(lastEnd.add(rest))) return 0;
    return _streakSeconds(w);
  }

  static bool _wouldExceed(int streak, int duration) =>
      streak > 0 && streak + duration > maxContinuous.inSeconds;

  /// เครื่องกำลังพักอยู่ถึงเมื่อไร (null = ไม่ได้พัก เริ่มรอบใหม่ได้)
  static DateTime? restingUntil(Map<String, dynamic> w, DateTime now) {
    final lastEnd = _lastEnd(w);
    if (lastEnd == null || lastEnd.isAfter(now)) return null; // ยังซักอยู่ → ไม่ใช่ช่วงพัก
    final duration = AppConstants.washDurationSeconds(w['Washer_duration']);
    if (!_wouldExceed(effectiveStreak(w, now), duration)) return null;
    return lastEnd.add(rest);
  }

  /// ตรวจก่อนเริ่มซัก: คืน null ถ้าเริ่มได้ หรือคืนเวลาที่จะเริ่มได้ (หลังพักเครื่อง)
  static DateTime? blockedUntil(Map<String, dynamic> w, DateTime now) => restingUntil(w, now);

  /// เวลาซักสะสมใหม่ ที่ต้องบันทึกตอนเริ่มรอบนี้
  static int streakAfterStart(Map<String, dynamic> w, DateTime now, int durationSeconds) =>
      effectiveStreak(w, now) + durationSeconds;

  /// ประมาณเวลาเริ่มซักของคิวที่ 1..[count] (รวมเวลาพักเครื่องที่ต้องแทรก)
  /// สมมติว่าแต่ละคนเริ่มต่อกันทันที (ไม่มีช่วงว่างระหว่างรอบ)
  static List<QueueSlotEstimate> project(Map<String, dynamic> w, int count, DateTime now) {
    final duration = AppConstants.washDurationSeconds(w['Washer_duration']);
    final status = AppConstants.washerStatusOf(w['Washer_status']);
    final finish = (w['Washer_finish_time'] as Timestamp?)?.toDate();
    DateTime? lastEnd = _lastEnd(w);
    if (status == AppConstants.washerBusy && finish != null && finish.isAfter(now) && (lastEnd == null || finish.isAfter(lastEnd))) {
      lastEnd = finish;
    }

    var t = now;
    if (lastEnd != null && lastEnd.isAfter(t)) t = lastEnd; // รอรอบปัจจุบันซักเสร็จ
    var streak = (lastEnd != null && t.isBefore(lastEnd.add(rest))) ? _streakSeconds(w) : 0;

    final slots = <QueueSlotEstimate>[];
    for (var i = 0; i < count; i++) {
      var restBefore = false;
      if (_wouldExceed(streak, duration)) {
        final restEnd = (lastEnd ?? t).add(rest);
        if (restEnd.isAfter(t)) t = restEnd;
        streak = 0;
        restBefore = true;
      }
      slots.add(QueueSlotEstimate(start: t, restBefore: restBefore));
      t = t.add(Duration(seconds: duration));
      lastEnd = t;
      streak += duration;
    }
    return slots;
  }
}

class QueueSlotEstimate {
  final DateTime start; // เวลาที่คาดว่าจะเริ่มซักได้
  final bool restBefore; // มีพักเครื่อง 30 นาทีก่อนคิวนี้
  const QueueSlotEstimate({required this.start, required this.restBefore});

  int minutesFrom(DateTime now) {
    final m = start.difference(now).inMinutes;
    return m < 0 ? 0 : m;
  }
}

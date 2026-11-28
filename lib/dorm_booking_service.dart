import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import 'constants.dart';
import 'usage_limit.dart';

/// ข้อผิดพลาดของการจองคิวที่หอ (code ใช้เลือกข้อความแสดงผล)
class BookingException implements Exception {
  /// no_washer     : ไม่มีเครื่องที่เปิดใช้งาน (ปิดปรับปรุง / ออฟไลน์ทั้งหมด)
  /// all_full      : ทุกเครื่องคิวเต็ม หรือคุณจองครบทุกเครื่องที่ว่างแล้ว
  /// limit_reached : จองครบจำนวนเครื่องในหอแล้ว
  /// contention    : มีคนจองพร้อมกันมาก ลองใหม่แล้วยังไม่สำเร็จ
  final String code;
  BookingException(this.code);
  @override
  String toString() => 'BookingException($code)';
}

/// เครื่องที่ระบบเลือกให้ 1 เครื่อง
class BookingSlot {
  final String washerId;
  final String washerName;
  final String location;
  final int price;
  final int durationMinutes;
  final DateTime start; // เวลาที่คาดว่าจะได้ซัก
  final bool startNow; // ได้เครื่องว่าง → เริ่มนับเวลามาเริ่มซักทันที
  final bool restBefore; // ต้องรอพักเครื่องก่อน
  final int position; // ลำดับคิวที่จะได้ (1–5)

  const BookingSlot({
    required this.washerId,
    required this.washerName,
    required this.location,
    required this.price,
    required this.durationMinutes,
    required this.start,
    required this.startNow,
    required this.restBefore,
    required this.position,
  });
}

/// ผลการจอง / ตัวอย่างก่อนจอง
class BookingPlan {
  final List<BookingSlot> slots; // เครื่องที่ได้ (เรียงตามเวลาที่จะได้ซัก)
  final int requested; // จำนวนที่ขอ
  final int alreadyBooked; // จำนวนเครื่องในหอนี้ที่จองไว้แล้ว
  final int limit; // จองได้สูงสุดในหอนี้ (= จำนวนเครื่องที่เปิดใช้)

  const BookingPlan({required this.slots, required this.requested, required this.alreadyBooked, required this.limit});

  int get remaining => max(0, limit - alreadyBooked);
  bool get partial => slots.length < requested;
}

/// ข้อมูลเครื่อง 1 เครื่องที่อ่านมาเพื่อเลือก
class _Candidate {
  final DocumentSnapshot<Map<String, dynamic>> doc;
  final bool myQueueExists;
  _Candidate(this.doc, this.myQueueExists);
  Map<String, dynamic> get data => doc.data() ?? const {};
}

/// จองคิวที่หอ — ระบบเลือกเครื่องที่ได้ซักเร็วที่สุดให้ (ดู Docs/Queue/Queue_Function.md ข้อ 3)
///
/// กันจองพร้อมกัน (Docs/Queue/Queue_Concurrency_Plan.md):
///   L1 transaction อ่านทุกเครื่องในหอ + เลือกเครื่องจากข้อมูลล่าสุด + Queue_count
///   L2 รหัสคิว = User ID (WASHER/{id}/QUEUE/{uid}) → 1 คน 1 คิวต่อเครื่อง
///   L3 USER.Active_queues → จองไม่เกินจำนวนเครื่องในหอ
class DormBookingService {
  DormBookingService._();

  static final FirebaseFirestore _db = FirebaseFirestore.instance;
  static final Random _rand = Random();

  static DocumentReference<Map<String, dynamic>> _washerRef(String id) =>
      _db.collection(AppConstants.colWasher).doc(id);
  static DocumentReference<Map<String, dynamic>> _queueDoc(String washerId, String uid) =>
      _washerRef(washerId).collection(AppConstants.colQueue).doc(uid);
  static DocumentReference<Map<String, dynamic>> _userRef(String uid) =>
      _db.collection(AppConstants.colUser).doc(uid);

  // ------------------------------------------------------------
  // สถานะเครื่อง
  // ------------------------------------------------------------
  static bool isMaintenance(Map<String, dynamic> w) => AppConstants.washerStatusOf(w['Washer_status']) == AppConstants.washerMaintenance;

  static bool isOffline(Map<String, dynamic> w, DateTime now) {
    if (AppConstants.washerStatusOf(w['Washer_status']) == AppConstants.washerOffline) return true;
    final lastSeen = (w['Washer_last_seen'] as Timestamp?)?.toDate();
    return lastSeen != null && now.difference(lastSeen).inMinutes >= AppConstants.offlineThresholdMinutes;
  }

  /// กำลังซักจริง (เลยเวลาเสร็จแล้วแต่สถานะค้าง busy = ถือว่าว่าง)
  static bool isBusy(Map<String, dynamic> w, DateTime now) {
    final finish = (w['Washer_finish_time'] as Timestamp?)?.toDate();
    return AppConstants.washerStatusOf(w['Washer_status']) == AppConstants.washerBusy && (finish == null || finish.isAfter(now));
  }

  static int queueCountOf(Map<String, dynamic> w) => (w['Queue_count'] as num?)?.toInt() ?? 0;

  /// เปิดใช้ในหอ = ไม่ได้ปิดปรับปรุง (ใช้นับสิทธิ์จองต่อคน)
  static int enabledCount(Iterable<Map<String, dynamic>> washers) => washers.where((w) => !isMaintenance(w)).length;

  // ------------------------------------------------------------
  // เลือกเครื่อง (pure function — ใช้ทั้งตัวอย่างก่อนจอง และใน transaction)
  // ------------------------------------------------------------
  static List<BookingSlot> _pick(List<_Candidate> candidates, int want, DateTime now) {
    final options = <(BookingSlot, int)>[]; // (slot, เวลาซักสะสม) ใช้ตัดสินเมื่อเวลาเท่ากัน
    for (final c in candidates) {
      final w = c.data;
      if (c.myQueueExists || isMaintenance(w) || isOffline(w, now)) continue;
      final count = queueCountOf(w);
      if (count >= AppConstants.maxQueuePerWasher) continue;

      final projection = UsageLimit.project(w, count + 1, now);
      final mine = projection.last;
      final resting = UsageLimit.restingUntil(w, now) != null;
      final startNow = count == 0 && !isBusy(w, now) && w['Clothes_detected'] != true && !resting;
      final durationSeconds = AppConstants.washDurationSeconds(w['Washer_duration']);
      options.add((
        BookingSlot(
          washerId: c.doc.id,
          washerName: (w['Washer_name'] as String?) ?? 'เครื่องซักผ้า',
          location: (w['Washer_location'] as String?) ?? '',
          price: int.tryParse(w['Washer_price']?.toString() ?? '') ?? 0,
          durationMinutes: (durationSeconds / 60).ceil(),
          start: startNow ? now : mine.start,
          startNow: startNow,
          restBefore: mine.restBefore,
          position: count + 1,
        ),
        UsageLimit.effectiveStreak(w, now),
      ));
    }
    // เร็วสุดก่อน (ต่างกันไม่ถึง 1 นาทีถือว่าเท่ากัน) → ใช้งานสะสมน้อยกว่าก่อน
    options.sort((a, b) {
      final ta = a.$1.start.millisecondsSinceEpoch ~/ 60000;
      final tb = b.$1.start.millisecondsSinceEpoch ~/ 60000;
      if (ta != tb) return ta.compareTo(tb);
      return a.$2.compareTo(b.$2);
    });
    return options.take(want).map((o) => o.$1).toList();
  }

  static Future<List<String>> _washerIdsInDorm(String dormId) async {
    final snap = await _db.collection(AppConstants.colWasher).where('Dormitory_ID', isEqualTo: dormId).get();
    return snap.docs.map((d) => d.id).toList();
  }

  // ------------------------------------------------------------
  // ตัวอย่างก่อนจอง (แสดงในหน้ายืนยัน — ผลจริงอาจต่างเล็กน้อยถ้ามีคนจองตัดหน้า)
  // ------------------------------------------------------------
  static Future<BookingPlan> preview(String dormId, String uid, int count) async {
    final now = DateTime.now();
    final ids = await _washerIdsInDorm(dormId);
    final docs = await Future.wait(ids.map((id) => _washerRef(id).get()));
    final mine = await Future.wait(ids.map((id) => _queueDoc(id, uid).get()));
    final candidates = [for (var i = 0; i < ids.length; i++) _Candidate(docs[i], mine[i].exists)];
    final limit = enabledCount(candidates.map((c) => c.data));
    final already = mine.where((m) => m.exists).length;
    final want = min(count, max(0, limit - already));
    return BookingPlan(slots: _pick(candidates, want, now), requested: count, alreadyBooked: already, limit: limit);
  }

  // ------------------------------------------------------------
  // จองจริง
  // ------------------------------------------------------------
  /// จองคิว [count] เครื่องในหอ [dormId] — คืนเครื่องที่ได้จริง
  /// ได้ไม่ครบตามที่ขอ = ได้เท่าที่ว่าง (BookingPlan.partial)
  static Future<BookingPlan> book(String dormId, String uid, int count) async {
    final ids = await _washerIdsInDorm(dormId); // รายชื่อเครื่องเปลี่ยนน้อย อ่านนอก transaction ได้
    if (ids.isEmpty) throw BookingException('no_washer');

    // runTransaction ลองใหม่เองสูงสุด 5 ครั้ง + เราลองซ้ำอีก 3 รอบแบบสุ่มเวลา (กันชนกันพร้อมกันอีก)
    for (var attempt = 0;; attempt++) {
      try {
        return await _db.runTransaction<BookingPlan>((tx) => _bookTx(tx, dormId, uid, count, ids));
      } on FirebaseException catch (e) {
        final retryable = e.code == 'aborted' || e.code == 'failed-precondition' || e.code == 'unavailable';
        if (!retryable) rethrow;
        if (attempt >= 3) throw BookingException('contention');
        debugPrint('bookDorm retry ${attempt + 1}: ${e.code}');
        await Future.delayed(Duration(milliseconds: 200 + _rand.nextInt(800)));
      }
    }
  }

  static Future<BookingPlan> _bookTx(Transaction tx, String dormId, String uid, int count, List<String> ids) async {
    // ---- อ่านทั้งหมดก่อนเขียน (กติกาของ Firestore transaction) ----
    final userSnap = await tx.get(_userRef(uid));
    final washers = <DocumentSnapshot<Map<String, dynamic>>>[];
    final mine = <DocumentSnapshot<Map<String, dynamic>>>[];
    for (final id in ids) {
      washers.add(await tx.get(_washerRef(id)));
      mine.add(await tx.get(_queueDoc(id, uid)));
    }
    final now = DateTime.now();
    final candidates = [for (var i = 0; i < ids.length; i++) _Candidate(washers[i], mine[i].exists)];

    final limit = enabledCount(candidates.map((c) => c.data));
    if (limit == 0) throw BookingException('no_washer');
    final already = mine.where((m) => m.exists).length;
    final remaining = limit - already;
    if (remaining <= 0) throw BookingException('limit_reached');

    final slots = _pick(candidates, min(count, remaining), now);
    if (slots.isEmpty) {
      final anyUsable = candidates.any((c) => !isMaintenance(c.data) && !isOffline(c.data, now));
      throw BookingException(anyUsable ? 'all_full' : 'no_washer');
    }

    // ---- เขียน ----
    final userUpdate = <String, dynamic>{};
    // ล้างรายการค้างใน Active_queues ของหอนี้ (คิวไม่มีแล้ว แต่ยังค้างใน map)
    final active = (userSnap.data()?['Active_queues'] as Map<String, dynamic>?) ?? const {};
    for (var i = 0; i < ids.length; i++) {
      if (active.containsKey(ids[i]) && !mine[i].exists) userUpdate['Active_queues.${ids[i]}'] = FieldValue.delete();
    }

    for (final s in slots) {
      final ref = _queueDoc(s.washerId, uid);
      tx.set(ref, {
        'Queue_ID': uid,
        'Queue_User_ID': uid,
        'Queue_position': s.position,
        'Queue_status': s.startNow ? AppConstants.queueActive : AppConstants.queueWaiting,
        'Queue_created_at': FieldValue.serverTimestamp(),
        'Queue_turn_started_at': s.startNow ? Timestamp.fromDate(now) : null,
        'Queue_expires_at': s.startNow ? Timestamp.fromDate(now.add(AppConstants.queueTurn)) : null,
        'Queue_notified_ahead': s.startNow, // ได้เครื่องว่างแล้ว ไม่ต้องแจ้งล่วงหน้า
      });
      tx.update(_washerRef(s.washerId), {'Queue_count': s.position});
      userUpdate['Active_queues.${s.washerId}'] = {
        'Dorm_ID': dormId,
        'Created_at': FieldValue.serverTimestamp(),
      };
    }
    if (userSnap.exists) {
      tx.update(_userRef(uid), userUpdate);
    }
    return BookingPlan(slots: slots, requested: count, alreadyBooked: already, limit: limit);
  }

  // ------------------------------------------------------------
  // คิวของฉัน
  // ------------------------------------------------------------
  /// รหัสเครื่องที่ผู้ใช้มีคิวอยู่ (จาก USER.Active_queues) เรียงตามเวลาจอง
  static Stream<List<MyQueueRef>> watchMyQueues(String uid) {
    return _userRef(uid).snapshots().map((snap) {
      final active = (snap.data()?['Active_queues'] as Map<String, dynamic>?) ?? const {};
      final list = active.entries.map((e) {
        final v = (e.value as Map<String, dynamic>?) ?? const {};
        return MyQueueRef(
          washerId: e.key,
          dormId: (v['Dorm_ID'] as String?) ?? '',
          createdAt: (v['Created_at'] as Timestamp?)?.toDate(),
        );
      }).toList();
      list.sort((a, b) => (a.createdAt ?? DateTime(2100)).compareTo(b.createdAt ?? DateTime(2100)));
      return list;
    });
  }
}

class MyQueueRef {
  final String washerId;
  final String dormId;
  final DateTime? createdAt;
  const MyQueueRef({required this.washerId, required this.dormId, this.createdAt});
}

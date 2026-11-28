import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import 'constants.dart';

/// ข้อผิดพลาดของระบบคิว (code ใช้เลือกข้อความแสดงผล)
class QueueException implements Exception {
  final String code; // not_your_turn | busy
  QueueException(this.code);
  @override
  String toString() => 'QueueException($code)';
}

/// การจัดการคิว WASHER/{id}/QUEUE ฝั่งแอป
///
/// - เก็บเฉพาะคิวที่ยังมีผล (Queue_status 0 = waiting / 1 = active) — ยกเลิก/เริ่มซักแล้ว = ลบเอกสาร
/// - ลำดับคิวจริงเรียงตาม Queue_created_at
/// - การเปลี่ยน waiting → active และการหมดเวลา 10 นาที ทำโดย ESP32
class QueueService {
  QueueService._();

  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  static DocumentReference<Map<String, dynamic>> washerRef(String washerId) =>
      _db.collection(AppConstants.colWasher).doc(washerId);

  static CollectionReference<Map<String, dynamic>> queueRef(String washerId) =>
      washerRef(washerId).collection(AppConstants.colQueue);

  /// เรียงตาม Queue_created_at (ค่าที่ยังเป็น null จาก serverTimestamp ไว้ท้ายสุด)
  static List<QueryDocumentSnapshot<Map<String, dynamic>>> sortQueue(
      Iterable<QueryDocumentSnapshot<Map<String, dynamic>>> docs) {
    final list = docs
        .where((d) {
          final s = AppConstants.queueStatusOf(d.data()['Queue_status']);
          return s == AppConstants.queueWaiting || s == AppConstants.queueActive;
        })
        .toList();
    list.sort((a, b) {
      final ta = a.data()['Queue_created_at'] as Timestamp?;
      final tb = b.data()['Queue_created_at'] as Timestamp?;
      if (ta == null && tb == null) return 0;
      if (ta == null) return 1;
      if (tb == null) return -1;
      return ta.compareTo(tb);
    });
    return list;
  }

  static Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>> fetchQueue(String washerId) async {
    final snap = await queueRef(washerId).get();
    return sortQueue(snap.docs);
  }

  static Stream<List<QueryDocumentSnapshot<Map<String, dynamic>>>> watchQueue(String washerId) =>
      queueRef(washerId).snapshots().map((s) => sortQueue(s.docs));

  // การจองคิวย้ายไปที่ DormBookingService.book() (จองที่หอเท่านั้น ระบบเลือกเครื่องให้)

  /// ยกเลิกคิวของตัวเอง + ลบออกจาก USER.Active_queues
  static Future<void> leave(String washerId, String queueDocId) async {
    await _db.runTransaction((tx) async {
      final washer = await tx.get(washerRef(washerId));
      final mine = await tx.get(queueRef(washerId).doc(queueDocId));
      if (!mine.exists) return;
      final uid = mine.data()?['Queue_User_ID'] as String?;
      final count = (washer.data()?['Queue_count'] as num?)?.toInt() ?? 1;
      tx.delete(mine.reference);
      tx.update(washerRef(washerId), {'Queue_count': count > 0 ? count - 1 : 0});
      if (uid != null && uid.isNotEmpty) {
        tx.update(_db.collection(AppConstants.colUser).doc(uid), {'Active_queues.$washerId': FieldValue.delete()});
      }
    });
    await renumber(washerId);
  }

  /// ยกเลิกทุกคิวของผู้ใช้ (ถ้าระบุ [dormId] = เฉพาะหอนั้น)
  static Future<int> leaveAll(String uid, {String? dormId}) async {
    final user = await _db.collection(AppConstants.colUser).doc(uid).get();
    final active = (user.data()?['Active_queues'] as Map<String, dynamic>?) ?? const {};
    var n = 0;
    for (final e in active.entries) {
      final v = (e.value as Map<String, dynamic>?) ?? const {};
      if (dormId != null && v['Dorm_ID'] != dormId) continue;
      final mine = await queueRef(e.key).doc(uid).get();
      if (mine.exists) {
        await leave(e.key, uid);
        n++;
      } else {
        // รายการค้าง (คิวไม่มีแล้ว) → ล้างออก
        await _db.collection(AppConstants.colUser).doc(uid).update({'Active_queues.${e.key}': FieldValue.delete()});
      }
    }
    return n;
  }

  /// เรียง Queue_position ใหม่ให้ต่อเนื่อง 1..n (best-effort — ESP32 ก็ซิงค์ซ้ำอีกชั้น)
  static Future<void> renumber(String washerId) async {
    try {
      final docs = await fetchQueue(washerId);
      final batch = _db.batch();
      var changed = false;
      for (var i = 0; i < docs.length; i++) {
        final pos = (docs[i].data()['Queue_position'] as num?)?.toInt();
        if (pos != i + 1) {
          batch.update(docs[i].reference, {'Queue_position': i + 1});
          changed = true;
        }
      }
      if (changed) await batch.commit();
    } catch (e) {
      debugPrint('Queue renumber error: $e');
    }
  }
}

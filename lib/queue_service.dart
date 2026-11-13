import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import 'constants.dart';

/// ข้อผิดพลาดของระบบคิว (code ใช้เลือกข้อความแสดงผล)
class QueueException implements Exception {
  final String code; // already_in_queue | queue_full | not_your_turn | busy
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

  /// จองคิว (สูงสุด 5 คิวต่อเครื่อง) — Queue_count บน WASHER ใช้กันการจองเกินพร้อมกัน
  ///
  /// ถ้าเครื่องว่าง ไม่มีคิว และไม่มีผ้าค้าง = "จองเครื่องล่วงหน้า"
  /// คิวจะเป็น active ทันทีและต้องมาเริ่มซักภายใน 10 นาที (ESP32 เป็นผู้ยกเลิกเมื่อหมดเวลา)
  /// คืนค่า true เมื่อเป็นการจองแบบเริ่มนับเวลาทันที
  static Future<bool> join(String washerId, String uid) async {
    final existing = await queueRef(washerId).where('Queue_User_ID', isEqualTo: uid).limit(1).get();
    if (existing.docs.isNotEmpty) throw QueueException('already_in_queue');

    final newRef = queueRef(washerId).doc();
    return _db.runTransaction<bool>((tx) async {
      final washer = await tx.get(washerRef(washerId));
      final data = washer.data() ?? {};
      final count = (data['Queue_count'] as num?)?.toInt() ?? 0;
      if (count >= AppConstants.maxQueuePerWasher) throw QueueException('queue_full');

      final status = data['Washer_status'];
      final finish = data['Washer_finish_time'] as Timestamp?;
      final busy = status == 'busy' && (finish == null || finish.toDate().isAfter(DateTime.now()));
      final clothesInside = data['Clothes_detected'] == true;
      final startNow = count == 0 && !busy && !clothesInside && status != 'maintenance';

      final now = DateTime.now();
      tx.set(newRef, {
        'Queue_ID': newRef.id,
        'Queue_User_ID': uid,
        'Queue_position': count + 1,
        'Queue_status': startNow ? AppConstants.queueActive : AppConstants.queueWaiting,
        'Queue_created_at': FieldValue.serverTimestamp(),
        'Queue_turn_started_at': startNow ? Timestamp.fromDate(now) : null,
        'Queue_expires_at': startNow
            ? Timestamp.fromDate(now.add(const Duration(minutes: AppConstants.queueTurnMinutes)))
            : null,
      });
      tx.update(washerRef(washerId), {'Queue_count': count + 1});
      return startNow;
    });
  }

  /// ยกเลิกคิวของตัวเอง
  static Future<void> leave(String washerId, String queueDocId) async {
    await _db.runTransaction((tx) async {
      final washer = await tx.get(washerRef(washerId));
      final mine = await tx.get(queueRef(washerId).doc(queueDocId));
      if (!mine.exists) return;
      final count = (washer.data()?['Queue_count'] as num?)?.toInt() ?? 1;
      tx.delete(mine.reference);
      tx.update(washerRef(washerId), {'Queue_count': count > 0 ? count - 1 : 0});
    });
    await renumber(washerId);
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

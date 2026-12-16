import 'package:cloud_firestore/cloud_firestore.dart';

import 'constants.dart';
import 'dorm_booking_service.dart';
import 'usage_limit.dart';

/// สถานะเครื่องของเครื่องหนึ่ง (ใช้วาดจุดสถานะในการ์ดหอ — หน้า 05 / 10)
enum WasherSlot { free, busy, resting, off }

/// สรุปเครื่องในหอ — คำนวณจาก WASHER ล้วน ๆ (ไม่แตะ logic การจอง)
class DormAvailability {
  final int total;
  final int free;
  final List<WasherSlot> slots;

  /// เวลาที่น่าจะได้ซักเร็วสุดถ้าจองตอนนี้ (null = ไม่มีเครื่องที่ใช้ได้)
  final DateTime? earliestStart;
  const DormAvailability({required this.total, required this.free, required this.slots, required this.earliestStart});

  bool get allClosed => total > 0 && slots.every((s) => s == WasherSlot.off);
  static const empty = DormAvailability(total: 0, free: 0, slots: [], earliestStart: null);

  static DormAvailability compute(List<Map<String, dynamic>> washers, DateTime now) {
    var free = 0;
    DateTime? earliest;
    final slots = <WasherSlot>[];
    for (final w in washers) {
      if (DormBookingService.isMaintenance(w) || DormBookingService.isOffline(w, now)) {
        slots.add(WasherSlot.off);
        continue;
      }
      final queue = DormBookingService.queueCountOf(w);
      final busy = DormBookingService.isBusy(w, now);
      final resting = UsageLimit.restingUntil(w, now) != null;
      if (!busy && !resting && queue == 0) {
        free++;
        slots.add(WasherSlot.free);
      } else {
        slots.add(busy ? WasherSlot.busy : WasherSlot.resting);
      }
      final start = UsageLimit.project(w, queue + 1, now).last.start;
      if (earliest == null || start.isBefore(earliest)) earliest = start;
    }
    // เรียง: ว่าง → ซัก → พัก → ปิด (ให้แถบจุดอ่านง่าย)
    slots.sort((a, b) => a.index.compareTo(b.index));
    return DormAvailability(total: washers.length, free: free, slots: slots, earliestStart: free > 0 ? now : earliest);
  }
}

class DormStatusService {
  DormStatusService._();

  /// WASHER ทั้งหมด จัดกลุ่มตาม Dormitory_ID (1 read ต่อเครื่องที่เปลี่ยน)
  static Stream<Map<String, List<Map<String, dynamic>>>> watchWashersByDorm() {
    return FirebaseFirestore.instance.collection(AppConstants.colWasher).snapshots().map((snap) {
      final map = <String, List<Map<String, dynamic>>>{};
      for (final d in snap.docs) {
        final data = d.data();
        final dormId = (data['Dormitory_ID'] as String?) ?? '';
        if (dormId.isEmpty) continue;
        map.putIfAbsent(dormId, () => []).add({...data, 'id': d.id});
      }
      return map;
    });
  }
}

/// ประวัติการซักของผู้ใช้ (USAGE_HISTORY where User_ID) — query เดียวกับหน้าประวัติ ไม่ต้องสร้าง index
class MyUsage {
  final List<Map<String, dynamic>> docs;
  const MyUsage(this.docs);

  static Stream<MyUsage> watch(String uid) => FirebaseFirestore.instance
      .collection(AppConstants.colUsageHistory)
      .where('User_ID', isEqualTo: uid)
      .snapshots()
      .map((s) => MyUsage(s.docs.map((d) => d.data()).toList()));

  /// เดือนนี้: (ยอดใช้ไป บาท, จำนวนครั้ง)
  (num, int) thisMonth(DateTime now) {
    num spent = 0;
    var count = 0;
    for (final d in docs) {
      final at = (d['created_at'] as Timestamp?)?.toDate();
      if (at == null || at.year != now.year || at.month != now.month) continue;
      spent += (d['UsageHistory_price'] as num?) ?? 0;
      count++;
    }
    return (spent, count);
  }

  Set<String> get washerIds => docs.map((d) => (d['Washer_ID'] as String?) ?? '').where((s) => s.isNotEmpty).toSet();
}

/// หอพักที่บันทึก — USER/{uid}.Saved_dorm_ids (array ของ Dormitory_ID)
class SavedDormsService {
  SavedDormsService._();
  static const field = 'Saved_dorm_ids';

  static Stream<Set<String>> watch(String uid) => FirebaseFirestore.instance
      .collection(AppConstants.colUser)
      .doc(uid)
      .snapshots()
      .map((s) => ((s.data()?[field] as List?) ?? const []).whereType<String>().toSet());

  static Future<void> toggle(String uid, String dormId, {required bool save}) =>
      FirebaseFirestore.instance.collection(AppConstants.colUser).doc(uid).set({
        field: save ? FieldValue.arrayUnion([dormId]) : FieldValue.arrayRemove([dormId]),
      }, SetOptions(merge: true));
}

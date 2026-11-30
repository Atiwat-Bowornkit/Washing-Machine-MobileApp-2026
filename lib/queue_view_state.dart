import 'package:cloud_firestore/cloud_firestore.dart';

import 'constants.dart';
import 'usage_limit.dart';

/// สถานะของหน้าคิว 1 เครื่อง (ตัวเลขในวงเล็บ = เลขสถานะใน Docs/Queue/Queue_UI_5_Concepts.html)
enum QueueMode {
  unavailable, // (8) ปิดปรับปรุง / ขาดการเชื่อมต่อ
  free, // (1) เครื่องว่าง ไม่มีคิว
  canJoin, // (2) จองคิวได้ (กำลังซัก หรือมีคิว 1–4)
  full, // (3) คิวเต็ม
  waiting, // (4) อยู่ในคิว ยังไม่ใช่คิวแรก
  next, // (5) คิวแรก แต่เครื่องยังซักอยู่
  myTurn, // (7) ถึงคิว (ยังไม่เริ่มนับเวลา)
  myTurnTimed, // (7) ถึงคิว + กำลังนับเวลามาเริ่มซัก
  resting, // (6) เครื่องพัก (ใช้ต่อเนื่องครบกำหนด) — คิวแรกยังเริ่มไม่ได้
}

/// คิว 1 รายการ (id = เอกสาร QUEUE = uid)
class QueueEntry {
  final String id;
  final Map<String, dynamic> data;
  const QueueEntry(this.id, this.data);
}

/// ผลการตัดสินสถานะหน้าคิว — ฟังก์ชันบริสุทธิ์ ไม่อ่าน Firebase เอง (ทดสอบได้ / ใช้กับหน้า gallery)
///
/// ⚠️ เงื่อนไขคัดลอกมาจาก queue_screen.dart เดิมทุกตัว (เฟส 2 ของแผน UI) — ห้ามเปลี่ยนกติกาคิวที่นี่
class QueueViewState {
  final QueueMode mode;
  final int step; // 1 จองคิว · 2 รอคิว · 3 ถึงคิว (4 ซัก อยู่ใน WashScreen)

  // เครื่อง
  final bool isBusy;
  final bool isMaintenance;
  final bool isOffline;
  final bool clothesDetected;
  final DateTime? finishTime; // เวลาซักเสร็จของรอบปัจจุบัน (เฉพาะตอน busy)

  // คิว
  final int queueLength;
  final int position; // ลำดับคิวของเรา (0 = ยังไม่จอง)
  final String? myDocId;
  final DateTime? myCreated;
  final DateTime? myTurnStarted;
  final DateTime? myExpiresAt;

  // เวลา
  final DateTime? restUntil; // เครื่องพักถึง (null = ไม่พัก)
  final DateTime etaAt; // เวลาที่คาดว่าจะได้ซัก (ของเรา หรือถ้าจองตอนนี้)
  final bool restAhead; // มีพักเครื่องก่อนถึงคิวเรา

  const QueueViewState({
    required this.mode,
    required this.step,
    required this.isBusy,
    required this.isMaintenance,
    required this.isOffline,
    required this.clothesDetected,
    required this.finishTime,
    required this.queueLength,
    required this.position,
    required this.myDocId,
    required this.myCreated,
    required this.myTurnStarted,
    required this.myExpiresAt,
    required this.restUntil,
    required this.etaAt,
    required this.restAhead,
  });

  bool get booked => myDocId != null;
  bool get isTurn => mode == QueueMode.myTurn || mode == QueueMode.myTurnTimed;

  static DateTime? _time(Object? v) => (v as Timestamp?)?.toDate();

  /// [washer] = เอกสาร WASHER · [queue] = คิวที่เรียงแล้ว (QueueService.sortQueue)
  static QueueViewState compute({
    required Map<String, dynamic> washer,
    required List<QueueEntry> queue,
    required String? uid,
    required DateTime now,
  }) {
    final w = washer;
    final status = AppConstants.washerStatusOf(w['Washer_status']);
    final finishTime = _time(w['Washer_finish_time']);
    // เลยเวลาซักเสร็จแล้วแต่สถานะยังค้าง (รอ ESP32/แอปปิดรอบ) → ถือว่าว่าง
    final isBusy = status == AppConstants.washerBusy && (finishTime == null || finishTime.isAfter(now));
    final isMaintenance = status == AppConstants.washerMaintenance;
    final clothesDetected = w['Clothes_detected'] == true;
    final lastSeen = w['Washer_last_seen'] as Timestamp?;
    final isOffline = status == AppConstants.washerOffline ||
        (lastSeen != null && now.difference(lastSeen.toDate()).inMinutes >= AppConstants.offlineThresholdMinutes);

    final docs = queue;
    final myIndex = docs.indexWhere((d) => d.data['Queue_User_ID'] == uid);
    final myEntry = myIndex >= 0 ? docs[myIndex] : null;
    final myPosition = myIndex + 1;
    final myData = myEntry?.data;
    final myCreated = _time(myData?['Queue_created_at']);
    final myTurnStarted = _time(myData?['Queue_turn_started_at']);
    final myExpiresAt = _time(myData?['Queue_expires_at']);
    final myActive = AppConstants.queueStatusOf(myData?['Queue_status']) == AppConstants.queueActive && myExpiresAt != null;
    final isFull = docs.length >= AppConstants.maxQueuePerWasher;

    // ☕ พักเครื่อง + เวลาที่แต่ละคิวจะได้ซัก (รวมช่วงพักแล้ว) — lib/usage_limit.dart
    final restUntil = (!isBusy && !isMaintenance && !isOffline) ? UsageLimit.restingUntil(w, now) : null;
    final slots = UsageLimit.project(w, docs.length + 1, now);
    final myIdx = myEntry != null ? myIndex : docs.length;
    final mySlot = slots[myIdx];
    final restAhead = restUntil != null || slots.take(myIdx + 1).any((x) => x.restBefore);

    final QueueMode mode;
    if (isMaintenance || isOffline) {
      mode = QueueMode.unavailable;
    } else if (restUntil != null && (myEntry == null ? docs.isEmpty : (myPosition == 1 && !myActive))) {
      mode = QueueMode.resting;
    } else if (myEntry != null) {
      if (myPosition == 1 && !isBusy) {
        mode = myActive ? QueueMode.myTurnTimed : QueueMode.myTurn;
      } else {
        mode = myPosition == 1 ? QueueMode.next : QueueMode.waiting;
      }
    } else if (docs.isEmpty && !isBusy) {
      mode = QueueMode.free;
    } else {
      mode = isFull ? QueueMode.full : QueueMode.canJoin;
    }

    final booked = myEntry != null;
    final turn = mode == QueueMode.myTurn || mode == QueueMode.myTurnTimed;
    final step = turn ? 3 : (booked ? 2 : 1);

    return QueueViewState(
      mode: mode,
      step: step,
      isBusy: isBusy,
      isMaintenance: isMaintenance,
      isOffline: isOffline,
      clothesDetected: clothesDetected,
      finishTime: isBusy ? finishTime : null,
      queueLength: docs.length,
      position: myPosition,
      myDocId: myEntry?.id,
      myCreated: myCreated,
      myTurnStarted: myTurnStarted,
      myExpiresAt: myExpiresAt,
      restUntil: restUntil,
      etaAt: mySlot.start,
      restAhead: restAhead,
    );
  }
}

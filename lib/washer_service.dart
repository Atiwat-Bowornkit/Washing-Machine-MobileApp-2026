import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import 'constants.dart';

/// ปิดรอบซักที่หมดเวลาแล้ว
///
/// เดิมเครื่องจะกลับเป็น "ว่าง" ก็ต่อเมื่อคนที่กดซักเปิดหน้าซักผ้าค้างไว้ตอนหมดเวลา
/// ตอนนี้แอปของ "ผู้ใช้ทุกคน" ที่เปิดแอปอยู่ช่วยปิดรอบให้ได้ (AppProvider.startWasherWatcher)
/// และเฟิร์มแวร์ ESP32 ตัวใหม่ก็ปิดรอบเองได้เช่นกัน
///
/// ใช้ transaction จึงปลอดภัยเมื่อหลายเครื่องพยายามปิดพร้อมกัน — มีเพียงครั้งเดียวที่สำเร็จ
/// (สำคัญ เพราะ Washer_command = 2 ทำให้ ESP32 กดรีเลย์ ถ้าส่งซ้ำรีเลย์จะถูกกดซ้ำ)
class WasherService {
  WasherService._();

  /// เผื่อเวลาเหลื่อมของนาฬิกาแต่ละเครื่อง
  static const Duration grace = Duration(seconds: 3);

  /// คืนค่า Current_User_ID ของรอบที่เพิ่งปิด หรือ null ถ้าไม่ได้ปิด (ยังไม่หมดเวลา / มีคนปิดไปแล้ว)
  static Future<String?> finishIfExpired(String washerId) async {
    final ref = FirebaseFirestore.instance.collection(AppConstants.colWasher).doc(washerId);
    try {
      return await FirebaseFirestore.instance.runTransaction<String?>((tx) async {
        final snap = await tx.get(ref);
        final data = snap.data();
        if (data == null || AppConstants.washerStatusOf(data['Washer_status']) != AppConstants.washerBusy) return null;
        final finish = data['Washer_finish_time'] as Timestamp?;
        if (finish == null || DateTime.now().isBefore(finish.toDate().add(grace))) return null;

        tx.update(ref, {
          'Washer_status': AppConstants.washerReady,
          'Washer_command': 2, // ESP32: หยุด/จบรอบ
          'Washer_finish_time': FieldValue.delete(),
          'Current_User_ID': FieldValue.delete(),
          'Current_Usage_ID': FieldValue.delete(),
        });
        return (data['Current_User_ID'] as String?) ?? '';
      });
    } catch (e) {
      debugPrint('finishIfExpired($washerId) error: $e');
      return null;
    }
  }

  /// แจ้งเตือน "ซักผ้าเสร็จแล้ว" ให้เจ้าของรอบ (ถ้า rules ไม่อนุญาตให้เขียนของคนอื่นก็ข้ามไป)
  static Future<void> notifyWashDone(String userId, String washerName) async {
    if (userId.isEmpty) return;
    try {
      await FirebaseFirestore.instance
          .collection(AppConstants.colUser)
          .doc(userId)
          .collection(AppConstants.colNotification)
          .add({
        'title': 'การซักผ้าเสร็จสิ้น',
        'subtitle': 'เครื่องซักผ้า $washerName ทำงานเสร็จสิ้นแล้ว กรุณานำผ้าออกภายใน ${AppConstants.durationLabel(AppConstants.clothesRemoveGrace)}',
        'created_at': Timestamp.now(),
        'type': 'wash',
        'is_unread': true,
      });
    } catch (e) {
      debugPrint('notifyWashDone error: $e');
    }
  }
}

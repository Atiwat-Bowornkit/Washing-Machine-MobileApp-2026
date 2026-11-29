import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'app_provider.dart';
import 'constants.dart';
import 'queue_service.dart';

/// ตรวจสิทธิ์ตอนสแกน QR / กรอกรหัสเครื่อง (ก่อนเข้าหน้าเริ่มซัก)
///
/// เครื่องมีคิวอยู่ และผู้ใช้ไม่ใช่คิวแรก → แสดงข้อความ แล้วพากลับหน้าหลัก (คืนค่า false)
/// ไม่มีคิว หรือเป็นคิวแรก → คืนค่า true (ไปหน้าเริ่มซักต่อได้)
/// อ่านคิวไม่สำเร็จ → ปล่อยผ่าน (หน้าเริ่มซักตรวจซ้ำใน transaction อีกชั้น)
Future<bool> checkQueueAccess(BuildContext context, String washerId, String washerName, AppProvider t) async {
  final uid = FirebaseAuth.instance.currentUser?.uid;
  List<QueryDocumentSnapshot<Map<String, dynamic>>> queue;
  try {
    queue = await QueueService.fetchQueue(washerId);
  } catch (e) {
    debugPrint('checkQueueAccess($washerId): $e');
    return true;
  }
  if (queue.isEmpty) return true;

  final myIndex = queue.indexWhere((d) => d.data()['Queue_User_ID'] == uid);
  if (myIndex == 0) return true; // ถึงคิวเรา (หรือเป็นคิวแรก) → เริ่มซักได้

  final String title;
  final String message;
  if (myIndex > 0) {
    title = t.translate('ยังไม่ถึงคิวของคุณ', "It's not your turn yet");
    message = t.translate(
      'คุณอยู่คิวที่ ${myIndex + 1} ของ$washerName\nเมื่อใกล้ถึงคิว ระบบจะแจ้งเตือนให้มาเริ่มซัก',
      "You're #${myIndex + 1} for $washerName.\nWe'll notify you when your turn is close.",
    );
  } else {
    title = t.translate('เครื่องนี้มีคิวรออยู่', 'This machine has a queue');
    message = t.translate(
      '$washerName มีคิวรออยู่ ${queue.length} คิว จึงยังใช้งานไม่ได้\nจองคิวได้ที่หน้าหอพัก ระบบจะเลือกเครื่องที่ได้ซักเร็วที่สุดให้',
      '$washerName has ${queue.length} in queue.\nBook from the dormitory page and we will pick the soonest machine for you.',
    );
  }

  if (!context.mounted) return false;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      icon: Icon(myIndex > 0 ? Icons.hourglass_top_rounded : Icons.people_alt_outlined,
          color: AppConstants.warningColor, size: 36),
      title: Text(title, textAlign: TextAlign.center),
      content: Text(message, textAlign: TextAlign.center),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        ElevatedButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(t.translate('กลับหน้าหลัก', 'Back to home')),
        ),
      ],
    ),
  );
  if (context.mounted) Navigator.of(context).popUntil((route) => route.isFirst);
  return false;
}

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'animations.dart';
import 'app_buttons.dart';
import 'app_provider.dart';
import 'app_tokens.dart';
import 'constants.dart';
import 'dorm_booking_ui.dart';
import 'hero_kit.dart';
import 'my_queues_screen.dart';
import 'queue_service.dart';
import 'sak_art.dart';
import 'usage_limit.dart';

enum _AccessAction { home, myQueues, book }

/// ตรวจสิทธิ์ตอนสแกน QR / กรอกรหัสเครื่อง (ก่อนเข้าหน้าเริ่มซัก)
///
/// เครื่องมีคิวอยู่ และผู้ใช้ไม่ใช่คิวแรก → แสดง Dialog 28 (ยังไม่ถึงคิว / เครื่องนี้มีคิวรออยู่) แล้วคืนค่า false
/// ไม่มีคิว หรือเป็นคิวแรก → คืนค่า true (ไปหน้าเริ่มซักต่อ)
/// อ่านคิวไม่สำเร็จ → ปล่อยผ่าน (หน้าเริ่มซักตรวจซ้ำใน transaction)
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

  // เวลาที่น่าจะได้ซัก (คำนวณจากข้อมูลเครื่องเหมือนหน้าคิว — แสดงผลอย่างเดียว)
  DateTime? eta;
  String dormId = '';
  try {
    final w = (await QueueService.washerRef(washerId).get()).data() ?? const <String, dynamic>{};
    dormId = (w['Dormitory_ID'] as String?) ?? '';
    final pos = myIndex > 0 ? myIndex + 1 : queue.length + 1;
    eta = UsageLimit.project(w, pos, DateTime.now()).last.start;
  } catch (_) {}

  final booked = myIndex > 0;
  final title = booked ? t.translate('ยังไม่ถึงคิวของคุณ', "It's not your turn yet") : t.translate('เครื่องนี้มีคิวรออยู่', 'This machine has a queue');
  final ahead = booked ? myIndex : queue.length;
  final line1 = booked
      ? t.translate('$washerName มีคิวรออยู่ $ahead คิวก่อนคุณ', '$washerName has $ahead ahead of you')
      : t.translate('$washerName มีคิวรออยู่ ${queue.length} คิว', '$washerName has ${queue.length} in queue');

  if (!context.mounted) return false;
  final action = await showDialog<_AccessAction>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => _NotYourTurnDialog(
      t: t,
      title: title,
      line1: line1,
      eta: eta,
      booked: booked,
    ),
  );
  if (!context.mounted) return false;
  final nav = Navigator.of(context);
  nav.popUntil((route) => route.isFirst);
  if (action == _AccessAction.myQueues) {
    nav.push(smoothRoute(const MyQueuesScreen()));
  } else if (action == _AccessAction.book && dormId.isNotEmpty) {
    final navContext = nav.context;
    final dormName = await _dormName(dormId);
    if (!navContext.mounted) return false;
    await openDormBooking(navContext, dormId: dormId, dormName: dormName);
  }
  return false;
}

Future<String> _dormName(String dormId) async {
  try {
    final d = await FirebaseFirestore.instance.collection(AppConstants.colDormitory).doc(dormId).get();
    return (d.data()?['Dormitory_name'] as String?) ?? '';
  } catch (_) {
    return '';
  }
}

/// 28 · Dialog ยังไม่ถึงคิว — การ์ดมุม 28 + แรคคูนถือนาฬิกาโผล่เหนือการ์ด
class _NotYourTurnDialog extends StatelessWidget {
  final AppProvider t;
  final String title;
  final String line1;
  final DateTime? eta;
  final bool booked;
  const _NotYourTurnDialog({required this.t, required this.title, required this.line1, required this.eta, required this.booked});

  @override
  Widget build(BuildContext context) {
    final tk = context.sak;
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.topCenter,
          children: [
            Container(
              margin: const EdgeInsets.only(top: 64),
              padding: const EdgeInsets.fromLTRB(22, 84, 22, 16),
              decoration: BoxDecoration(color: tk.surface, borderRadius: BorderRadius.circular(28)),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    header: true,
                    child: Text(title, textAlign: TextAlign.center, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: tk.ink)),
                  ),
                  const SizedBox(height: 8),
                  Text.rich(
                    TextSpan(children: [
                      TextSpan(text: line1),
                      if (eta != null) ...[
                        TextSpan(text: t.translate('\nคุณจะได้ซักประมาณ ', '\nYou can wash around ')),
                        TextSpan(text: thaiTime(eta!, t), style: TextStyle(fontWeight: FontWeight.w700, color: tk.ink)),
                      ],
                    ]),
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 15, color: tk.text2, height: 1.5),
                  ),
                  const SizedBox(height: 14),
                  HighlightBanner(
                    icon: Icons.notifications_none_rounded,
                    text: booked
                        ? t.translate('เราจะแจ้งเตือนเมื่อใกล้ถึงคิว ไม่ต้องรอหน้าเครื่อง', "We'll notify you before your turn — no need to wait here")
                        : t.translate('จองคิวที่หอพัก ระบบจะเลือกเครื่องที่ได้ซักเร็วสุดให้', 'Book at the dorm and we pick the soonest machine'),
                  ),
                  const SizedBox(height: 14),
                  PrimaryButton(
                    label: booked ? t.translate('ดูคิวของฉัน', 'See my queue') : t.translate('จองคิว', 'Book a queue'),
                    onPressed: () => Navigator.pop(context, booked ? _AccessAction.myQueues : _AccessAction.book),
                  ),
                  const SizedBox(height: 4),
                  TextButton(
                    style: TextButton.styleFrom(minimumSize: const Size(44, 44), foregroundColor: tk.primaryText),
                    onPressed: () => Navigator.pop(context, _AccessAction.home),
                    child: Text(t.translate('กลับหน้าหลัก', 'Back to home'), style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
            ),
            Mascot(
              pose: MascotPose.clock,
              size: 132,
              background: tk.isDark ? AppColors.darkPrimaryCard : AppColors.soft,
              border: tk.surface,
              borderWidth: 4,
              semanticLabel: t.translate('แรคคูนถือนาฬิกา', 'Raccoon holding a clock'),
            ),
          ],
        ),
      ),
    );
  }
}

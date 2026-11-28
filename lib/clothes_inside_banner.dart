import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app_provider.dart';
import 'constants.dart';

/// แถบแจ้ง "ตอนนี้มีผ้าอยู่ในเครื่อง" — แสดงเมื่อเครื่องไม่ได้ซักอยู่ (ว่าง / ซักเสร็จแล้ว) แต่ load cell ยังเจอผ้า
/// อ่าน WASHER.Clothes_detected (ESP32 อัปเดตเมื่อสถานะผ้านิ่ง 5 วินาที) · ไม่ล็อกเครื่อง แค่แจ้งให้รู้
class ClothesInsideBanner extends StatelessWidget {
  final String washerId;
  final EdgeInsetsGeometry margin;
  const ClothesInsideBanner({super.key, required this.washerId, this.margin = const EdgeInsets.only(top: 12)});

  @override
  Widget build(BuildContext context) {
    final t = Provider.of<AppProvider>(context);
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collection(AppConstants.colWasher).doc(washerId).snapshots(),
      builder: (context, snap) {
        final w = snap.data?.data();
        if (w == null) return const SizedBox.shrink();
        final busy = AppConstants.washerStatusOf(w['Washer_status']) == AppConstants.washerBusy;
        if (busy || w['Clothes_detected'] != true) return const SizedBox.shrink();
        return ClothesInsideNote(
          margin: margin,
          text: t.translate('ตอนนี้มีผ้าอยู่ในเครื่อง', 'There is laundry in the machine'),
          detail: t.translate('ไม่ล็อกเครื่อง เริ่มซักได้ตามปกติ — ตรวจดูก่อนใส่ผ้าของคุณ',
              'The machine is not locked — check the drum before adding yours'),
        );
      },
    );
  }
}

/// กล่องข้อความสีเหลือง (ใช้ซ้ำในหลายหน้า)
class ClothesInsideNote extends StatelessWidget {
  final String text;
  final String? detail;
  final EdgeInsetsGeometry margin;
  const ClothesInsideNote({super.key, required this.text, this.detail, this.margin = EdgeInsets.zero});

  @override
  Widget build(BuildContext context) {
    const color = AppConstants.warningColor;
    return Container(
      margin: margin,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(AppConstants.cardRadius),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          const Icon(Icons.checkroom_rounded, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(text, style: const TextStyle(fontWeight: FontWeight.w600, color: color)),
                if (detail != null) ...[
                  const SizedBox(height: 2),
                  Text(detail!, style: TextStyle(fontSize: 12.5, color: Theme.of(context).hintColor)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

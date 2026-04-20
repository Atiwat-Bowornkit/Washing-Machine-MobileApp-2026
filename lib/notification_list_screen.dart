import 'package:flutter/material.dart';

class NotificationListScreen extends StatelessWidget {
  const NotificationListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios, color: Colors.black87),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('การแจ้งเตือน', style: TextStyle(color: Colors.black87, fontWeight: FontWeight.bold)),
        centerTitle: true,
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          _buildNotificationItem(
            icon: Icons.check_circle,
            iconColor: Colors.green,
            title: 'เติมเงินสำเร็จ',
            subtitle: 'ยอดเงิน 100 บาท ถูกเพิ่มเข้าวอลเล็ตของคุณเรียบร้อยแล้ว',
            time: 'เพิ่งกระทำ',
            isUnread: true,
          ),
          const SizedBox(height: 15),
          _buildNotificationItem(
            icon: Icons.local_laundry_service,
            iconColor: Colors.blueAccent,
            title: 'ซักผ้าเสร็จสิ้น',
            subtitle: 'เครื่องซักผ้า A1 (หอพักบ้านสวน) ทำงานเสร็จแล้ว กรุณามารับผ้าด้วยครับ',
            time: '2 ชั่วโมงที่แล้ว',
            isUnread: false,
          ),
          const SizedBox(height: 15),
          _buildNotificationItem(
            icon: Icons.warning_amber_rounded,
            iconColor: Colors.orange,
            title: 'แจ้งเตือนระบบ',
            subtitle: 'ระบบจะปิดปรับปรุงชั่วคราวในคืนนี้เวลา 02:00 - 04:00 น.',
            time: '1 วันที่แล้ว',
            isUnread: false,
          ),
        ],
      ),
    );
  }

  Widget _buildNotificationItem({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required String time,
    required bool isUnread,
  }) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: isUnread ? Colors.blue.shade50.withOpacity(0.5) : Colors.white,
        borderRadius: BorderRadius.circular(15),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 10, offset: const Offset(0, 4))],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: iconColor.withOpacity(0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: iconColor, size: 24),
          ),
          const SizedBox(width: 15),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                    if (isUnread)
                      Container(
                        width: 8, height: 8,
                        decoration: const BoxDecoration(color: Colors.redAccent, shape: BoxShape.circle),
                      ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(subtitle, style: TextStyle(color: Colors.grey.shade700, fontSize: 14)),
                const SizedBox(height: 8),
                Text(time, style: const TextStyle(color: Colors.grey, fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
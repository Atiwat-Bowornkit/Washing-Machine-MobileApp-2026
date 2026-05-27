import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'constants.dart';

class NotificationListScreen extends StatelessWidget {
  const NotificationListScreen({super.key});

  String _formatTimestamp(Timestamp timestamp) {
    DateTime now = DateTime.now();
    DateTime date = timestamp.toDate();
    Duration diff = now.difference(date);

    if (diff.inMinutes < 1) return 'เมื่อสักครู่';
    if (diff.inMinutes < 60) return '${diff.inMinutes} นาทีที่แล้ว';
    if (diff.inHours < 24) return '${diff.inHours} ชั่วโมงที่แล้ว';
    if (diff.inDays < 7) return '${diff.inDays} วันที่แล้ว';
    return '${date.day}/${date.month}/${date.year}';
  }

  IconData _getIcon(String type) {
    switch (type) {
      case 'topup': return Icons.account_balance_wallet;
      case 'wash': return Icons.local_laundry_service;
      case 'system': return Icons.settings_suggest;
      default: return Icons.notifications;
    }
  }

  Color _getIconColor(String type) {
    switch (type) {
      case 'topup': return Colors.green;
      case 'wash': return Colors.blueAccent;
      case 'system': return Colors.orange;
      default: return AppConstants.primaryColor;
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios, color: isDark ? Colors.white : Colors.black87),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'การแจ้งเตือน', 
          style: TextStyle(color: isDark ? Colors.white : Colors.black87, fontWeight: FontWeight.bold)
        ),
        centerTitle: true,
      ),
      body: user == null 
        ? const Center(child: Text('กรุณาเข้าสู่ระบบ'))
        : StreamBuilder<QuerySnapshot>(
            stream: FirebaseFirestore.instance
                .collection(AppConstants.colUser)
                .doc(user.uid)
                .collection(AppConstants.colNotification)
                .orderBy('timestamp', descending: true)
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(child: Text('เกิดข้อผิดพลาด: ${snapshot.error}'));
              }

              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }

              if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.notifications_off_outlined, size: 80, color: isDark ? Colors.white24 : Colors.grey.shade300),
                      const SizedBox(height: 16),
                      Text(
                        'ยังไม่มีการแจ้งเตือนใหม่', 
                        style: TextStyle(color: isDark ? Colors.white54 : Colors.grey.shade500, fontSize: 16)
                      ),
                    ],
                  ),
                );
              }

              return ListView.builder(
                padding: const EdgeInsets.all(20),
                itemCount: snapshot.data!.docs.length,
                itemBuilder: (context, index) {
                  var doc = snapshot.data!.docs[index];
                  var data = doc.data() as Map<String, dynamic>;
                  
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 15),
                    child: InkWell(
                      onTap: () {
                        if (data['is_unread'] == true) {
                          doc.reference.update({'is_unread': false});
                        }
                      },
                      borderRadius: BorderRadius.circular(15),
                      child: _buildNotificationItem(
                        context: context,
                        icon: _getIcon(data['type'] ?? ''),
                        iconColor: _getIconColor(data['type'] ?? ''),
                        title: data['title'] ?? 'การแจ้งเตือน',
                        subtitle: data['subtitle'] ?? '',
                        time: data['timestamp'] != null 
                            ? _formatTimestamp(data['timestamp'] as Timestamp)
                            : 'ไม่ระบุเวลา',
                        isUnread: data['is_unread'] ?? false,
                      ),
                    ),
                  );
                },
              );
            },
          ),
    );
  }

  Widget _buildNotificationItem({
    required BuildContext context,
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required String time,
    required bool isUnread,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: isUnread 
            ? AppConstants.primaryColor.withOpacity(isDark ? 0.15 : 0.05) 
            : Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(15),
        boxShadow: [
          BoxShadow(
            color: isDark ? Colors.black26 : Colors.black.withOpacity(0.03), 
            blurRadius: 10, 
            offset: const Offset(0, 4)
          )
        ],
        border: isUnread ? Border.all(color: AppConstants.primaryColor.withOpacity(0.2)) : null,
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
                    Expanded(
                      child: Text(
                        title, 
                        style: TextStyle(
                          fontWeight: isUnread ? FontWeight.bold : FontWeight.w600, 
                          fontSize: 16,
                          color: isUnread 
                              ? (isDark ? Colors.white : Colors.black87) 
                              : (isDark ? Colors.white70 : Colors.black54),
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (isUnread)
                      Container(
                        width: 10, height: 10,
                        decoration: const BoxDecoration(color: Colors.redAccent, shape: BoxShape.circle),
                      ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  subtitle, 
                  style: TextStyle(
                    color: isUnread 
                        ? (isDark ? Colors.white70 : Colors.black87) 
                        : (isDark ? Colors.white60 : Colors.grey.shade600), 
                    fontSize: 14,
                  )
                ),
                const SizedBox(height: 10),
                Text(time, style: const TextStyle(color: Colors.grey, fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

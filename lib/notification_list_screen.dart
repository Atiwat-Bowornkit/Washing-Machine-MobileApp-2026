import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'app_provider.dart';
import 'app_tokens.dart';
import 'constants.dart';
import 'ui_kit.dart';

class NotificationListScreen extends StatelessWidget {
  const NotificationListScreen({super.key});

  // การแจ้งเตือนเก่าใน Firestore อาจมีอิโมจิติดมา ตัดออกตอนแสดงผล
  static final _emoji = RegExp(r'[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}\u{FE0F}\u{200D}]', unicode: true);
  String _clean(dynamic text) => text.toString().replaceAll(_emoji, '').replaceAll(RegExp(r'\s{2,}'), ' ').trim();

  String _formatTime(Timestamp timestamp, AppProvider appProvider) {
    DateTime date = timestamp.toDate();
    Duration diff = DateTime.now().difference(date);

    if (diff.inMinutes < 1) return appProvider.translate('เมื่อสักครู่', 'Just now');
    if (diff.inMinutes < 60) return appProvider.translate('${diff.inMinutes} นาทีที่แล้ว', '${diff.inMinutes}m ago');
    if (diff.inHours < 24) return appProvider.translate('${diff.inHours} ชั่วโมงที่แล้ว', '${diff.inHours}h ago');
    return DateFormat('HH:mm').format(date);
  }

  String _dayLabel(Timestamp? timestamp, AppProvider appProvider) {
    if (timestamp == null) return appProvider.translate('ไม่ระบุวันที่', 'Unknown date');
    final dt = timestamp.toDate();
    final now = DateTime.now();
    final diff = DateTime(now.year, now.month, now.day).difference(DateTime(dt.year, dt.month, dt.day)).inDays;
    if (diff == 0) return appProvider.translate('วันนี้', 'Today');
    if (diff == 1) return appProvider.translate('เมื่อวาน', 'Yesterday');
    if (diff < 7) return appProvider.translate('สัปดาห์นี้', 'This week');
    return DateFormat('MMMM yyyy').format(dt);
  }

  IconData _getIcon(String type) {
    switch (type) {
      case 'topup': return Icons.account_balance_wallet_outlined;
      case 'wash': return Icons.local_laundry_service_outlined;
      case 'queue': return Icons.people_alt_outlined;
      case 'queue_soon': return Icons.alarm_rounded; // อีกประมาณ 10 นาทีจะถึงคิว
      case 'wash_soon': return Icons.timer_outlined; // อีกประมาณ 10 นาทีจะซักเสร็จ
      case 'clothes_left': return Icons.checkroom_outlined;
      case 'system': return Icons.campaign_outlined;
      default: return Icons.notifications_none_rounded;
    }
  }

  Color _getIconColor(BuildContext context, String type) {
    switch (type) {
      case 'topup': return AppConstants.successColor;
      case 'wash': return AppConstants.primaryTextOf(context);
      case 'queue': return AppConstants.primaryTextOf(context);
      case 'queue_soon': return AppConstants.primaryTextOf(context);
      case 'wash_soon': return AppConstants.primaryTextOf(context);
      case 'clothes_left': return AppConstants.warningColor;
      case 'system': return AppConstants.warningColor;
      default: return AppConstants.offlineColor;
    }
  }

  Future<void> _markAllRead(List<QueryDocumentSnapshot> docs) async {
    final unread = docs.where((d) => (d.data() as Map<String, dynamic>)['is_unread'] == true).toList();
    if (unread.isEmpty) return;
    HapticFeedback.lightImpact();
    final batch = FirebaseFirestore.instance.batch();
    for (final doc in unread) {
      batch.update(doc.reference, {'is_unread': false});
    }
    await batch.commit();
  }

  void _delete(BuildContext context, QueryDocumentSnapshot doc, AppProvider appProvider) {
    final data = doc.data() as Map<String, dynamic>;
    doc.reference.delete();

    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(appProvider.translate('ลบการแจ้งเตือนแล้ว', 'Notification deleted')),
        action: SnackBarAction(
          label: appProvider.translate('เลิกทำ', 'Undo'),
          onPressed: () => doc.reference.set(data),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appProvider = Provider.of<AppProvider>(context);
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      return Scaffold(
        appBar: AppBar(title: Text(appProvider.translate('การแจ้งเตือน', 'Notifications'))),
        body: Center(child: Text(appProvider.translate('กรุณาเข้าสู่ระบบ', 'Please sign in'))),
      );
    }

    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection(AppConstants.colUser)
          .doc(user.uid)
          .collection(AppConstants.colNotification)
          .orderBy('created_at', descending: true)
          .snapshots(),
      builder: (context, snapshot) {
        final docs = snapshot.data?.docs ?? [];
        final unreadCount = docs.where((d) => (d.data() as Map<String, dynamic>)['is_unread'] == true).length;

        return Scaffold(
          backgroundColor: Theme.of(context).scaffoldBackgroundColor,
          appBar: AppBar(
            leading: IconButton(
              icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
              onPressed: () => Navigator.pop(context),
            ),
            title: Text(appProvider.translate('การแจ้งเตือน', 'Notifications')),
            actions: [
              AnimatedOpacity(
                duration: const Duration(milliseconds: 200),
                opacity: unreadCount > 0 ? 1 : 0,
                child: TextButton(
                  onPressed: unreadCount > 0 ? () => _markAllRead(docs) : null,
                  style: TextButton.styleFrom(
                    foregroundColor: AppConstants.primaryTextOf(context),
                    textStyle: const TextStyle(fontFamily: AppConstants.fontFamily, fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  child: Text(appProvider.translate('อ่านทั้งหมด', 'Mark all read')),
                ),
              ),
              const SizedBox(width: 4),
            ],
          ),
          body: _buildBody(context, snapshot, docs, unreadCount, appProvider),
        );
      },
    );
  }

  Widget _buildBody(
    BuildContext context,
    AsyncSnapshot<QuerySnapshot> snapshot,
    List<QueryDocumentSnapshot> docs,
    int unreadCount,
    AppProvider appProvider,
  ) {
    if (snapshot.hasError) {
      debugPrint('Notification stream error: ${snapshot.error}');
      return StateView.error(
        title: appProvider.translate('โหลดการแจ้งเตือนไม่สำเร็จ', 'Could not load notifications'),
        message: appProvider.translate('ตรวจสอบอินเทอร์เน็ตแล้วลองใหม่อีกครั้ง', 'Check your connection and try again'),
      );
    }

    if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
      return const SkeletonList(item: ListTileSkeleton(), count: 5, spacing: 8);
    }

    if (docs.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 60),
        child: StateView(
          icon: Icons.notifications_none_rounded,
          title: appProvider.translate('ยังไม่มีการแจ้งเตือน', 'No notifications yet'),
          message: appProvider.translate(
              'การซักผ้า คิว และการเติมเงินจะแสดงที่นี่', 'Washing, queue and top-up updates will appear here'),
        ),
      );
    }

    // แทรกหัวข้อวันระหว่างรายการ
    final children = <Widget>[];
    String? lastDay;
    for (final doc in docs) {
      final data = doc.data() as Map<String, dynamic>;
      final day = _dayLabel(data['created_at'] as Timestamp?, appProvider);
      if (day != lastDay) {
        children.add(_buildDayHeader(context, day, isFirst: lastDay == null, unreadCount: unreadCount, appProvider: appProvider));
        lastDay = day;
      }
      children.add(_buildItem(context, doc, appProvider));
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
      children: [
        for (var i = 0; i < children.length; i++)
          children[i].animate().fadeIn(duration: 300.ms, delay: (i.clamp(0, 10) * 30).ms),
      ],
    );
  }

  Widget _buildDayHeader(BuildContext context, String label, {required bool isFirst, required int unreadCount, required AppProvider appProvider}) {
    return Padding(
      padding: EdgeInsets.fromLTRB(2, isFirst ? 8 : 20, 2, 8),
      child: Row(
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Theme.of(context).hintColor, letterSpacing: 0.2),
          ),
          const Spacer(),
          if (isFirst && unreadCount > 0)
            Text(
              appProvider.translate('ยังไม่อ่าน $unreadCount', '$unreadCount unread'),
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppConstants.primaryTextOf(context)),
            ),
        ],
      ),
    );
  }

  Widget _buildItem(BuildContext context, QueryDocumentSnapshot doc, AppProvider appProvider) {
    final data = doc.data() as Map<String, dynamic>;
    final type = (data['type'] ?? '').toString();
    final isUnread = data['is_unread'] == true;
    final color = _getIconColor(context, type);
    final subtitle = _clean(data['subtitle'] ?? '');
    final time = data['created_at'] != null
        ? _formatTime(data['created_at'] as Timestamp, appProvider)
        : appProvider.translate('ไม่ระบุเวลา', 'Unknown time');

    return Padding(
      key: ValueKey(doc.id),
      padding: const EdgeInsets.only(bottom: 8),
      child: Dismissible(
        key: ValueKey('dismiss_${doc.id}'),
        direction: DismissDirection.endToStart,
        onDismissed: (_) => _delete(context, doc, appProvider),
        background: Container(
          alignment: Alignment.centerRight,
          padding: const EdgeInsets.only(right: 20),
          decoration: BoxDecoration(
            color: AppConstants.errorColor.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(AppConstants.cardRadius),
          ),
          child: const Icon(Icons.delete_outline_rounded, color: AppConstants.errorColor),
        ),
        child: Material(
          color: Theme.of(context).cardColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppConstants.cardRadius),
            side: BorderSide(color: isUnread ? AppConstants.primaryTextOf(context).withValues(alpha: 0.35) : AppConstants.borderOf(context)),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              if (isUnread) {
                HapticFeedback.selectionClick();
                doc.reference.update({'is_unread': false});
              }
            },
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
                    child: Icon(_getIcon(type), color: color, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                _clean(data['title'] ?? appProvider.translate('การแจ้งเตือน', 'Notification')),
                                style: TextStyle(
                                  fontWeight: isUnread ? FontWeight.w600 : FontWeight.w500,
                                  fontSize: 15,
                                  color: isUnread ? null : Theme.of(context).textTheme.bodyLarge?.color?.withValues(alpha: 0.75),
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(time, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 12)),
                          ],
                        ),
                        if (subtitle.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
                            style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13.5, height: 1.4),
                          ),
                        ],
                      ],
                    ),
                  ),
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    margin: const EdgeInsets.only(left: 8, top: 6),
                    width: isUnread ? 8 : 0,
                    height: 8,
                    decoration: const BoxDecoration(color: AppColors.warm, shape: BoxShape.circle), // badge ยังไม่อ่าน = สีอุ่น
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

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
import 'hero_kit.dart';
import 'sak_art.dart';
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

        return HeroPage(
          heroHeight: 214,
          overlap: 36,
          hero: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              HeroTopBar(
                leading: HeroIconButton.back(context),
                title: appProvider.translate('การแจ้งเตือน', 'Notifications'),
                trailing: unreadCount > 0
                    ? HeroTextButton(appProvider.translate('อ่านทั้งหมด', 'Mark all read'), onTap: () => _markAllRead(docs))
                    : null,
              ),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text('$unreadCount',
                        style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w700, color: Colors.white, height: 1.1, fontFeatures: AppText.tabular)),
                    const SizedBox(width: 10),
                    Text(appProvider.translate('รายการที่ยังไม่อ่าน', 'unread'),
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: AppColors.onPrimaryMuted)),
                  ],
                ),
              ),
            ],
          ),
          children: [_buildBody(context, snapshot, docs, unreadCount, appProvider)],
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
      return Padding(
        padding: const EdgeInsets.only(top: 56),
        child: StateView.error(
          title: appProvider.translate('โหลดการแจ้งเตือนไม่สำเร็จ', 'Could not load notifications'),
          message: appProvider.translate('ตรวจสอบอินเทอร์เน็ตแล้วลองใหม่อีกครั้ง', 'Check your connection and try again'),
        ),
      );
    }

    if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
      return const Padding(
        padding: EdgeInsets.fromLTRB(20, 48, 20, 0),
        child: Column(children: [ListTileSkeleton(), SizedBox(height: 8), ListTileSkeleton(), SizedBox(height: 8), ListTileSkeleton()]),
      );
    }

    if (docs.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 56),
        child: StateView(
          icon: Icons.notifications_none_rounded,
          title: appProvider.translate('ยังไม่มีการแจ้งเตือน', 'No notifications yet'),
          message: appProvider.translate('การซักผ้า คิว และการเติมเงินจะแสดงที่นี่', 'Washing, queue and top-up updates will appear here'),
        ),
      );
    }

    // จัดกลุ่มตามวัน: หัวกลุ่ม + การ์ดรวมรายการ
    final groups = <(String, List<QueryDocumentSnapshot>)>[];
    for (final doc in docs) {
      final data = doc.data() as Map<String, dynamic>;
      final day = _dayLabel(data['created_at'] as Timestamp?, appProvider);
      if (groups.isEmpty || groups.last.$1 != day) {
        groups.add((day, [doc]));
      } else {
        groups.last.$2.add(doc);
      }
    }

    final tk = context.sak;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var g = 0; g < groups.length; g++) ...[
          Padding(
            padding: EdgeInsets.fromLTRB(24, g == 0 ? 0 : 18, 24, 8),
            child: Text(
              groups[g].$1,
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: g == 0 ? Colors.white : tk.text2),
            ),
          ),
          SoftCard(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              children: [
                for (var i = 0; i < groups[g].$2.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: tk.divider),
                  _buildItem(context, groups[g].$2[i], appProvider),
                ],
              ],
            ),
          ).animate().fadeIn(duration: 300.ms, delay: (g.clamp(0, 6) * 60).ms),
        ],
      ],
    );
  }

  /// ภาพวาดนำรายการตามชนิดการแจ้งเตือน (ไม่ใช้ไอคอนในกล่องสี)
  Widget _buildArt(BuildContext context, String type, Map<String, dynamic> data, AppProvider appProvider) {
    final washerId = (data['Washer_ID'] as String?) ?? '';
    final title = (data['title'] ?? '').toString();
    final aheadMin = AppConstants.notifyAhead.inMinutes;
    switch (type) {
      case 'queue':
        // "ถึงคิวของคุณแล้ว" = เครื่อง + เลขเครื่อง · อื่น ๆ (ยกเลิก / เครื่องพัก) = ตั๋วคิว
        return title.contains('ถึงคิว') ? _WasherNumberArt(washerId: washerId) : SakArt.ticket(size: 40);
      case 'wash_soon':
        return SakArt.washer(
          water: true,
          badge: aheadMin > 0 ? appProvider.translate('$aheadMinน.', '${aheadMin}m') : '!',
          badgeColor: AppColors.primary,
          badgeTextColor: Colors.white,
        );
      case 'wash':
        // "การซักผ้าเสร็จสิ้น" = ป้ายเขียว "เสร็จ" · "เริ่มการซักผ้า" = เครื่องมีน้ำ
        return title.contains('เสร็จ')
            ? SakArt.washer(badge: appProvider.translate('เสร็จ', 'Done'), badgeColor: AppColors.success, badgeTextColor: Colors.white)
            : SakArt.washer(water: true);
      case 'clothes_left':
        return SakArt.washerClothes(hasClothes: true, size: 40);
      case 'queue_soon':
        return SakArt.ticket(size: 40);
      case 'topup':
        return SakArt.coin(size: 40);
      default:
        return Icon(Icons.campaign_outlined, size: 28, color: context.sak.primaryText);
    }
  }

  Widget _buildItem(BuildContext context, QueryDocumentSnapshot doc, AppProvider appProvider) {
    final tk = context.sak;
    final data = doc.data() as Map<String, dynamic>;
    final type = (data['type'] ?? '').toString();
    final isUnread = data['is_unread'] == true;
    final subtitle = _clean(data['subtitle'] ?? '');
    final time = data['created_at'] != null
        ? _formatTime(data['created_at'] as Timestamp, appProvider)
        : appProvider.translate('ไม่ระบุเวลา', 'Unknown time');

    return Dismissible(
      key: ValueKey('dismiss_${doc.id}'),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => _delete(context, doc, appProvider),
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 8),
        color: tk.tone(StatusTone.offline).background,
        child: Icon(Icons.delete_outline_rounded, color: tk.tone(StatusTone.offline).foreground),
      ),
      child: InkWell(
        onTap: () {
          if (isUnread) {
            HapticFeedback.selectionClick();
            doc.reference.update({'is_unread': false});
          }
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 46, child: Padding(padding: const EdgeInsets.only(top: 2), child: Center(child: _buildArt(context, type, data, appProvider)))),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _clean(data['title'] ?? appProvider.translate('การแจ้งเตือน', 'Notification')),
                      style: TextStyle(fontWeight: isUnread ? FontWeight.w700 : FontWeight.w500, fontSize: 15, color: tk.ink),
                    ),
                    if (subtitle.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(subtitle, style: TextStyle(color: tk.text2, fontSize: 13, height: 1.45)),
                    ],
                    const SizedBox(height: 2),
                    Text(time, style: TextStyle(color: tk.text3, fontSize: 12)),
                  ],
                ),
              ),
              AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                margin: const EdgeInsets.only(left: 8, top: 6),
                width: isUnread ? 10 : 0,
                height: 10,
                decoration: BoxDecoration(color: tk.primaryText, shape: BoxShape.circle),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// เครื่องซักผ้า + ป้ายเหลืองเลขเครื่อง (อ่าน Washer_number / เลขท้าย Washer_name — 1 ครั้งต่อเครื่อง แล้วเก็บไว้)
class _WasherNumberArt extends StatelessWidget {
  final String washerId;
  const _WasherNumberArt({required this.washerId});

  static final Map<String, Future<String?>> _cache = {};

  static Future<String?> _number(String id) => _cache.putIfAbsent(id, () async {
        try {
          final d = await FirebaseFirestore.instance.collection(AppConstants.colWasher).doc(id).get();
          final data = d.data() ?? const {};
          final raw = (data['Washer_number'] ?? '').toString().trim();
          if (raw.isNotEmpty) return raw.length == 1 ? '0$raw' : raw;
          final m = RegExp(r'(\d+)\s*$').firstMatch((data['Washer_name'] ?? '').toString());
          final n = m?.group(1);
          if (n == null) return null;
          return n.length == 1 ? '0$n' : n;
        } catch (_) {
          return null;
        }
      });

  @override
  Widget build(BuildContext context) {
    if (washerId.isEmpty) return SakArt.washer(badge: '!');
    return FutureBuilder<String?>(
      future: _number(washerId),
      builder: (context, snap) => SakArt.washer(badge: snap.data ?? '!'),
    );
  }
}

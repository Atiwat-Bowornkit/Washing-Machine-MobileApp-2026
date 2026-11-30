import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'animations.dart';
import 'app_provider.dart';
import 'auth_gate.dart';
import 'constants.dart';
import 'help_center_screen.dart';
import 'history_screens.dart';
import 'map_screen.dart';
import 'notification_list_screen.dart';
import 'notification_service.dart';
import 'push_service.dart';
import 'profile_screen.dart';
import 'scan_screen.dart';
import 'settings_screen.dart';
import 'topup_screen.dart';

class AppDrawer extends StatelessWidget {
  const AppDrawer({super.key});

  @override
  Widget build(BuildContext context) {
    final appProvider = Provider.of<AppProvider>(context);
    final user = FirebaseAuth.instance.currentUser;
    int order = 0;

    // ปิด drawer ก่อน แล้วค่อยเปิดหน้าใหม่
    void open(Widget screen, {bool replace = false}) {
      final navigator = Navigator.of(context);
      navigator.pop();
      if (replace) {
        navigator.pushReplacement(fadeRoute(screen));
      } else {
        navigator.push(smoothRoute(screen));
      }
    }

    Widget item(IconData icon, String label, VoidCallback onTap, {bool selected = false}) {
      final delay = (60 + order++ * 30).ms;
      return _DrawerItem(icon: icon, label: label, onTap: onTap, selected: selected)
          .animate(delay: delay)
          .fadeIn(duration: 300.ms)
          .slideX(begin: -0.08, end: 0, duration: 300.ms, curve: Curves.easeOutCubic);
    }

    return Drawer(
      width: 300,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(right: Radius.circular(20)),
      ),
      child: SafeArea(
        child: Column(
          children: [
            _DrawerHeader(uid: user?.uid, email: user?.email, onTap: () => open(const ProfileScreen(), replace: true)),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                children: [
                  _SectionLabel(appProvider.translate('เมนู', 'Menu')),
                  item(Icons.grid_view_rounded, appProvider.translate('หน้าแรก', 'Home'), () => Navigator.pop(context), selected: true),
                  item(Icons.map_outlined, appProvider.translate('แผนที่หอพัก', 'Dormitory Map'), () => open(const MapScreen(), replace: true)),
                  item(Icons.qr_code_scanner_rounded, appProvider.translate('สแกน QR', 'Scan QR'), () => open(const ScanScreen())),
                  item(Icons.history_rounded, appProvider.translate('ประวัติ', 'History'), () => open(const HistoryScreen(), replace: true)),
                  item(Icons.notifications_none_rounded, appProvider.translate('การแจ้งเตือน', 'Notifications'), () => open(const NotificationListScreen())),
                  _SectionLabel(appProvider.translate('กระเป๋าเงิน', 'Wallet')),
                  item(Icons.add_card_rounded, appProvider.translate('เติมเงิน', 'Top-up'), () => open(const TopupScreen())),
                  item(Icons.receipt_long_outlined, appProvider.translate('ประวัติการเติมเงิน', 'Top-up History'), () => open(const HistoryScreen(initialFilter: HistoryFilter.topup), replace: true)),
                  _SectionLabel(appProvider.translate('บัญชี', 'Account')),
                  item(Icons.person_outline_rounded, appProvider.translate('โปรไฟล์', 'Profile'), () => open(const ProfileScreen(), replace: true)),
                  item(Icons.settings_outlined, appProvider.translate('ตั้งค่า', 'Settings'), () => open(const SettingsScreen())),
                  item(Icons.help_outline_rounded, appProvider.translate('ศูนย์ช่วยเหลือ', 'Help Center'), () => open(const HelpCenterScreen())),
                ],
              ),
            ),
            Divider(height: 1, color: AppConstants.borderOf(context)),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              child: Column(
                children: [
                  _DrawerItem(
                    icon: appProvider.isDarkMode ? Icons.dark_mode_outlined : Icons.light_mode_outlined,
                    label: appProvider.translate('โหมดมืด', 'Dark Mode'),
                    onTap: () => appProvider.setDarkMode(!appProvider.isDarkMode),
                    trailing: Switch.adaptive(
                      value: appProvider.isDarkMode,
                      activeThumbColor: AppConstants.primaryTextOf(context),
                      onChanged: appProvider.setDarkMode,
                    ),
                  ),
                  _DrawerItem(
                    icon: Icons.translate_rounded,
                    label: appProvider.translate('ภาษา', 'Language'),
                    onTap: () => appProvider.setLanguage(appProvider.language == 'th' ? 'en' : 'th'),
                    trailing: LanguageToggle(
                      language: appProvider.language,
                      onChanged: appProvider.setLanguage,
                    ),
                  ),
                  _DrawerItem(
                    icon: Icons.logout_rounded,
                    label: appProvider.translate('ออกจากระบบ', 'Sign Out'),
                    color: AppConstants.errorColor,
                    onTap: () => _confirmSignOut(context, appProvider),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmSignOut(BuildContext context, AppProvider appProvider) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(appProvider.translate('ออกจากระบบ', 'Sign Out')),
        content: Text(appProvider.translate('คุณแน่ใจหรือไม่ว่าต้องการออกจากระบบ?', 'Are you sure you want to sign out?')),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppConstants.cardRadius)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(appProvider.translate('ยกเลิก', 'Cancel'), style: TextStyle(color: Theme.of(dialogContext).hintColor)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(appProvider.translate('ออกจากระบบ', 'Sign Out'), style: const TextStyle(color: AppConstants.errorColor)),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final navigator = Navigator.of(context, rootNavigator: true);
    try {
      await NotificationService().cancelAllNotifications();
      await PushService.clearToken();
      await FirebaseAuth.instance.signOut();
      navigator.pushAndRemoveUntil(
        MaterialPageRoute(builder: (context) => const AuthGate()),
        (route) => false,
      );
    } catch (e) {
      debugPrint("Error signing out: $e");
    }
  }
}

class _DrawerHeader extends StatelessWidget {
  final String? uid;
  final String? email;
  final VoidCallback onTap;

  const _DrawerHeader({required this.uid, required this.email, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final appProvider = Provider.of<AppProvider>(context, listen: false);

    return StreamBuilder<DocumentSnapshot>(
      stream: FirebaseFirestore.instance.collection(AppConstants.colUser).doc(uid).snapshots(),
      builder: (context, snapshot) {
        String name = appProvider.translate('กำลังโหลด...', 'Loading...');
        String? imageUrl;
        String balance = '0';
        if (snapshot.hasData && snapshot.data!.exists) {
          final data = snapshot.data!.data() as Map<String, dynamic>;
          name = data['User_name'] ?? appProvider.translate('ผู้ใช้ทั่วไป', 'General User');
          imageUrl = data['User_image_url'];
          balance = data['User_balance']?.toString() ?? '0';
        }

        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(AppConstants.buttonRadius),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 24,
                        backgroundColor: AppConstants.primaryTextOf(context).withValues(alpha: 0.12),
                        backgroundImage: imageUrl != null ? CachedNetworkImageProvider(imageUrl) : null,
                        child: imageUrl == null ? Icon(Icons.person_outline_rounded, color: AppConstants.primaryTextOf(context)) : null,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            if (email != null)
                              Text(
                                email!,
                                style: TextStyle(fontSize: 12.5, color: Theme.of(context).hintColor),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: Theme.of(context).cardColor,
                  borderRadius: BorderRadius.circular(AppConstants.buttonRadius),
                  border: Border.all(color: AppConstants.borderOf(context)),
                ),
                child: Row(
                  children: [
                    Text(
                      appProvider.translate('ยอดเงินคงเหลือ', 'Balance'),
                      style: TextStyle(fontSize: 13, color: Theme.of(context).hintColor),
                    ),
                    const Spacer(),
                    Text(
                      '฿$balance',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ).animate().fadeIn(duration: 300.ms);
      },
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 6),
      child: Text(
        text,
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Theme.of(context).hintColor, letterSpacing: 0.3),
      ),
    );
  }
}

class _DrawerItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool selected;
  final Color? color;
  final Widget? trailing;

  const _DrawerItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.selected = false,
    this.color,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final foreground = color ?? (selected ? AppConstants.primaryTextOf(context) : Theme.of(context).textTheme.bodyLarge?.color);

    return PressableScale(
      pressedScale: 0.97,
      child: Material(
        color: selected ? AppConstants.primaryTextOf(context).withValues(alpha: 0.1) : Colors.transparent,
        borderRadius: BorderRadius.circular(AppConstants.buttonRadius),
        child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          borderRadius: BorderRadius.circular(AppConstants.buttonRadius),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 12, vertical: trailing != null ? 2 : 12),
            child: Row(
              children: [
                Icon(icon, size: 21, color: color ?? (selected ? AppConstants.primaryTextOf(context) : Theme.of(context).hintColor)),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(fontSize: 14.5, fontWeight: selected ? FontWeight.w600 : FontWeight.w500, color: foreground),
                  ),
                ),
                ?trailing,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class LanguageToggle extends StatelessWidget {
  final String language;
  final ValueChanged<String> onChanged;

  const LanguageToggle({super.key, required this.language, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    Widget option(String value, String label) {
      final active = language == value;
      return GestureDetector(
        onTap: () => onChanged(value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: active ? AppConstants.primaryOf(context) : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: active ? Colors.white : Theme.of(context).hintColor,
            ),
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppConstants.borderOf(context)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [option('th', 'TH'), option('en', 'EN')],
      ),
    );
  }
}

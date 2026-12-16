import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'notification_service.dart';
import 'push_service.dart';
import 'edit_profile_screen.dart'; 
import 'history_screens.dart';
import 'animations.dart';
import 'settings_screen.dart';      
import 'help_center_screen.dart';   
import 'auth_gate.dart';
import 'navbar.dart';
import 'constants.dart';
import 'app_tokens.dart';
import 'ui_kit.dart';
import 'app_provider.dart';
import 'app_drawer.dart';
import 'topup_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final User? currentUser = FirebaseAuth.instance.currentUser;

  Future<void> _signOut() async {
    try {
      // 🧹 ล้างแจ้งเตือนทั้งหมดในเครื่องก่อนออกจากระบบ
      await NotificationService().cancelAllNotifications();
      await PushService.clearToken();
      // 🚪 ออกจากระบบ
      await FirebaseAuth.instance.signOut();
      
      // 🔄 บังคับกลับไปหน้า Login ทันที
      if (mounted) {
        Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
          MaterialPageRoute(builder: (context) => const AuthGate()),
          (route) => false,
        );
      }
    } catch (e) {
      debugPrint("Error signing out: $e");
    }
  }

  @override
  Widget build(BuildContext context) {
    final appProvider = Provider.of<AppProvider>(context);

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(appProvider.translate('โปรไฟล์', 'Profile')),
      ),
      body: StreamBuilder<DocumentSnapshot>(
        stream: FirebaseFirestore.instance.collection(AppConstants.colUser).doc(currentUser?.uid).snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const AppLoadingView();
          }

          String userName = appProvider.translate('ผู้ใช้ทั่วไป', 'General User');
          String email = currentUser?.email ?? appProvider.translate('ไม่ระบุอีเมล', 'No email provided');
          String balance = '0';
          String phone = appProvider.translate('ไม่ระบุเบอร์โทรศัพท์', 'No phone number');
          String? imageUrl;
          DateTime? birthdate;

          if (snapshot.hasData && snapshot.data!.exists) {
            var data = snapshot.data!.data() as Map<String, dynamic>;
            userName = data['User_name'] ?? userName;
            balance = data['User_balance']?.toString() ?? '0';
            phone = data['User_phone'] ?? phone;
            imageUrl = data['User_image_url'];
            final b = data['User_birthdate'];
            if (b is Timestamp) birthdate = b.toDate();
          }

          void openEdit() => Navigator.push(context, smoothRoute(EditProfileScreen(
            currentName: userName, currentPhone: phone, currentImageUrl: imageUrl, currentBirthdate: birthdate,
          )));

          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: [
              _buildProfileCard(appProvider, userName, email, phone, imageUrl, birthdate, openEdit)
                  .animate().fadeIn(duration: 300.ms),
              const SizedBox(height: 12),
              _buildStats(appProvider, balance).animate().fadeIn(duration: 300.ms, delay: 60.ms),

              _buildSectionLabel(appProvider.translate('บัญชี', 'Account')),
              _buildGroup([
                _MenuRow(icon: Icons.person_outline_rounded, title: appProvider.translate('แก้ไขข้อมูลส่วนตัว', 'Edit Profile'), onTap: openEdit),
                _MenuRow(
                  icon: Icons.add_card_rounded,
                  title: appProvider.translate('เติมเงิน', 'Top-up'),
                  onTap: () => Navigator.push(context, smoothRoute(const TopupScreen())),
                ),
                _MenuRow(
                  icon: Icons.receipt_long_outlined,
                  title: appProvider.translate('ประวัติการเติมเงิน', 'Top-up History'),
                  onTap: () => Navigator.pushReplacement(context, fadeRoute(const HistoryScreen(initialFilter: HistoryFilter.topup))),
                ),
              ]).animate().fadeIn(duration: 300.ms, delay: 120.ms),

              _buildSectionLabel(appProvider.translate('แอปพลิเคชัน', 'Application')),
              _buildGroup([
                _MenuRow(
                  icon: appProvider.isDarkMode ? Icons.dark_mode_outlined : Icons.light_mode_outlined,
                  title: appProvider.translate('โหมดมืด', 'Dark Mode'),
                  onTap: () => appProvider.setDarkMode(!appProvider.isDarkMode),
                  trailing: Switch.adaptive(
                    value: appProvider.isDarkMode,
                    activeThumbColor: AppConstants.primaryTextOf(context),
                    onChanged: appProvider.setDarkMode,
                  ),
                ),
                _MenuRow(
                  icon: Icons.translate_rounded,
                  title: appProvider.translate('ภาษา', 'Language'),
                  onTap: () => appProvider.setLanguage(appProvider.language == 'th' ? 'en' : 'th'),
                  trailing: LanguageToggle(language: appProvider.language, onChanged: appProvider.setLanguage),
                ),
                _MenuRow(
                  icon: Icons.settings_outlined,
                  title: appProvider.translate('การตั้งค่า', 'Settings'),
                  onTap: () => Navigator.push(context, smoothRoute(const SettingsScreen())),
                ),
                _MenuRow(
                  icon: Icons.help_outline_rounded,
                  title: appProvider.translate('ศูนย์ช่วยเหลือ', 'Help Center'),
                  onTap: () => Navigator.push(context, smoothRoute(const HelpCenterScreen())),
                ),
              ]).animate().fadeIn(duration: 300.ms, delay: 180.ms),

              const SizedBox(height: 24),
              _buildGroup([
                _MenuRow(
                  icon: Icons.logout_rounded,
                  title: appProvider.translate('ออกจากระบบ', 'Sign Out'),
                  color: AppConstants.errorColor,
                  showChevron: false,
                  onTap: () => _showSignOutDialog(appProvider),
                ),
              ]).animate().fadeIn(duration: 300.ms, delay: 240.ms),
            ],
          );
        },
      ),
      bottomNavigationBar: const CustomNavbar(selectedIndex: 4),
    );
  }

  Widget _buildProfileCard(AppProvider appProvider, String name, String email, String phone, String? imageUrl, DateTime? birthdate, VoidCallback onEdit) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(AppConstants.cardRadius),
        border: Border.all(color: AppConstants.borderOf(context)),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 32,
            backgroundColor: AppConstants.primaryTextOf(context).withValues(alpha: 0.12),
            backgroundImage: imageUrl != null ? CachedNetworkImageProvider(imageUrl) : null,
            child: imageUrl == null ? Icon(Icons.person_outline_rounded, size: 30, color: AppConstants.primaryTextOf(context)) : null,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  email,
                  style: TextStyle(fontSize: 13, color: Theme.of(context).hintColor),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  phone,
                  style: TextStyle(fontSize: 13, color: Theme.of(context).hintColor),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (birthdate != null)
                  Text(
                    '${appProvider.translate('วันเกิด', 'Birthday')}: ${DateFormat('d MMM y').format(birthdate)}',
                    style: TextStyle(fontSize: 13, color: Theme.of(context).hintColor),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          PressableScale(
            pressedScale: 0.92,
            child: OutlinedButton(
              onPressed: onEdit,
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                textStyle: const TextStyle(fontFamily: AppConstants.fontFamily, fontSize: 13.5, fontWeight: FontWeight.w600),
              ),
              child: Text(appProvider.translate('แก้ไข', 'Edit')),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStats(AppProvider appProvider, String balance) {
    return Material(
      color: Theme.of(context).cardColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppConstants.cardRadius),
        side: BorderSide(color: AppConstants.borderOf(context)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.push(context, smoothRoute(const TopupScreen())),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(shape: BoxShape.circle, color: AppConstants.primaryTextOf(context).withValues(alpha: 0.12)),
                child: Icon(Icons.account_balance_wallet_rounded, size: 19, color: AppConstants.primaryTextOf(context)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      appProvider.translate('ยอดเงินคงเหลือ', 'Balance'),
                      style: TextStyle(fontSize: 12, height: 1.2, color: Theme.of(context).hintColor),
                    ),
                    Text(
                      '฿$balance',
                      style: const TextStyle(
                        fontSize: 18,
                        height: 1.3,
                        fontWeight: FontWeight.w700,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: AppConstants.primaryOf(context),
                  borderRadius: BorderRadius.circular(AppRadius.chip),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.add_rounded, size: 16, color: Colors.white),
                    const SizedBox(width: 4),
                    Text(
                      appProvider.translate('เติมเงิน', 'Top up'),
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 24, 4, 8),
      child: Text(
        text,
        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Theme.of(context).hintColor, letterSpacing: 0.2),
      ),
    );
  }

  Widget _buildGroup(List<Widget> rows) {
    final children = <Widget>[];
    for (var i = 0; i < rows.length; i++) {
      if (i > 0) children.add(Divider(height: 1, indent: 50, color: AppConstants.borderOf(context)));
      children.add(rows[i]);
    }

    return Material(
      color: Theme.of(context).cardColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppConstants.cardRadius),
        side: BorderSide(color: AppConstants.borderOf(context)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }

  void _showSignOutDialog(AppProvider appProvider) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(appProvider.translate('ออกจากระบบ', 'Sign Out')),
        content: Text(appProvider.translate('คุณแน่ใจหรือไม่ว่าต้องการออกจากระบบ?', 'Are you sure you want to sign out?')),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppConstants.cardRadius)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(appProvider.translate('ยกเลิก', 'Cancel'), style: TextStyle(color: Theme.of(dialogContext).hintColor)),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              _signOut();
            },
            child: Text(appProvider.translate('ออกจากระบบ', 'Sign Out'), style: const TextStyle(color: AppConstants.errorColor)),
          ),
        ],
      ),
    );
  }
}

class _MenuRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final VoidCallback onTap;
  final Widget? trailing;
  final Color? color;
  final bool showChevron;

  const _MenuRow({
    required this.icon,
    required this.title,
    required this.onTap,
    this.trailing,
    this.color,
    this.showChevron = true,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 16, vertical: trailing != null ? 6 : 14),
        child: Row(
          children: [
            Icon(icon, size: 21, color: color ?? Theme.of(context).hintColor),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                title,
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: color),
              ),
            ),
            if (trailing != null)
              trailing!
            else if (showChevron)
              Icon(Icons.chevron_right_rounded, color: Theme.of(context).hintColor.withValues(alpha: 0.6)),
          ],
        ),
      ),
    );
  }
}

import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';
import 'notification_service.dart';
import 'edit_profile_screen.dart'; 
import 'topup_history_screen.dart'; 
import 'settings_screen.dart';      
import 'help_center_screen.dart';   
import 'auth_gate.dart';
import 'navbar.dart';
import 'constants.dart';
import 'app_provider.dart';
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
      body: StreamBuilder<DocumentSnapshot>(
        stream: FirebaseFirestore.instance.collection(AppConstants.colUser).doc(currentUser?.uid).snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          String userName = appProvider.translate('ผู้ใช้ทั่วไป', 'General User');
          String email = currentUser?.email ?? appProvider.translate('ไม่ระบุอีเมล', 'No email provided');
          String balance = '0';
          String phone = appProvider.translate('ไม่ระบุเบอร์โทรศัพท์', 'No phone number');
          String? imageUrl;

          if (snapshot.hasData && snapshot.data!.exists) {
            var data = snapshot.data!.data() as Map<String, dynamic>;
            userName = data['User_name'] ?? userName;
            balance = data['User_balance']?.toString() ?? '0';
            phone = data['User_phone'] ?? phone;
            imageUrl = data['User_image_url'];
          }

          return CustomScrollView(
            slivers: [
              _buildHeader(context, userName, email, imageUrl),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 25, vertical: 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildWalletSection(appProvider, balance),
                      const SizedBox(height: 30),
                      Text(
                        appProvider.translate('บัญชี', 'Account'),
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, letterSpacing: -0.5),
                      ),
                      const SizedBox(height: 15),
                      _buildMenuCard(context, appProvider, userName, phone, imageUrl),
                      const SizedBox(height: 30),
                      Text(
                        appProvider.translate('แอปพลิเคชัน', 'Application'),
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, letterSpacing: -0.5),
                      ),
                      const SizedBox(height: 15),
                      _buildAppSettingsCard(context, appProvider),
                      const SizedBox(height: 30),
                      _buildSignOutButton(appProvider),
                      const SizedBox(height: 40),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
      bottomNavigationBar: const CustomNavbar(selectedIndex: 4),
    );
  }

  Widget _buildHeader(BuildContext context, String name, String email, String? imageUrl) {
    return SliverAppBar(
      expandedHeight: 240,
      pinned: true,
      elevation: 0,
      stretch: true,
      backgroundColor: AppConstants.primaryColor,
      flexibleSpace: FlexibleSpaceBar(
        stretchModes: const [StretchMode.zoomBackground],
        background: Stack(
          fit: StackFit.expand,
          children: [
            Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [AppConstants.primaryColor, AppConstants.accentColor],
                ),
              ),
            ),
            Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const SizedBox(height: 40),
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white.withOpacity(0.5), width: 4),
                    ),
                    child: CircleAvatar(
                      radius: 50,
                      backgroundColor: Colors.white24,
                      backgroundImage: imageUrl != null ? CachedNetworkImageProvider(imageUrl) : null,
                      child: imageUrl == null ? const Icon(Icons.person, size: 50, color: Colors.white) : null,
                    ),
                  ),
                  const SizedBox(height: 15),
                  Text(
                    name,
                    style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white, letterSpacing: -0.5),
                  ),
                  Text(
                    email,
                    style: TextStyle(fontSize: 14, color: Colors.white.withOpacity(0.8)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWalletSection(AppProvider appProvider, String balance) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 20,
            offset: const Offset(0, 10),
          )
        ],
        border: Border.all(color: Theme.of(context).dividerColor.withOpacity(0.05)),
      ),
      child: InkWell(
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const TopupScreen())),
        borderRadius: BorderRadius.circular(28),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppConstants.primaryColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Icon(Icons.account_balance_wallet_rounded, color: AppConstants.primaryColor, size: 28),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      appProvider.translate('ยอดเงินคงเหลือ', 'Remaining Balance'),
                      style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13, fontWeight: FontWeight.w500),
                    ),
                    Text(
                      '฿ $balance',
                      style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, letterSpacing: -0.5),
                    ),
                  ],
                ),
              ),
              Icon(Icons.arrow_forward_ios_rounded, size: 14, color: Theme.of(context).hintColor),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMenuCard(BuildContext context, AppProvider appProvider, String name, String phone, String? imageUrl) {
    return Column(
      children: [
        _buildMenuTile(
          context, 
          Icons.person_outline_rounded, 
          appProvider.translate('แก้ไขข้อมูลส่วนตัว', 'Edit Profile'),
          () => Navigator.push(context, MaterialPageRoute(builder: (context) => EditProfileScreen(
            currentName: name, currentPhone: phone, currentImageUrl: imageUrl,
          ))),
        ),
        _buildMenuTile(
          context, 
          Icons.receipt_long_rounded, 
          appProvider.translate('ประวัติการเติมเงิน', 'Top-up History'),
          () => Navigator.push(context, MaterialPageRoute(builder: (context) => const TopupHistoryScreen())),
        ),
      ],
    );
  }

  Widget _buildAppSettingsCard(BuildContext context, AppProvider appProvider) {
    return Column(
      children: [
        _buildMenuTile(
          context, 
          Icons.settings_outlined, 
          appProvider.translate('การตั้งค่า', 'Settings'),
          () => Navigator.push(context, MaterialPageRoute(builder: (context) => const SettingsScreen())),
        ),
        _buildMenuTile(
          context, 
          Icons.help_outline_rounded, 
          appProvider.translate('ศูนย์ช่วยเหลือ', 'Help Center'),
          () => Navigator.push(context, MaterialPageRoute(builder: (context) => const HelpCenterScreen())),
        ),
      ],
    );
  }

  Widget _buildMenuTile(BuildContext context, IconData icon, String title, VoidCallback onTap) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Theme.of(context).dividerColor.withOpacity(0.05)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 15,
            offset: const Offset(0, 8),
          )
        ],
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppConstants.primaryColor.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(icon, color: AppConstants.primaryColor, size: 22),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  title, 
                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16, letterSpacing: -0.3),
                ),
              ),
              Icon(Icons.arrow_forward_ios_rounded, size: 14, color: Theme.of(context).hintColor),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSignOutButton(AppProvider appProvider) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: isDark ? Colors.red.withOpacity(0.1) : Colors.red.shade50.withOpacity(0.5),
          foregroundColor: Colors.red,
          elevation: 0,
          padding: const EdgeInsets.symmetric(vertical: 18),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          side: BorderSide(color: Colors.red.withOpacity(isDark ? 0.3 : 0.1)),
        ),
        onPressed: () => _showSignOutDialog(appProvider),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.logout_rounded, size: 20),
            const SizedBox(width: 10),
            Text(
              appProvider.translate('ออกจากระบบ', 'Sign Out'),
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
          ],
        ),
      ),
    );
  }

  void _showSignOutDialog(AppProvider appProvider) {
    showDialog(
      context: context,
      builder: (context) => BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
        child: AlertDialog(
          title: Text(appProvider.translate('ออกจากระบบ', 'Sign Out')),
          content: Text(appProvider.translate('คุณแน่ใจหรือไม่ว่าต้องการออกจากระบบ?', 'Are you sure you want to sign out?')),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
          actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          actions: [
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 15),
                    ),
                    onPressed: () => Navigator.pop(context), 
                    child: Text(
                      appProvider.translate('ยกเลิก', 'Cancel'), 
                      style: TextStyle(color: Theme.of(context).hintColor, fontWeight: FontWeight.w600)
                    )
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.red, 
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15))
                    ),
                    onPressed: () {
                      Navigator.pop(context);
                      _signOut();
                    },
                    child: FittedBox(
                      child: Text(
                        appProvider.translate('ออกจากระบบ', 'Sign Out'), 
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)
                      ),
                    ),
                  ),
                ),
              ],
            )
          ],
        ),
      ),
    );
  }
}

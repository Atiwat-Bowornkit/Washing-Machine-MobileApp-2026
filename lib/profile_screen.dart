import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';
import 'edit_profile_screen.dart'; 
import 'topup_history_screen.dart'; 
import 'settings_screen.dart';      
import 'help_center_screen.dart';   
import 'auth_gate.dart';
import 'navbar.dart';
import 'constants.dart';
import 'app_provider.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final User? currentUser = FirebaseAuth.instance.currentUser;

  Future<void> _signOut() async {
    await FirebaseAuth.instance.signOut();
    if (mounted) {
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (context) => const AuthGate()),
        (route) => false,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final appProvider = Provider.of<AppProvider>(context);

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(
          appProvider.translate('โปรไฟล์ของฉัน', 'My Profile'), 
          style: const TextStyle(fontWeight: FontWeight.bold)
        ),
        backgroundColor: Theme.of(context).colorScheme.surface,
        elevation: 0,
        centerTitle: true,
        automaticallyImplyLeading: false,
      ),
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

          return SingleChildScrollView(
            child: Column(
              children: [
                const SizedBox(height: 20),
                Center(
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: AppConstants.primaryColor, width: 3),
                        ),
                        child: CircleAvatar(
                          radius: 50,
                          backgroundColor: Colors.white,
                          backgroundImage: imageUrl != null 
                              ? CachedNetworkImageProvider(imageUrl) 
                              : null,
                          child: imageUrl == null 
                              ? const Icon(Icons.person, size: 50, color: AppConstants.primaryColor) 
                              : null,
                        ),
                      ),
                      const SizedBox(height: 15),
                      Text(userName, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 5),
                      Text(email, style: const TextStyle(fontSize: 16, color: Colors.grey)),
                    ],
                  ),
                ),
                
                const SizedBox(height: 30),

                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 25),
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: AppConstants.primaryColor,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [BoxShadow(color: AppConstants.primaryColor.withOpacity(0.3), blurRadius: 10, offset: const Offset(0, 5))],
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(appProvider.translate('ยอดเงินคงเหลือ', 'Remaining Balance'), style: const TextStyle(color: Colors.white70, fontSize: 14)),
                          const SizedBox(height: 5),
                          const Text('My Wallet', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                        ],
                      ),
                      Text('฿ $balance', style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),

                const SizedBox(height: 30),

                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 25),
                  child: Column(
                    children: [
                      _buildMenuTile(context, Icons.edit_rounded, appProvider.translate('แก้ไขข้อมูลส่วนตัว', 'Edit Profile'), () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => EditProfileScreen(
                              currentName: userName,
                              currentPhone: phone,
                              currentImageUrl: imageUrl,
                            ),
                          ),
                        );
                      }),
                      _buildMenuTile(context, Icons.account_balance_wallet_rounded, appProvider.translate('ประวัติการเติมเงิน', 'Top-up History'), () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (context) => const TopupHistoryScreen()),
                        );
                      }),
                      _buildMenuTile(context, Icons.settings_rounded, appProvider.translate('การตั้งค่า', 'Settings'), () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (context) => const SettingsScreen()),
                        );
                      }),
                      _buildMenuTile(context, Icons.help_outline_rounded, appProvider.translate('ศูนย์ช่วยเหลือ', 'Help Center'), () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (context) => const HelpCenterScreen()),
                        );
                      }),
                      
                      const SizedBox(height: 20),
                      
                      ListTile(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                        tileColor: Colors.red.withOpacity(0.1),
                        leading: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(color: Colors.red.withOpacity(0.2), borderRadius: BorderRadius.circular(10)),
                          child: const Icon(Icons.logout_rounded, color: Colors.redAccent),
                        ),
                        title: Text(appProvider.translate('ออกจากระบบ', 'Sign Out'), style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.redAccent)),
                        onTap: () {
                          showDialog(
                            context: context,
                            builder: (context) => AlertDialog(
                              title: Text(appProvider.translate('ออกจากระบบ', 'Sign Out')),
                              content: Text(appProvider.translate('คุณแน่ใจหรือไม่ว่าต้องการออกจากระบบ?', 'Are you sure you want to sign out?')),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                              actions: [
                                TextButton(onPressed: () => Navigator.pop(context), child: Text(appProvider.translate('ยกเลิก', 'Cancel'), style: const TextStyle(color: Colors.grey))),
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                                  onPressed: () {
                                    Navigator.pop(context);
                                    _signOut();
                                  },
                                  child: Text(appProvider.translate('ออกจากระบบ', 'Sign Out'), style: const TextStyle(color: Colors.white)),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 30),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
      bottomNavigationBar: const CustomNavbar(selectedIndex: 4),
    );
  }

  Widget _buildMenuTile(BuildContext context, IconData icon, String title, VoidCallback onTap) {
    return Container(
      margin: const EdgeInsets.only(bottom: 15),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(15),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 10, offset: const Offset(0, 2))],
      ),
      child: ListTile(
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: Colors.blue.withOpacity(0.1), borderRadius: BorderRadius.circular(10)),
          child: Icon(icon, color: AppConstants.primaryColor),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
        trailing: const Icon(Icons.chevron_right_rounded, color: Colors.grey),
        onTap: onTap,
      ),
    );
  }
}

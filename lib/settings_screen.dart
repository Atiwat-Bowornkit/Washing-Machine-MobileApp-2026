import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'constants.dart';
import 'app_provider.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  @override
  Widget build(BuildContext context) {
    final appProvider = Provider.of<AppProvider>(context);

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(
          appProvider.translate('การตั้งค่า', 'Settings'),
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Theme.of(context).colorScheme.surface,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              appProvider.translate('ทั่วไป', 'General'),
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Theme.of(context).hintColor),
            ),
            const SizedBox(height: 15),
            _buildSettingTile(
              Icons.notifications_active_rounded,
              appProvider.translate('การแจ้งเตือน', 'Notifications'),
              appProvider.translate('เปิดการแจ้งเตือนเมื่อซักผ้าเสร็จ', 'Notify when washing is finished'),
              Switch(
                value: appProvider.notificationsEnabled,
                onChanged: (val) => appProvider.setNotificationsEnabled(val),
                activeColor: AppConstants.primaryColor,
              ),
            ),
            _buildSettingTile(
              Icons.language_rounded,
              appProvider.translate('ภาษา', 'Language'),
              appProvider.language == 'th' ? 'ภาษาไทย' : 'English',
              Icon(Icons.chevron_right_rounded, color: Theme.of(context).hintColor),
              onTap: () => _showLanguageDialog(context, appProvider),
            ),
            _buildSettingTile(
              Icons.dark_mode_rounded,
              appProvider.translate('โหมดมืด (Dark Mode)', 'Dark Mode'),
              appProvider.translate('ปรับเปลี่ยนโทนสีของแอปพลิเคชัน', 'Change application color theme'),
              Switch(
                value: appProvider.isDarkMode,
                onChanged: (val) => appProvider.setDarkMode(val),
                activeColor: AppConstants.primaryColor,
              ),
            ),
            
            const SizedBox(height: 30),
            Text(
              appProvider.translate('เกี่ยวกับแอป', 'About App'),
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Theme.of(context).hintColor),
            ),
            const SizedBox(height: 15),
            _buildSettingTile(
              Icons.info_outline_rounded,
              appProvider.translate('เวอร์ชันแอปพลิเคชัน', 'App Version'),
              '1.0.0 (Build 20260501)',
              null,
            ),
            _buildSettingTile(
              Icons.description_outlined,
              appProvider.translate('ข้อกำหนดและเงื่อนไข', 'Terms and Conditions'),
              appProvider.translate('อ่านรายละเอียดข้อกำหนดการใช้งาน', 'Read terms of use'),
              Icon(Icons.chevron_right_rounded, color: Theme.of(context).hintColor),
              onTap: () {},
            ),
            _buildSettingTile(
              Icons.privacy_tip_outlined,
              appProvider.translate('นโยบายความเป็นส่วนตัว', 'Privacy Policy'),
              appProvider.translate('รายละเอียดการดูแลข้อมูลส่วนบุคคล', 'Privacy policy details'),
              Icon(Icons.chevron_right_rounded, color: Theme.of(context).hintColor),
              onTap: () {},
            ),
          ],
        ),
      ),
    );
  }

  void _showLanguageDialog(BuildContext context, AppProvider appProvider) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(appProvider.translate('เลือกภาษา', 'Select Language')),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: const Text('ภาษาไทย'),
              trailing: appProvider.language == 'th' ? const Icon(Icons.check, color: AppConstants.primaryColor) : null,
              onTap: () {
                appProvider.setLanguage('th');
                Navigator.pop(context);
              },
            ),
            ListTile(
              title: const Text('English'),
              trailing: appProvider.language == 'en' ? const Icon(Icons.check, color: AppConstants.primaryColor) : null,
              onTap: () {
                appProvider.setLanguage('en');
                Navigator.pop(context);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSettingTile(IconData icon, String title, String subtitle, Widget? trailing, {VoidCallback? onTap}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 15),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(Theme.of(context).brightness == Brightness.dark ? 0.1 : 0.02), 
            blurRadius: 10, 
            offset: const Offset(0, 2)
          )
        ],
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: AppConstants.primaryColor.withOpacity(0.1), 
            borderRadius: BorderRadius.circular(12)
          ),
          child: Icon(icon, color: AppConstants.primaryColor),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        subtitle: Text(subtitle, style: TextStyle(color: Theme.of(context).hintColor, fontSize: 13)),
        trailing: trailing,
        onTap: onTap,
      ),
    );
  }
}

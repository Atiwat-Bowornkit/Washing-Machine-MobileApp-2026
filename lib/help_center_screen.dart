import 'package:flutter/material.dart';
import 'constants.dart';
import 'package:url_launcher/url_launcher.dart';

class HelpCenterScreen extends StatelessWidget {
  const HelpCenterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text('ศูนย์ช่วยเหลือ', 
          style: TextStyle(
            color: isDark ? Colors.white : Colors.black87, 
            fontWeight: FontWeight.bold
          )
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios, color: isDark ? Colors.white : Colors.black87),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('คำถามที่พบบ่อย (FAQ)', 
              style: TextStyle(
                fontSize: 18, 
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87
              )
            ),
            const SizedBox(height: 15),
            _buildFAQTile(context, 'เครื่องซักผ้าไม่ทำงานหลังจากกดเริ่ม?', 'ตรวจสอบว่าคุณได้ใส่ผ้าและปิดฝาสนิทแล้วหรือไม่ หากยังไม่ทำงาน ให้ตรวจสอบสถานะเครื่องในแอปหรือแจ้งปัญหาผ่านหน้าเครื่อง'),
            _buildFAQTile(context, 'เงินไม่เข้าหลังจากเติมเงิน?', 'โดยปกติยอดจะอัปเดตทันที หากผ่านไป 5 นาทีแล้วยอดไม่ขึ้น กรุณาเตรียมหลักฐานการโอนและติดต่อเจ้าหน้าที่'),
            _buildFAQTile(context, 'ลืมรหัสผ่านหรือเปลี่ยนอีเมล?', 'คุณสามารถขอรีเซ็ตรหัสผ่านได้ที่หน้าเข้าสู่ระบบ หรือติดต่อศูนย์ช่วยเหลือเพื่อเปลี่ยนข้อมูลบัญชี'),
            
            const SizedBox(height: 30),
            Text('ติดต่อเรา', 
              style: TextStyle(
                fontSize: 18, 
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87
              )
            ),
            const SizedBox(height: 15),
            _buildContactTile(
              context,
              Icons.phone_rounded,
              'เบอร์โทรศัพท์สายด่วน',
              '02-123-4567',
              () => _launchUrl('tel:021234567'),
            ),
            _buildContactTile(
              context,
              Icons.chat_bubble_rounded,
              'LINE Official Account',
              '@sakphajaw',
              () => _launchUrl('https://line.me'),
            ),
            _buildContactTile(
              context,
              Icons.email_rounded,
              'อีเมลติดต่อ',
              'support@sakphajaw.com',
              () => _launchUrl('mailto:support@sakphajaw.com'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFAQTile(BuildContext context, String question, String answer) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(15),
      ),
      child: ExpansionTile(
        title: Text(question, 
          style: TextStyle(
            fontWeight: FontWeight.bold, 
            fontSize: 15,
            color: isDark ? Colors.white : Colors.black87
          )
        ),
        iconColor: isDark ? Colors.white70 : Colors.black54,
        collapsedIconColor: isDark ? Colors.white70 : Colors.black54,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 15),
            child: Text(answer, style: const TextStyle(color: Colors.grey, height: 1.5)),
          ),
        ],
      ),
    );
  }

  Widget _buildContactTile(BuildContext context, IconData icon, String title, String subtitle, VoidCallback onTap) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      margin: const EdgeInsets.only(bottom: 15),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: isDark ? Colors.black.withValues(alpha: 0.2) : Colors.black.withValues(alpha: 0.02), 
            blurRadius: 10, 
            offset: const Offset(0, 2)
          )
        ],
      ),
      child: ListTile(
        leading: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: AppConstants.primaryTextOf(context).withValues(alpha: 0.1), 
            borderRadius: BorderRadius.circular(12)
          ),
          child: Icon(icon, color: AppConstants.primaryTextOf(context)),
        ),
        title: Text(title, 
          style: TextStyle(
            fontWeight: FontWeight.bold, 
            fontSize: 15,
            color: isDark ? Colors.white : Colors.black87
          )
        ),
        subtitle: Text(subtitle, style: TextStyle(color: AppConstants.primaryTextOf(context), fontWeight: FontWeight.w500)),
        trailing: const Icon(Icons.open_in_new_rounded, size: 20, color: Colors.grey),
        onTap: onTap,
      ),
    );
  }

  Future<void> _launchUrl(String urlString) async {
    final Uri url = Uri.parse(urlString);
    if (!await launchUrl(url)) {
      throw Exception('Could not launch $url');
    }
  }
}

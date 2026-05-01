import 'package:flutter/material.dart';
import 'constants.dart';
import 'package:url_launcher/url_launcher.dart';

class HelpCenterScreen extends StatelessWidget {
  const HelpCenterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppConstants.backgroundColor,
      appBar: AppBar(
        title: const Text('ศูนย์ช่วยเหลือ', style: TextStyle(color: Colors.black87, fontWeight: FontWeight.bold)),
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios, color: Colors.black87),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('คำถามที่พบบ่อย (FAQ)', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 15),
            _buildFAQTile('เครื่องซักผ้าไม่ทำงานหลังจากกดเริ่ม?', 'ตรวจสอบว่าคุณได้ใส่ผ้าและปิดฝาสนิทแล้วหรือไม่ หากยังไม่ทำงาน ให้ตรวจสอบสถานะเครื่องในแอปหรือแจ้งปัญหาผ่านหน้าเครื่อง'),
            _buildFAQTile('เงินไม่เข้าหลังจากเติมเงิน?', 'โดยปกติยอดจะอัปเดตทันที หากผ่านไป 5 นาทีแล้วยอดไม่ขึ้น กรุณาเตรียมหลักฐานการโอนและติดต่อเจ้าหน้าที่'),
            _buildFAQTile('ลืมรหัสผ่านหรือเปลี่ยนอีเมล?', 'คุณสามารถขอรีเซ็ตรหัสผ่านได้ที่หน้าเข้าสู่ระบบ หรือติดต่อศูนย์ช่วยเหลือเพื่อเปลี่ยนข้อมูลบัญชี'),
            
            const SizedBox(height: 30),
            const Text('ติดต่อเรา', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 15),
            _buildContactTile(
              Icons.phone_rounded,
              'เบอร์โทรศัพท์สายด่วน',
              '02-123-4567',
              () => _launchUrl('tel:021234567'),
            ),
            _buildContactTile(
              Icons.chat_bubble_rounded,
              'LINE Official Account',
              '@sakphajaw',
              () => _launchUrl('https://line.me'),
            ),
            _buildContactTile(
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

  Widget _buildFAQTile(String question, String answer) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(15),
      ),
      child: ExpansionTile(
        title: Text(question, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 15),
            child: Text(answer, style: const TextStyle(color: Colors.grey, height: 1.5)),
          ),
        ],
      ),
    );
  }

  Widget _buildContactTile(IconData icon, String title, String subtitle, VoidCallback onTap) {
    return Container(
      margin: const EdgeInsets.only(bottom: 15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 10, offset: const Offset(0, 2))],
      ),
      child: ListTile(
        leading: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: Colors.blue.shade50, borderRadius: BorderRadius.circular(12)),
          child: Icon(icon, color: AppConstants.primaryColor),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
        subtitle: Text(subtitle, style: const TextStyle(color: AppConstants.primaryColor, fontWeight: FontWeight.w500)),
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

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import 'animations.dart';
import 'app_provider.dart';
import 'app_tokens.dart';
import 'hero_kit.dart';
import 'report_issue_screen.dart';
import 'sak_art.dart';

/// 26 · ศูนย์ช่วยเหลือ — ค้นหา FAQ (กรองในเครื่อง) · ติดต่อเรา · แจ้งปัญหา
class HelpCenterScreen extends StatefulWidget {
  const HelpCenterScreen({super.key});

  @override
  State<HelpCenterScreen> createState() => _HelpCenterScreenState();
}

class _HelpCenterScreenState extends State<HelpCenterScreen> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<(String, String)> _faqs(AppProvider t) => [
        (
          t.translate('เครื่องซักผ้าไม่ทำงานหลังจากกดเริ่ม?', "The machine doesn't start after I tap start?"),
          t.translate('ตรวจสอบว่าใส่ผ้าและปิดฝาสนิทแล้ว หากยังไม่ทำงาน ให้ดูสถานะเครื่องในแอป หรือแจ้งปัญหาผ่านหน้าเครื่อง',
              'Make sure the laundry is in and the lid is closed. If it still does not start, check the machine status in the app or report it from the machine page.'),
        ),
        (
          t.translate('เงินไม่เข้าหลังจากเติมเงิน?', "My top-up didn't arrive?"),
          t.translate('โดยปกติยอดจะอัปเดตทันที หากผ่านไป 5 นาทีแล้วยอดไม่ขึ้น กรุณาเตรียมหลักฐานการโอนและติดต่อเจ้าหน้าที่',
              'Balances usually update instantly. If it has been 5 minutes, keep your transfer slip and contact us.'),
        ),
        (
          t.translate('ลืมรหัสผ่านหรือเปลี่ยนอีเมล?', 'Forgot password or want to change email?'),
          t.translate('ขอรีเซ็ตรหัสผ่านได้ที่หน้าเข้าสู่ระบบ หรือติดต่อศูนย์ช่วยเหลือเพื่อเปลี่ยนข้อมูลบัญชี',
              'Reset your password from the sign-in page, or contact us to change account details.'),
        ),
      ];

  Future<void> _launchUrl(String urlString) async {
    final Uri url = Uri.parse(urlString);
    if (!await launchUrl(url)) {
      throw Exception('Could not launch $url');
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Provider.of<AppProvider>(context);
    final tk = context.sak;
    final faqs = _faqs(t).where((f) => _query.isEmpty || f.$1.toLowerCase().contains(_query) || f.$2.toLowerCase().contains(_query)).toList();

    return HeroPage(
      heroHeight: 262,
      overlap: 40,
      hero: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HeroTopBar(leading: HeroIconButton.back(context), title: t.translate('ศูนย์ช่วยเหลือ', 'Help center')),
          const SizedBox(height: 12),
          Row(
            children: [
              Mascot(pose: MascotPose.confused, size: 76, semanticLabel: t.translate('แรคคูนสงสัย', 'Curious raccoon')),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t.translate('มีอะไรให้ช่วยไหม?', 'How can we help?'),
                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: Colors.white)),
                    Text(t.translate('ค้นหาคำถาม หรือติดต่อทีมงานได้เลย', 'Search the FAQ or contact the team'),
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: AppColors.onPrimaryMuted)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            height: 48,
            decoration: BoxDecoration(color: tk.surface, borderRadius: BorderRadius.circular(14)),
            child: TextField(
              controller: _search,
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
              style: TextStyle(color: tk.ink),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: t.translate('ค้นหาคำถาม เช่น เงินไม่เข้า', 'Search, e.g. top-up'),
                hintStyle: TextStyle(color: tk.text3, fontSize: 15),
                prefixIcon: Icon(Icons.search_rounded, color: tk.text2, size: 20),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: t.translate('ล้าง', 'Clear'),
                        icon: Icon(Icons.close_rounded, size: 18, color: tk.text3),
                        onPressed: () => setState(() {
                          _search.clear();
                          _query = '';
                        }),
                      ),
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ),
        ],
      ),
      bottom: BottomCta(children: [
        OutlineCtaButton(
          label: t.translate('แจ้งปัญหาเครื่องซักผ้า', 'Report a machine problem'),
          icon: Icons.error_outline_rounded,
          onPressed: () => Navigator.push(context, smoothRoute(const ReportIssueScreen())),
        ),
      ]),
      children: [
        OverlapCard(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CardTitle(t.translate('คำถามที่พบบ่อย', 'Frequently asked questions')),
              const SizedBox(height: 4),
              if (faqs.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(t.translate('ไม่พบคำถามที่ค้นหา ลองคำอื่น หรือติดต่อเรา', 'No matching question — try another word or contact us'),
                      style: TextStyle(fontSize: 13, color: tk.text2)),
                )
              else
                for (var i = 0; i < faqs.length; i++) ...[
                  Divider(height: 1, color: tk.divider),
                  Theme(
                    data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      key: ValueKey('${faqs[i].$1}-$_query'),
                      initiallyExpanded: i == 0,
                      tilePadding: EdgeInsets.zero,
                      childrenPadding: const EdgeInsets.only(bottom: 12),
                      expandedCrossAxisAlignment: CrossAxisAlignment.start,
                      iconColor: tk.text2,
                      collapsedIconColor: tk.text2,
                      title: Text(faqs[i].$1, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: tk.ink)),
                      children: [Text(faqs[i].$2, style: TextStyle(color: tk.text2, fontSize: 13, height: 1.55))],
                    ),
                  ),
                ],
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 10),
          child: Text(t.translate('ติดต่อเรา', 'Contact us'), style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: tk.ink)),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              Expanded(
                child: _ContactCard(
                  icon: Icons.phone_outlined,
                  title: t.translate('สายด่วน', 'Hotline'),
                  subtitle: '02-123-4567',
                  onTap: () => _launchUrl('tel:021234567'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _ContactCard(
                  icon: Icons.mail_outline_rounded,
                  title: t.translate('อีเมล', 'Email'),
                  subtitle: t.translate('ตอบภายใน 24 ชม.', 'Reply within 24 h'),
                  onTap: () => _launchUrl('mailto:support@sakphajaw.com'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: _ContactCard(
            icon: Icons.chat_bubble_outline_rounded,
            title: 'LINE Official Account',
            subtitle: '@sakphajaw',
            onTap: () => _launchUrl('https://line.me'),
          ),
        ),
      ],
    );
  }
}

/// การ์ดติดต่อ (ไอคอนเปล่า ไม่มีกล่องสี)
class _ContactCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  const _ContactCard({required this.icon, required this.title, required this.subtitle, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final tk = context.sak;
    return SoftCard(
      margin: EdgeInsets.zero,
      radius: 20,
      padding: const EdgeInsets.all(14),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 24, color: tk.primaryText),
          const SizedBox(height: 10),
          Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: tk.ink)),
          Text(subtitle, style: TextStyle(fontSize: 13, color: tk.text2)),
        ],
      ),
    );
  }
}

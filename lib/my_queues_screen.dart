import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app_provider.dart';
import 'app_tokens.dart';
import 'dorm_booking_ui.dart';
import 'hero_kit.dart';
import 'sak_art.dart';

/// หน้ารายการคิวของฉัน (เปิดจากการ์ด "คิวของฉัน" หน้าแรก / Dialog ยังไม่ถึงคิว)
/// ใช้ MyQueuesSection เดิมทั้งหมด (logic คิวไม่เปลี่ยน)
class MyQueuesScreen extends StatelessWidget {
  const MyQueuesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Provider.of<AppProvider>(context);
    final tk = context.sak;
    return HeroPage(
      heroHeight: 176,
      overlap: 0,
      hero: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HeroTopBar(leading: HeroIconButton.back(context), title: t.translate('คิวของฉัน', 'My queue')),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              t.translate('ทุกเครื่องที่คุณจองไว้ เรียงตามเวลาที่จะได้ซัก', 'Every machine you booked, sorted by when you can wash'),
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: AppColors.onPrimaryMuted),
            ),
          ),
        ],
      ),
      children: [
        const SizedBox(height: 16),
        MyQueuesSection(
          showTitle: false,
          emptyState: SoftCard(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
            child: Column(
              children: [
                SakArt.ticket(size: 64),
                const SizedBox(height: 14),
                Text(t.translate('ยังไม่มีคิว', 'No queue yet'),
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: tk.ink)),
                const SizedBox(height: 4),
                Text(
                  t.translate('เลือกหอพักแล้วกด "จองคิว" ระบบจะเลือกเครื่องที่ได้ซักเร็วสุดให้',
                      'Pick a dormitory and tap "Book" — we choose the soonest machine for you'),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 13, color: tk.text2, height: 1.45),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

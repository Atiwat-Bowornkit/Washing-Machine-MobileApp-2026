import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_buttons.dart';
import '../app_provider.dart';
import '../app_theme.dart';
import '../app_tokens.dart';
import '../hero_kit.dart';
import '../sak_art.dart';

/// หน้า demo component กลาง (Hero A) + ภาพวาด SVG — ไม่ต่อ Firebase
///
///   flutter run -t lib/dev/hero_kit_gallery_main.dart
void main() => runApp(ChangeNotifierProvider(create: (_) => AppProvider(), child: const _App()));

class _App extends StatefulWidget {
  const _App();
  @override
  State<_App> createState() => _AppState();
}

class _AppState extends State<_App> {
  bool _dark = false;
  int _step = 1;

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(Brightness.light),
        darkTheme: buildAppTheme(Brightness.dark),
        themeMode: _dark ? ThemeMode.dark : ThemeMode.light,
        home: Builder(
          builder: (context) => HeroPage(
            heroHeight: 330,
            overlap: 40,
            hero: Column(
              children: [
                HeroTopBar(
                  leading: HeroIconButton(Icons.dark_mode_outlined, tooltip: 'dark', onTap: () => setState(() => _dark = !_dark)),
                  title: 'Hero kit',
                  trailing: HeroIconButton(Icons.notifications_none_rounded, badge: true, onTap: () {}),
                ),
                const SizedBox(height: 12),
                GestureDetector(onTap: () => setState(() => _step = (_step + 1) % 4), child: StepBar4(current: _step)),
                const SizedBox(height: 14),
                const Wrap(spacing: 8, children: [
                  HeroChip('กำลังรอคิว · เครื่อง 01'),
                  HeroChip('กำลังซัก', dotColor: AppColors.heroDot),
                ]),
                const SizedBox(height: 10),
                const CountdownBig('07:42'),
                const SizedBox(height: 8),
                const WarmPill('ถ้าจองตอนนี้ ได้คิวที่ 2'),
              ],
            ),
            bottom: BottomCta(children: [
              PrimaryButton(label: 'ปุ่มหลัก', onPressed: () {}),
              OutlineCtaButton(label: 'ปุ่มรอง', onPressed: () {}),
            ]),
            children: [
              const StatGrid(items: [
                StatItem('ราคา', '฿20'),
                StatItem('เวลาซัก', '45 น.'),
                StatItem('ความจุ', '10 กก.'),
                StatItem('ยี่ห้อ', 'LG'),
              ]),
              const SizedBox(height: 14),
              SoftCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const CardTitle('ภาพวาด SakArt'),
                  const SizedBox(height: 12),
                  Wrap(spacing: 18, runSpacing: 18, crossAxisAlignment: WrapCrossAlignment.end, children: [
                    SakArt.washer(badge: '05'),
                    SakArt.washer(water: true, badge: '10น.', badgeColor: AppColors.primary, badgeTextColor: Colors.white),
                    SakArt.washer(badge: 'เสร็จ', badgeColor: AppColors.success, badgeTextColor: Colors.white),
                    SakArt.washer(badge: '!', badgeColor: AppColors.danger, badgeTextColor: Colors.white),
                    SakArt.washerClothes(hasClothes: true, size: 44),
                    SakArt.washerClothes(hasClothes: false, size: 44),
                    SakArt.coin(),
                    SakArt.ticket(number: '2'),
                    SakArt.building(),
                    SakArt.savedBuilding(size: 34),
                    SakArt.tagCode(size: 40),
                    SakArt.scanPhone(),
                    SakArt.envelope(size: 90),
                    SakArt.star(),
                  ]),
                ]),
              ),
              const SizedBox(height: 14),
              SizedBox(
                height: 130,
                child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 20), children: [
                  for (final p in MascotPose.values) Padding(padding: const EdgeInsets.only(right: 12), child: Mascot(pose: p, size: 110)),
                ]),
              ),
              const SizedBox(height: 14),
              // ไอคอน duotone (รอบ 2) — 4 แบบ: ปกติ · แท็บที่เลือก · แท็บที่ไม่เลือก · อ่านแล้ว
              SoftCard(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const CardTitle('ไอคอน SakIcon'),
                  const SizedBox(height: 12),
                  for (final v in DuoIconVariant.values) ...[
                    Text(v.name, style: TextStyle(fontSize: 12, color: context.sak.text2)),
                    const SizedBox(height: 4),
                    Wrap(spacing: 10, runSpacing: 8, children: [for (final n in SakIconName.values) SakIcon(n, size: 28, variant: v)]),
                    const SizedBox(height: 10),
                  ],
                ]),
              ),
              const SizedBox(height: 14),
              // BigDuration + HeroNote (หน้า 14/14b) บนพื้น Hero
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 20),
                padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
                decoration: BoxDecoration(color: heroColorOf(context), borderRadius: BorderRadius.circular(24)),
                child: Column(children: [
                  const BigDuration(seconds: 45 * 60, label: 'ใช้เวลาซัก', caption: 'ถ้าเริ่มตอนนี้ เสร็จประมาณ 15:07 น.'),
                  const SizedBox(height: 12),
                  const HeroNote(icon: Icons.schedule_rounded, text: 'เริ่มก่อน 15:30 น. ไม่งั้นคิวจะส่งต่อให้คนถัดไป'),
                  const SizedBox(height: 16),
                  const BigDuration(seconds: 15, label: 'ใช้เวลาซัก (demoMode)'),
                  const SizedBox(height: 12),
                  const HeroNote(icon: Icons.check_rounded, text: 'ไม่ต้องจองคิว ใส่ผ้า ปิดฝา แล้วกดเริ่มได้เลย', tone: HeroNoteTone.glass),
                  const SizedBox(height: 16),
                  SakIcon.scanOnPrimary(size: 28),
                ]),
              ),
              const SizedBox(height: 14),
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 20),
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: heroColorOf(context), borderRadius: BorderRadius.circular(24)),
                child: const Center(
                  child: HeroRing(progress: 0.62, topLabel: 'เหลือเวลา', time: '24:10', bottomLabel: 'เสร็จประมาณ 15:07 น.'),
                ),
              ),
              const SizedBox(height: 14),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20),
                child: HighlightBanner(text: 'ถึงคิวแล้ว · เหลือ 07:42', icon: Icons.notifications_active_outlined, actionLabel: 'ไปเริ่มซัก'),
              ),
              const SizedBox(height: 14),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20),
                child: Wrap(spacing: 8, runSpacing: 8, children: [
                  StatusPill('ว่าง 2/4', tone: StatusTone.free),
                  StatusPill('เต็ม 0/2', tone: StatusTone.warn),
                  StatusPill('ปิด', tone: StatusTone.maint),
                  StatusPill('กำลังซัก', tone: StatusTone.washing),
                  StatusPill('รอเอาผ้าออก', tone: StatusTone.warn),
                  StatusPill('ปิดปรับปรุง', tone: StatusTone.maint),
                  StatusPill('ออฟไลน์', tone: StatusTone.offline),
                ]),
              ),
              const SizedBox(height: 14),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 20),
                child: InfoLine(Icons.notifications_none_rounded, 'เราจะแจ้งเตือนเมื่อใกล้ถึงคิว ไม่ต้องรอหน้าเครื่อง'),
              ),
            ],
          ),
        ),
      );
}

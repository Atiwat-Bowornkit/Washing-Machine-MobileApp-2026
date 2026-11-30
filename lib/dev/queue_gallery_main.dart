import 'package:flutter/material.dart';

import '../app_buttons.dart';
import '../app_theme.dart';
import '../app_tokens.dart';
import '../step_stack.dart';

/// หน้า gallery สำหรับดู UI "การ์ดซ้อนตามขั้นตอน" ด้วยข้อมูลปลอม (ไม่ต่อ Firebase)
///
///   flutter run -t lib/dev/queue_gallery_main.dart
///
/// ใช้ตรวจจอเล็ก / dark mode / ตัวอักษรใหญ่ / สถานะที่ทำให้เกิดจริงยาก (คิวเต็ม, โหลดไม่สำเร็จ)
void main() => runApp(const _GalleryApp());

class _GalleryApp extends StatefulWidget {
  const _GalleryApp();

  @override
  State<_GalleryApp> createState() => _GalleryAppState();
}

class _GalleryAppState extends State<_GalleryApp> {
  bool _dark = false;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(Brightness.light),
      darkTheme: buildAppTheme(Brightness.dark),
      themeMode: _dark ? ThemeMode.dark : ThemeMode.light,
      home: Builder(
        builder: (context) => Scaffold(
          backgroundColor: context.sak.background,
          appBar: AppBar(
            title: const Text('Queue UI gallery'),
            actions: [
              IconButton(
                tooltip: 'สลับ dark mode',
                icon: Icon(_dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
                onPressed: () => setState(() => _dark = !_dark),
              ),
            ],
          ),
          body: const _ComponentsPage(),
        ),
      ),
    );
  }
}

class _ComponentsPage extends StatelessWidget {
  const _ComponentsPage();

  @override
  Widget build(BuildContext context) {
    final soon = DateTime.now().add(const Duration(minutes: 1));
    Widget section(String t) => Padding(
          padding: const EdgeInsets.fromLTRB(0, 28, 0, 10),
          child: Text(t, style: AppText.title.copyWith(color: context.sak.ink)),
        );

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        section('StepCard · 4 บทบาท'),
        for (final tone in StepCardTone.values) ...[
          StepCard(
            tone: tone,
            title: StepCardTitle(tone.name, onDark: tone.onDark),
            chip: const StepChip(kind: StepChipKind.washing, label: 'กำลังซัก'),
            children: [
              StatSplit(
                leftLabel: 'คิวของคุณ',
                leftValue: '2',
                rightLabel: 'ซักได้ประมาณ',
                rightValue: '15:20 น.',
                rightSub: 'อีก 1 คิวก่อนถึงคุณ',
                onDark: tone.onDark,
              ),
              StepProgressBar(value: 0.3, onDark: tone.onDark),
              NoteRow(icon: Icons.notifications_none_rounded, text: 'ไม่ต้องรอหน้าเครื่อง เราจะแจ้งเตือนเมื่อถึงคิว', onDark: tone.onDark),
            ],
          ),
          const SizedBox(height: 20),
        ],
        section('StepStack · ขั้นที่ 3'),
        StepStack(
          current: 3,
          caption: 'ขั้นที่ 3 จาก 4',
          done: const [DoneStepData('จองคิวแล้ว', '14:02 น.'), DoneStepData('รอคิวเสร็จ', '15:20 น.')],
          contentKey: 'turn',
          peeks: 1,
          nextHint: 'ถัดไป: ซัก',
          front: StepCard(
            tone: StepCardTone.action,
            title: const StepCardTitle('ถึงคิวของคุณแล้ว!', large: true, onDark: true),
            chip: const StepChip(kind: StepChipKind.turn, label: 'ถึงคิวคุณ'),
            children: [
              Center(child: CountdownText(until: soon, style: AppText.display.copyWith(color: Colors.white))),
            ],
          ),
        ),
        section('StepChip'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [for (final k in StepChipKind.values) StepChip(kind: k, label: k.name)],
        ),
        section('ปุ่ม'),
        PrimaryButton(label: 'จองคิว (ซักได้ 15:20 น.)', icon: Icons.add_rounded, onPressed: () {}),
        const SizedBox(height: 8),
        SoftButton(label: 'จองไว้ก่อน (มาภายใน 10 นาที)', onPressed: () {}),
        const SizedBox(height: 8),
        DangerButton(label: 'ยกเลิกคิว', onPressed: () {}),
        const SizedBox(height: 16),
        UrgentButton(label: 'เริ่มซักผ้า', withTime: (t) => 'เริ่มซักผ้า · เหลือ $t', until: soon, onPressed: () {}),
        const SizedBox(height: 8),
        InlineLinkButton(prefix: 'พบปัญหากับเครื่องนี้? ', link: 'แจ้งปัญหา', onPressed: () {}),
        section('กำลังโหลด'),
        const StackSkeleton(),
        const SizedBox(height: 40),
      ],
    );
  }
}

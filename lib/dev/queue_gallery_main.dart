import 'package:flutter/material.dart';

import 'package:provider/provider.dart';

import '../app_buttons.dart';
import '../app_provider.dart';
import '../app_theme.dart';
import '../app_tokens.dart';
import '../dorm_booking_service.dart';
import '../queue_screen.dart';
import '../queue_view_state.dart';
import '../sensor_service.dart';
import '../step_stack.dart';

/// หน้า gallery สำหรับดู UI "การ์ดซ้อนตามขั้นตอน" ด้วยข้อมูลปลอม (ไม่ต่อ Firebase)
///
///   flutter run -t lib/dev/queue_gallery_main.dart
///
/// ใช้ตรวจจอเล็ก / dark mode / ตัวอักษรใหญ่ / สถานะที่ทำให้เกิดจริงยาก (คิวเต็ม, โหลดไม่สำเร็จ)
void main() => runApp(ChangeNotifierProvider(create: (_) => AppProvider(), child: const _GalleryApp()));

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
          body: const _StatesPage(),
          floatingActionButton: FloatingActionButton.extended(
            icon: const Icon(Icons.widgets_outlined),
            label: const Text('Components'),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (ctx) => Scaffold(
                backgroundColor: ctx.sak.background,
                appBar: AppBar(title: const Text('Components')),
                body: const _ComponentsPage(),
              ),
            )),
          ),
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

// ============================================================
// ทุกสถานะของหน้าคิว (ข้อมูลปลอม)
// ============================================================
class _StatesPage extends StatelessWidget {
  const _StatesPage();

  static QueueViewState fake(
    QueueMode mode, {
    int step = 1,
    bool busy = false,
    bool maint = false,
    bool offline = false,
    int length = 0,
    int position = 0,
    Duration eta = const Duration(minutes: 78),
    Duration? expires,
    Duration? rest,
    bool restAhead = false,
  }) {
    final now = DateTime.now();
    return QueueViewState(
      mode: mode,
      step: step,
      isBusy: busy,
      isMaintenance: maint,
      isOffline: offline,
      clothesDetected: false,
      finishTime: busy ? now.add(const Duration(minutes: 23)) : null,
      queueLength: length,
      position: position,
      myDocId: position > 0 ? 'me' : null,
      myCreated: position > 0 ? now.subtract(const Duration(minutes: 12)) : null,
      myTurnStarted: step == 3 ? now.subtract(const Duration(seconds: 20)) : null,
      myExpiresAt: expires == null ? null : now.add(expires),
      restUntil: rest == null ? null : now.add(rest),
      etaAt: now.add(eta),
      restAhead: restAhead,
    );
  }

  @override
  Widget build(BuildContext context) {
    final cases = <(String, QueueViewState?, bool, BookingPlan?)>[
      ('(1) เครื่องว่าง', fake(QueueMode.free), false, null),
      ('(2) กำลังซัก · ยังไม่จอง', fake(QueueMode.canJoin, busy: true, length: 1), false, null),
      ('(2) + ระบบเลือกเครื่องอื่น (D3)', fake(QueueMode.canJoin, busy: true, length: 3), false, _otherMachinePlan()),
      ('(3) คิวเต็ม', fake(QueueMode.full, busy: true, length: 5, eta: const Duration(hours: 3)), false, null),
      ('(4) อยู่ในคิว', fake(QueueMode.waiting, step: 2, busy: true, length: 3, position: 2), false, null),
      ('(5) คิวถัดไป', fake(QueueMode.next, step: 2, busy: true, length: 1, position: 1, eta: const Duration(minutes: 28)), false, null),
      ('(6a) พักเครื่อง · ยังไม่จอง', fake(QueueMode.resting, rest: const Duration(minutes: 18), eta: const Duration(minutes: 18)), false, null),
      ('(6b) พักเครื่อง · คิวแรก', fake(QueueMode.resting, step: 2, length: 1, position: 1, rest: const Duration(minutes: 18)), false, null),
      ('(7) ถึงคิว + นับถอยหลัง', fake(QueueMode.myTurnTimed, step: 3, length: 1, position: 1, expires: const Duration(minutes: 7, seconds: 42)), false, null),
      ('(7) ถึงคิว · ยังไม่เปิดเวลา', fake(QueueMode.myTurn, step: 3, length: 1, position: 1), false, null),
      ('(8) ปิดปรับปรุง (จองไว้)', fake(QueueMode.unavailable, maint: true, length: 2, position: 2), false, null),
      ('(8) ขาดการเชื่อมต่อ', fake(QueueMode.unavailable, offline: true), false, null),
      ('(9) โหลดไม่สำเร็จ', null, true, null),
      ('กำลังโหลด', null, false, null),
    ];
    return ListView(
      children: [
        for (final c in cases)
          ListTile(
            title: Text(c.$1),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _StatePreview(title: c.$1, state: c.$2, error: c.$3, plan: c.$4))),
          ),
      ],
    );
  }

  static BookingPlan _otherMachinePlan() => BookingPlan(
        slots: [
          BookingSlot(
            washerId: 'other',
            washerName: 'เครื่อง 03',
            location: '',
            price: 20,
            durationMinutes: 45,
            start: DateTime.now().add(const Duration(minutes: 35)),
            startNow: false,
            restBefore: false,
            position: 1,
          ),
        ],
        requested: 1,
        alreadyBooked: 0,
        limit: 3,
      );
}

class _StatePreview extends StatelessWidget {
  final String title;
  final QueueViewState? state;
  final bool error;
  final BookingPlan? plan;
  const _StatePreview({required this.title, required this.state, required this.error, this.plan});

  @override
  Widget build(BuildContext context) {
    final t = Provider.of<AppProvider>(context);
    void toast(String s) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));
    return Scaffold(
      backgroundColor: context.sak.background,
      appBar: AppBar(title: Text(title)),
      body: QueueView(
        t: t,
        state: state,
        error: error,
        washerId: 'w01',
        washerName: 'เครื่อง 01',
        price: 20,
        durationMinutes: 45,
        plan: plan,
        sensor: Stream.value(LiveSensorData(weightKg: 0.4, hasClothes: true, updatedAt: DateTime.now())),
        capacity: Future.value(10.0),
        onBook: () => toast('จองคิว'),
        onStartWash: () => toast('เริ่มซัก'),
        onLeave: () async {
          final ok = await showLeaveQueueDialog(context, t, state?.position ?? 1);
          toast('ยกเลิกคิว: $ok');
        },
        onRetry: () => toast('ลองใหม่'),
        onOtherMachines: () => toast('ดูเครื่องอื่น'),
        onSensor: () => toast('เซนเซอร์'),
        onTimePassed: () {},
      ),
    );
  }
}

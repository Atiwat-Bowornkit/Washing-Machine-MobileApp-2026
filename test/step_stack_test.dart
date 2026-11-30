import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_dashboard/app_buttons.dart';
import 'package:smart_dashboard/app_theme.dart';
import 'package:smart_dashboard/step_stack.dart';

/// การ์ดซ้อนตามขั้นตอน: จอเล็ก 360×640 + ตัวอักษรใหญ่ 130% ต้องไม่ล้น (overflow = test fail)
/// และปุ่มทุกปุ่มสูง ≥ 44
void main() {
  const longThai = 'ไปที่เครื่องซักผ้า 01 ชั้น 2 แล้วกด "เริ่มซักผ้า" · ไม่เริ่มภายใน 15:30 น. คิวจะส่งต่อให้คนถัดไป';

  Widget screen(Brightness b, StepCardTone tone) {
    final onDark = tone.onDark;
    return MaterialApp(
      theme: buildAppTheme(b),
      home: Scaffold(
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            StepStack(
              current: 3,
              caption: 'ขั้นที่ 3 จาก 4',
              done: const [DoneStepData('จองคิวแล้ว', '14:02 น.'), DoneStepData('รอคิวเสร็จ', '15:20 น.')],
              contentKey: tone,
              peeks: 1,
              hintNext: true,
              nextHint: 'ถัดไป: ซัก',
              front: StepCard(
                tone: tone,
                title: StepCardTitle('ถึงคิวของคุณแล้ว!', large: true, onDark: onDark),
                chip: const StepChip(kind: StepChipKind.turn, label: 'ถึงคิวคุณ'),
                children: [
                  StatSplit(
                    leftLabel: 'คิวของคุณ',
                    leftValue: '5',
                    leftUnit: '/ 5',
                    rightLabel: 'ซักได้ประมาณ',
                    rightValue: '15:20 น.',
                    rightSub: 'อีก 4 คิวก่อนถึงคุณ',
                    onDark: onDark,
                  ),
                  CountdownText(until: DateTime.now().add(const Duration(minutes: 7)), style: const TextStyle(fontSize: 64)),
                  StepProgressBar(value: 0.4, onDark: onDark),
                  NoteRow(icon: Icons.notifications_none_rounded, text: longThai, onDark: onDark),
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar: BottomActionBar(children: [
          UrgentButton(label: 'เริ่มซักผ้า', withTime: (t) => 'เริ่มซักผ้า · เหลือ $t', until: DateTime.now().add(const Duration(minutes: 7)), onPressed: () {}),
          DangerButton(label: 'ยกเลิกคิว', compact: true, onPressed: () {}),
        ]),
      ),
    );
  }

  for (final b in Brightness.values) {
    for (final tone in StepCardTone.values) {
      for (final scale in [1.0, 1.3]) {
        testWidgets('360×640 · ${b.name} · ${tone.name} · text ×$scale', (tester) async {
          tester.view.physicalSize = const Size(360, 640);
          tester.view.devicePixelRatio = 1;
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.view.reset);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

          await tester.pumpWidget(screen(b, tone));
          await tester.pump(const Duration(milliseconds: 400));

          expect(tester.takeException(), isNull);
          for (final e in find.byType(TextButton).evaluate()) {
            expect(tester.getSize(find.byWidget(e.widget)).height, greaterThanOrEqualTo(44));
          }
          expect(find.text('ขั้นที่ 3 จาก 4'), findsOneWidget);

          // หยุด timer ของ SecondTicker / UrgentButton ก่อนจบ test
          await tester.pumpWidget(const SizedBox());
        });
      }
    }
  }

  test('formatMmss', () {
    expect(formatMmss(462), '07:42');
    expect(formatMmss(-5), '00:00');
    expect(formatMmss(3725), '1:02:05');
  });
}

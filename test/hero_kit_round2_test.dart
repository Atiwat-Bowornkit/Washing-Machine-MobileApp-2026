import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_dashboard/app_provider.dart';
import 'package:smart_dashboard/app_theme.dart';
import 'package:smart_dashboard/app_tokens.dart';
import 'package:smart_dashboard/hero_kit.dart';
import 'package:smart_dashboard/navbar.dart';

Widget _wrap(Widget child, {Brightness b = Brightness.light}) => ChangeNotifierProvider(
      create: (_) => AppProvider(),
      child: MaterialApp(theme: buildAppTheme(b), home: Scaffold(body: Center(child: child))),
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('BigDuration: minutes, and seconds under 1 minute (demoMode)', (tester) async {
    await tester.pumpWidget(_wrap(const Column(children: [
      BigDuration(seconds: 45 * 60, label: 'ใช้เวลาซัก', caption: 'เสร็จประมาณ 15:07 น.'),
      BigDuration(seconds: 15, label: 'demo'),
    ])));
    await tester.pump();
    expect(find.text('45 นาที'), findsOneWidget);
    expect(find.text('15 วินาที'), findsOneWidget);
    expect(find.text('เสร็จประมาณ 15:07 น.'), findsOneWidget);
  });

  testWidgets('HeroNote and StatusPill render text (no colour-only status)', (tester) async {
    await tester.pumpWidget(_wrap(const Column(children: [
      HeroNote(icon: Icons.schedule_rounded, text: 'เริ่มก่อน 15:30 น.'),
      HeroNote(icon: Icons.check_rounded, text: 'ไม่ต้องจองคิว', tone: HeroNoteTone.glass),
      StatusPill('เต็ม 0/2', tone: StatusTone.warn),
    ])));
    expect(find.text('เริ่มก่อน 15:30 น.'), findsOneWidget);
    expect(find.text('ไม่ต้องจองคิว'), findsOneWidget);
    expect(find.text('เต็ม 0/2'), findsOneWidget);
  });

  for (final b in Brightness.values) {
    testWidgets('CustomNavbar uses duotone icons · ${b.name}', (tester) async {
      await tester.pumpWidget(_wrap(const CustomNavbar(selectedIndex: 0), b: b));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(SvgPicture), findsNWidgets(5));
      expect(find.byType(Icon), findsNothing);
    });
  }
}

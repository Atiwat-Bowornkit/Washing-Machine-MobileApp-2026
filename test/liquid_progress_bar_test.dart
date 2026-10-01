import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_dashboard/liquid_progress_bar.dart';

Widget _host(Widget child, {bool disableAnimations = false, ThemeData? theme}) {
  return MaterialApp(
    theme: theme,
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: disableAnimations),
      child: Scaffold(body: Center(child: child)),
    ),
  );
}

void main() {
  testWidgets('shows rounded percentage and wash phase', (tester) async {
    await tester.pumpWidget(_host(
      const LiquidProgressBar(progress: 42.4, size: 200),
    ));
    expect(find.text('42%'), findsOneWidget);
    expect(find.text('กำลังซัก'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('clamps out-of-range and NaN progress', (tester) async {
    await tester.pumpWidget(_host(
      const LiquidProgressBar(progress: 250, size: 200),
    ));
    expect(find.text('100%'), findsOneWidget);
    expect(find.text('ซักเสร็จแล้ว'), findsOneWidget);

    await tester.pumpWidget(_host(
      const LiquidProgressBar(progress: -10, size: 200),
    ));
    expect(find.text('0%'), findsOneWidget);

    await tester.pumpWidget(_host(
      const LiquidProgressBar(progress: double.nan, size: 200),
    ));
    expect(find.text('0%'), findsOneWidget);
  });

  testWidgets('isSpinning changes phase text and exposes semantics',
      (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_host(
      const LiquidProgressBar(progress: 80, isSpinning: true, size: 200),
    ));
    expect(find.text('กำลังปั่นแห้ง'), findsOneWidget);
    expect(
      tester.getSemantics(find.byType(LiquidProgressBar)),
      matchesSemantics(
        label: 'ความคืบหน้าการซัก',
        value: '80 เปอร์เซ็นต์, กำลังปั่นแห้ง',
      ),
    );
    handle.dispose();
  });

  testWidgets('toggling isSpinning and progress animates without errors',
      (tester) async {
    Widget build(double p, bool spin) =>
        _host(LiquidProgressBar(progress: p, isSpinning: spin, size: 180));

    await tester.pumpWidget(build(10, false));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpWidget(build(60, true));
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pumpWidget(build(60, false));
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('keeps animating normally and stops when reduce-motion is on',
      (tester) async {
    await tester.pumpWidget(_host(
      const LiquidProgressBar(progress: 50, size: 200),
    ));
    await tester.pump(const Duration(seconds: 2));
    expect(tester.binding.transientCallbackCount, greaterThan(0));

    await tester.pumpWidget(_host(
      const LiquidProgressBar(progress: 50, size: 200),
      disableAnimations: true,
    ));
    await tester.pumpAndSettle();
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('fills available space and supports dark theme and no label',
      (tester) async {
    await tester.pumpWidget(_host(
      const SizedBox(
        width: 150,
        height: 300,
        child: LiquidProgressBar(progress: 30, showLabel: false),
      ),
      theme: ThemeData.dark(),
    ));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.getSize(find.byType(LiquidProgressBar)), const Size(150, 300));
    expect(find.text('30%'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('falls back to default size when unbounded', (tester) async {
    await tester.pumpWidget(_host(
      const Column(children: [LiquidProgressBar(progress: 30)]),
    ));
    final drum = find.descendant(
      of: find.byType(LiquidProgressBar),
      matching: find.byType(SizedBox),
    );
    expect(
      tester.getSize(drum.first),
      const Size.square(LiquidProgressBar.defaultSize),
    );
  });
}

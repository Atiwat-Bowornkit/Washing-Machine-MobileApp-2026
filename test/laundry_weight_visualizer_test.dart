import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_dashboard/laundry_weight_visualizer.dart';

Widget _host(Widget child, {bool disableAnimations = false, ThemeData? theme}) {
  return MaterialApp(
    theme: theme,
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: disableAnimations),
      child: Scaffold(
        body: Center(child: SizedBox(width: 260, child: child)),
      ),
    ),
  );
}

void main() {
  group('LoadLevel thresholds', () {
    test('below 50% is good', () {
      expect(LaundryWeightVisualizer.levelFor(0, 10), LoadLevel.good);
      expect(LaundryWeightVisualizer.levelFor(4.9, 10), LoadLevel.good);
    });

    test('50% to 90% inclusive is optimum', () {
      expect(LaundryWeightVisualizer.levelFor(5.0, 10), LoadLevel.optimum);
      expect(LaundryWeightVisualizer.levelFor(9.0, 10), LoadLevel.optimum);
    });

    test('above 90% is critical, including overload', () {
      expect(LaundryWeightVisualizer.levelFor(9.1, 10), LoadLevel.critical);
      expect(LaundryWeightVisualizer.levelFor(14, 10), LoadLevel.critical);
    });

    test('invalid inputs are treated as empty', () {
      expect(LaundryWeightVisualizer.ratioOf(5, 0), 0);
      expect(LaundryWeightVisualizer.ratioOf(-3, 10), 0);
      expect(LaundryWeightVisualizer.ratioOf(double.nan, 10), 0);
    });
  });

  testWidgets('green state shows good-to-go text and no warning',
      (tester) async {
    await tester.pumpWidget(_host(
      const LaundryWeightVisualizer(currentWeight: 3, maxCapacity: 10),
    ));
    await tester.pumpAndSettle();
    expect(find.text(LaundryWeightVisualizer.goodText), findsOneWidget);
    expect(find.text(LaundryWeightVisualizer.warningText), findsNothing);
    expect(find.textContaining('3.0 / 10.0 กก.', findRichText: true), findsOneWidget);
  });

  testWidgets('yellow state shows optimum text', (tester) async {
    await tester.pumpWidget(_host(
      const LaundryWeightVisualizer(currentWeight: 7, maxCapacity: 10),
    ));
    await tester.pumpAndSettle();
    expect(find.text(LaundryWeightVisualizer.optimumText), findsOneWidget);
    expect(find.text(LaundryWeightVisualizer.warningText), findsNothing);
  });

  testWidgets('red state shows the warning text', (tester) async {
    await tester.pumpWidget(_host(
      const LaundryWeightVisualizer(currentWeight: 9.5, maxCapacity: 10),
    ));
    await tester.pumpAndSettle();
    expect(find.text('น้ำหนักใกล้เกินพิกัดแล้ว!'), findsOneWidget);
    expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);
  });

  testWidgets('weight updates animate smoothly to the new value',
      (tester) async {
    await tester.pumpWidget(_host(
      const LaundryWeightVisualizer(currentWeight: 2, maxCapacity: 10),
    ));
    await tester.pumpAndSettle();

    await tester.pumpWidget(_host(
      const LaundryWeightVisualizer(currentWeight: 8, maxCapacity: 10),
    ));
    await tester.pump(const Duration(milliseconds: 200));

    final readout = tester.widget<Text>(find.byWidgetPredicate(
        (w) => w is Text && w.textSpan is TextSpan && w.data == null));
    final mid = ((readout.textSpan! as TextSpan).children!.first as TextSpan).text;
    expect(mid, isNot('2.0'));
    expect(mid, isNot('8.0'));

    await tester.pumpAndSettle();
    expect(find.textContaining('8.0 / 10.0 กก.', findRichText: true), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('reduced motion jumps straight to the target', (tester) async {
    await tester.pumpWidget(_host(
      const LaundryWeightVisualizer(currentWeight: 2, maxCapacity: 10),
      disableAnimations: true,
    ));
    await tester.pumpWidget(_host(
      const LaundryWeightVisualizer(currentWeight: 8, maxCapacity: 10),
      disableAnimations: true,
    ));
    await tester.pump();
    expect(find.textContaining('8.0 / 10.0 กก.', findRichText: true), findsOneWidget);
  });

  testWidgets('exposes one semantics node with value and live region on red',
      (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_host(
      const LaundryWeightVisualizer(currentWeight: 9.5, maxCapacity: 10),
    ));
    await tester.pumpAndSettle();

    expect(
      tester.getSemantics(find.byType(LaundryWeightVisualizer)),
      matchesSemantics(
        label: 'น้ำหนักผ้า',
        value: '9.5 จาก 10.0 กิโลกรัม, 95 เปอร์เซ็นต์, '
            'น้ำหนักใกล้เกินพิกัดแล้ว!',
        isLiveRegion: true,
      ),
    );
    handle.dispose();
  });

  testWidgets('overload and dark theme render without errors', (tester) async {
    await tester.pumpWidget(_host(
      const LaundryWeightVisualizer(currentWeight: 25, maxCapacity: 10),
      theme: ThemeData.dark(),
    ));
    await tester.pumpAndSettle();
    expect(find.text('น้ำหนักใกล้เกินพิกัดแล้ว!'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

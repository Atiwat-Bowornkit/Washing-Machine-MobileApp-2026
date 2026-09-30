import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_dashboard/machine_status_card.dart';
import 'package:smart_dashboard/store_dashboard.dart';

Future<List<MachineData>> _instant() async => mockMachines;

Future<void> _pumpDashboard(
  WidgetTester tester, {
  double width = 400,
  double height = 1400,
  MachineLoader loader = _instant,
  bool disableAnimations = false,
  double textScale = 1,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(
        size: Size(width, height),
        disableAnimations: disableAnimations,
        textScaler: TextScaler.linear(textScale),
      ),
      child: StoreDashboard(loadMachines: loader),
    ),
  ));
}

double _columnsFor(WidgetTester tester) {
  final first = tester.getTopLeft(find.byKey(const ValueKey('A-01'))).dy;
  return mockMachines
      .where((m) => tester.getTopLeft(find.byKey(ValueKey(m.id))).dy == first)
      .length
      .toDouble();
}

void main() {
  test('mock data has ten machines, three available', () {
    expect(mockMachines.length, 10);
    expect(
      mockMachines.where((m) => m.status == MachineStatus.available).length,
      3,
    );
  });

  test('MachineData.fromJson parses backend payloads', () {
    final m = MachineData.fromJson({
      'id': 7,
      'status': 'WASHING',
      'weight': 4,
      'timeRemaining': 12,
    });
    expect(m.id, '7');
    expect(m.status, MachineStatus.washing);
    expect(m.weight, 4.0);
    expect(m.timeRemaining, 12);
    expect(m.maxCapacity, 10.0);
  });

  testWidgets('shows loading, then the availability summary', (tester) async {
    await _pumpDashboard(
      tester,
      loader: () async {
        await Future<void>.delayed(const Duration(milliseconds: 300));
        return mockMachines;
      },
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('ว่าง 3/10 เครื่อง'), findsOneWidget);
  });

  testWidgets('uses 2 columns on mobile and 4 on tablet/desktop',
      (tester) async {
    await _pumpDashboard(tester, width: 400);
    await tester.pumpAndSettle();
    expect(_columnsFor(tester), 2);

    await _pumpDashboard(tester, width: 900, height: 1000);
    await tester.pumpAndSettle();
    expect(_columnsFor(tester), 4);
  });

  testWidgets('toggle switches between card and compact views',
      (tester) async {
    await _pumpDashboard(tester);
    await tester.pumpAndSettle();
    expect(find.byType(MachineStatusCard), findsNWidgets(10));

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(find.byType(MachineStatusCard), findsNothing);
    expect(find.text('A-05'), findsOneWidget);

    await tester.tap(find.text('มุมมองการ์ด'));
    await tester.pumpAndSettle();
    expect(find.byType(MachineStatusCard), findsNWidgets(10));
  });

  testWidgets('grid items animate in with a stagger', (tester) async {
    await _pumpDashboard(tester);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    double opacityOf(String id) {
      final fade = tester.widget<FadeTransition>(find
          .ancestor(
            of: find.byKey(ValueKey(id)),
            matching: find.byType(FadeTransition),
          )
          .first);
      return fade.opacity.value;
    }

    expect(opacityOf('A-01'), greaterThan(0));
    expect(opacityOf('A-01'), lessThan(1));
    expect(opacityOf('A-01'), greaterThan(opacityOf('A-04')));

    await tester.pumpAndSettle();
    expect(opacityOf('A-01'), 1);
    expect(opacityOf('A-04'), 1);
  });

  testWidgets('reduced motion shows items immediately', (tester) async {
    await _pumpDashboard(tester, disableAnimations: true);
    await tester.pump();
    await tester.pump();
    final fade = tester.widget<FadeTransition>(find
        .ancestor(
          of: find.byKey(const ValueKey('A-10')),
          matching: find.byType(FadeTransition),
        )
        .first);
    expect(fade.opacity.value, 1);
  });

  testWidgets('shows an error state and retries', (tester) async {
    var calls = 0;
    await _pumpDashboard(
      tester,
      loader: () async {
        calls++;
        if (calls == 1) throw Exception('offline');
        return mockMachines;
      },
    );
    await tester.pumpAndSettle();
    expect(find.text('โหลดข้อมูลเครื่องซักผ้าไม่สำเร็จ'), findsOneWidget);

    await tester.tap(find.text('ลองอีกครั้ง'));
    await tester.pumpAndSettle();
    expect(find.text('ว่าง 3/10 เครื่อง'), findsOneWidget);
  });

  testWidgets('tapping a machine opens the weight detail sheet',
      (tester) async {
    await _pumpDashboard(tester, height: 2000);
    await tester.pumpAndSettle();

    await tester.tap(find.text('A-05').first);
    await tester.pumpAndSettle();
    expect(find.text('น้ำหนักใกล้เกินพิกัดแล้ว!'), findsOneWidget);
  });

  testWidgets('no overflow with large text in both views', (tester) async {
    await _pumpDashboard(tester, width: 360, height: 2400, textScale: 1.8);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}

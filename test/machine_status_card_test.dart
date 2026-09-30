import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_dashboard/machine_status_card.dart';

Widget _host(Widget child, {double width = 320, double textScale = 1}) {
  return MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
      child: Scaffold(
        body: Center(child: SizedBox(width: width, child: child)),
      ),
    ),
  );
}

void main() {
  testWidgets('AVAILABLE shows mint card and invitation text', (tester) async {
    await tester.pumpWidget(_host(const MachineStatusCard(
      machineId: 'A-01',
      status: MachineStatus.available,
      timeRemaining: 0,
    )));

    expect(find.text('ว่างจ้า มาซักเลย!'), findsOneWidget);
    expect(find.text('A-01'), findsOneWidget);
    expect(find.byIcon(Icons.local_laundry_service_rounded), findsOneWidget);
  });

  testWidgets('WASHING shows time remaining', (tester) async {
    await tester.pumpWidget(_host(const MachineStatusCard(
      machineId: 'A-02',
      status: MachineStatus.washing,
      timeRemaining: 25,
    )));

    expect(find.text('เหลืออีก 25 นาที'), findsOneWidget);
    expect(find.byIcon(Icons.waves_rounded), findsOneWidget);
  });

  testWidgets('WASHING formats hours and clamps negatives', (tester) async {
    await tester.pumpWidget(_host(const MachineStatusCard(
      machineId: 'A-02',
      status: MachineStatus.washing,
      timeRemaining: 75,
    )));
    expect(find.text('เหลืออีก 1 ชั่วโมง 15 นาที'), findsOneWidget);

    await tester.pumpWidget(_host(const MachineStatusCard(
      machineId: 'A-02',
      status: MachineStatus.washing,
      timeRemaining: -5,
    )));
    expect(find.text('เหลืออีก 0 นาที'), findsOneWidget);
  });

  testWidgets('FINISHED shows fragrant laundry message', (tester) async {
    await tester.pumpWidget(_host(const MachineStatusCard(
      machineId: 'B-03',
      status: MachineStatus.finished,
    )));

    expect(find.text('ผ้าหอมฉุยรออยู่จ้า'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
  });

  testWidgets('MAINTENANCE shows maintenance message', (tester) async {
    await tester.pumpWidget(_host(const MachineStatusCard(
      machineId: 'B-04',
      status: MachineStatus.maintenance,
    )));

    expect(find.text('กำลังปรับปรุง'), findsOneWidget);
    expect(find.byIcon(Icons.build_circle_rounded), findsOneWidget);
  });

  testWidgets('exposes a single semantics label and is tappable',
      (tester) async {
    final handle = tester.ensureSemantics();
    var taps = 0;
    await tester.pumpWidget(_host(MachineStatusCard(
      machineId: 'A-02',
      status: MachineStatus.washing,
      timeRemaining: 10,
      onTap: () => taps++,
    )));

    expect(
      find.bySemanticsLabel(RegExp('A-02.*กำลังซัก.*10 นาที')),
      findsOneWidget,
    );

    await tester.tap(find.byType(MachineStatusCard));
    expect(taps, 1);
    handle.dispose();
  });

  for (final status in MachineStatus.values) {
    testWidgets('no overflow when narrow with large text: ${status.name}',
        (tester) async {
      await tester.pumpWidget(_host(
        MachineStatusCard(
          machineId: 'MACHINE-LONG-ID-0001',
          status: status,
          timeRemaining: 125,
        ),
        width: 140,
        textScale: 2,
      ));
      expect(tester.takeException(), isNull);
    });
  }

  test('MachineStatus.fromString is case-insensitive with safe fallback', () {
    expect(MachineStatus.fromString('WASHING'), MachineStatus.washing);
    expect(MachineStatus.fromString(' available '), MachineStatus.available);
    expect(MachineStatus.fromString('???'), MachineStatus.maintenance);
    expect(MachineStatus.fromString(null), MachineStatus.maintenance);
  });
}

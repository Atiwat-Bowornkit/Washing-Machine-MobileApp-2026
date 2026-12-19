import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_dashboard/app_theme.dart';
import 'package:smart_dashboard/app_tokens.dart';
import 'package:smart_dashboard/sak_art.dart';

void main() {
  test('every SakIconName has an svg file using the 3 source colors', () {
    for (final n in SakIconName.values) {
      final f = File('assets/svg/icon_${n.name}.svg');
      expect(f.existsSync(), isTrue, reason: f.path);
      final s = f.readAsStringSync();
      expect(s.contains('#13304F'), isTrue, reason: '${n.name}: no ink stroke');
    }
    expect(File('assets/svg/icon_scan_on_primary.svg').existsSync(), isTrue);
  });

  test('duoIcon palettes differ per variant and per brightness', () {
    for (final v in DuoIconVariant.values) {
      final l = SakTokens.light.duoIcon(v);
      final d = SakTokens.dark.duoIcon(v);
      expect(l.stroke == d.stroke && l.fill == d.fill, isFalse, reason: v.name);
    }
    expect(SakTokens.light.duoIcon(DuoIconVariant.normal).stroke, AppColors.ink);
    expect(SakTokens.light.duoIcon(DuoIconVariant.active).stroke, AppColors.primary);
  });

  for (final b in Brightness.values) {
    testWidgets('all SakIcons render · ${b.name}', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: buildAppTheme(b),
        home: Scaffold(
          body: Wrap(children: [
            for (final v in DuoIconVariant.values)
              for (final n in SakIconName.values) SakIcon(n, size: 34, variant: v),
            SakIcon.scanOnPrimary(),
            const SakIcon(SakIconName.bell, semanticLabel: 'bell'),
          ]),
        ),
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(SvgPicture), findsNWidgets(SakIconName.values.length * DuoIconVariant.values.length + 2));
      expect(find.bySemanticsLabel('bell'), findsOneWidget);
    });
  }
}

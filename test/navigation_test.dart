import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life/navigation.dart';
import 'package:life/symbol.dart';

void main() {
  testWidgets('Windows keeps a left-aligned text menu at every width', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      for (final width in [1100.0, 360.0]) {
        tester.view.physicalSize = Size(width, 600);
        await tester.pumpWidget(const ProviderScope(child: Life()));
        expect(find.byType(IconButton), findsNothing);
        expect(find.byType(TextButton), findsNWidgets(4));
        expect(
          find.byKey(
            ValueKey(width == 1100 ? Section.shifts : Section.profile),
          ),
          findsOneWidget,
        );
        double previous = 0;
        for (final section in Section.values) {
          final item = find.text(section.label);
          final center = tester.getCenter(item);
          expect(center.dy, lessThan(40));
          expect(center.dx, greaterThan(previous));
          expect(center.dx, lessThan(300));
          previous = center.dx;
          await tester.tap(item);
          await tester.pumpAndSettle();
          expect(find.byKey(ValueKey(section)), findsOneWidget);
        }
      }
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
  testWidgets('Empty sections preserve selection across layout changes', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Section selected = Section.shifts;
    for (final width in [390.0, 720.0, 1200.0]) {
      tester.view.physicalSize = Size(width, 800);
      await tester.pumpWidget(const ProviderScope(child: Life()));
      expect(find.byKey(ValueKey(selected)), findsOneWidget);
      expect(find.byType(Text), findsNothing);
      final buttons = find.byType(IconButton);
      expect(buttons, findsNWidgets(4));
      final delta =
          tester.getCenter(buttons.last) - tester.getCenter(buttons.first);
      expect(width < 720 ? delta.dx : delta.dy, greaterThan(0));
      for (final section in Section.values) {
        expect(find.bySemanticsLabel(section.label), findsOneWidget);
        await tester.tap(buttons.at(section.index));
        await tester.pumpAndSettle();
        selected = section;
        expect(find.byKey(ValueKey(section)), findsOneWidget);
        for (final paint in tester.widgetList<CustomPaint>(
          find.byType(CustomPaint),
        )) {
          final symbol = paint.painter;
          if (symbol is LifeSymbol) {
            expect(paint.size, const Size.square(24));
            expect(
              symbol.color,
              symbol.index == section.index
                  ? Colors.white
                  : const Color(0xff777777),
            );
          }
        }
      }
    }
  });
}

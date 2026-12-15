import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart' show debugDefaultTargetPlatformOverride;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life/navigation.dart';
import 'package:life/symbol.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Android navigation keeps selection and four labeled symbols', (tester) async {
    SharedPreferences.setMockInitialValues({});
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Section selected = Section.shifts;
    for (final width in [390.0, 720.0, 1200.0]) {
      tester.view.physicalSize = Size(width, 800);
      await tester.pumpWidget(const ProviderScope(child: Life()));
      await tester.pumpAndSettle();
      expect(find.byKey(ValueKey(selected)), findsOneWidget);
      for (final section in Section.values) {
        final item = find.byKey(ValueKey('nav-${section.name}'));
        expect(item, findsOneWidget);
        expect(find.descendant(of: item, matching: find.text(section.label)), findsOneWidget);
        await tester.tap(item);
        await tester.pumpAndSettle();
        selected = section;
        expect(find.byKey(ValueKey(section)), findsOneWidget);
        final symbols = tester.widgetList<CustomPaint>(find.byType(CustomPaint)).where((p) => p.painter is LifeSymbol).toList();
        expect(symbols.length, 4);
        for (final paint in symbols) {
          final symbol = paint.painter! as LifeSymbol;
          expect(paint.size, const Size.square(24));
          expect(symbol.color, symbol.index == section.index ? Colors.white : const Color(0xff777777));
        }
      }
    }
  });
}

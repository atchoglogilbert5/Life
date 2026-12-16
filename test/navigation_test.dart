import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart' show debugDefaultTargetPlatformOverride;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life/navigation.dart';
import 'package:life/symbol.dart';
import 'package:life/records.dart';

class MemoryRecordsStore implements RecordsStore {
  final values = <String, String>{};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }
}

void main() {
  testWidgets('Compact phone tabs and shift editor', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 760);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(overrides: [recordsStoreProvider.overrideWithValue(MemoryRecordsStore())], child: const Life()));
    await tester.pumpAndSettle();
    for (final label in ['Results','Availability','Work log']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('Open Profile'), findsOneWidget);
    expect(find.text('Paid hours'), findsNothing);
    for (final name in ['Results','Availability','Work log']) {
      await tester.fling(find.byType(PageView),const Offset(-290,0),900);
      await tester.pumpAndSettle();
      final PageController? pager = tester.widget<PageView>(find.byType(PageView)).controller;
      expect(pager!.page,['Applications','Results','Availability','Work log'].indexOf(name).toDouble());
    }
    expect(find.text('Paid hours'), findsOneWidget);
    await tester.tap(find.text('Availability').first);
    await tester.pumpAndSettle();
    expect(find.text('Add date range'), findsOneWidget);
    await tester.tap(find.text('Work log').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add shift'));
    await tester.pumpAndSettle();
    expect(find.text('New shift'), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('nav-ar')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Outstanding'));
    await tester.pumpAndSettle();
    expect(find.text('Received'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('nav-ap')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Legal & Compliance'));
    await tester.pumpAndSettle();
    expect(find.text('Payments'), findsOneWidget);
  });
  testWidgets('Android navigation keeps selection and four labeled symbols', (tester) async {
    final app = ProviderScope(overrides: [recordsStoreProvider.overrideWithValue(MemoryRecordsStore())], child: const Life());
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Section selected = Section.shifts;
    for (final width in [390.0, 720.0, 1200.0]) {
      tester.view.physicalSize = Size(width, 800);
      await tester.pumpWidget(app);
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
        if (section == Section.profile) {
          expect(find.text('Gmail connections'), findsOneWidget);
          expect(find.text('Continue with Google'), findsOneWidget);
          for (final label in ['Full name', 'Country', 'Age', 'Place of birth', 'Highest education']) {
            expect(find.text(label), findsOneWidget);
          }
          expect(find.text('Edit'), findsNothing);
          expect(find.text('Save'), findsNothing);
        }
        final symbols = tester.widgetList<CustomPaint>(find.byType(CustomPaint)).where((p) => p.painter is LifeSymbol).toList();
        expect(symbols.length, 4);
        for (final paint in symbols) {
          final symbol = paint.painter! as LifeSymbol;
          expect(paint.size, const Size.square(24));
          expect(symbol.color, symbol.index == section.index ? Colors.white : const Color(0xffaaaaaa));
        }
      }
    }
  });
}



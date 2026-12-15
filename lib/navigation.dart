import 'package:flutter/foundation.dart'
    show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'symbol.dart';
import 'records.dart';
import 'profile.dart';

enum Section {
  shifts('Shifts'),
  ar('Accounts Receivable'),
  ap('Accounts Payable'),
  profile('Profile');

  const Section(this.label);
  final String label;
}

class Selection extends Notifier<Section> {
  @override
  Section build() => Section.shifts;
  void select(Section section) => state = section;
}

final selection = NotifierProvider<Selection, Section>(Selection.new);

class Life extends StatelessWidget {
  const Life({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Ops',
    debugShowCheckedModeBanner: false,
    theme: ThemeData.dark().copyWith(
      scaffoldBackgroundColor: Colors.black,
      colorScheme: const ColorScheme.dark(
        primary: Colors.white,
        onPrimary: Colors.black,
        secondary: Color(0xffcccccc),
        onSecondary: Colors.black,
        surface: Color(0xff161616),
        onSurface: Colors.white,
      ),
      textTheme: ThemeData.dark().textTheme.apply(
        bodyColor: Colors.white, displayColor: Colors.white,
      ),
    ),
    home: const AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemStatusBarContrastEnforced: false,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarDividerColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.light,
        systemNavigationBarContrastEnforced: false,
      ),
      child: Shell(),
    ),
  );
}

class Shell extends ConsumerWidget {
  const Shell({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(selection);
    final wide = MediaQuery.sizeOf(context).width >= 720;
    const line = BorderSide(color: Color(0xff242424));
    final page = Expanded(
      child: KeyedSubtree(
        key: ValueKey(current),
        child: switch (current) {
          Section.shifts => const RecordsPage(kind: RecordKind.shift),
          Section.ar => const RecordsPage(kind: RecordKind.income),
          Section.ap => const RecordsPage(kind: RecordKind.obligation),
          Section.profile => const ProfilePage(),
        },
      ),
    );
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.windows) {
      return Scaffold(
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DecoratedBox(
              decoration: const BoxDecoration(border: Border(bottom: line)),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 3,
                ),
                child: Row(
                  children: [
                    for (final section in Section.values)
                      Semantics(
                        selected: current == section,
                        child: TextButton(
                          onPressed: () =>
                              ref.read(selection.notifier).select(section),
                          style: TextButton.styleFrom(
                            foregroundColor: section == current
                                ? Colors.white
                                : const Color(0xffaaaaaa),
                            overlayColor: Colors.white,
                            minimumSize: const Size(0, 32),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(4),
                            ),
                            textStyle: const TextStyle(
                              fontFamily: 'Segoe UI',
                              fontSize: 13,
                              fontWeight: FontWeight.w400,
                              letterSpacing: 0,
                            ),
                          ),
                          child: Text(section.label),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            page,
          ],
        ),
      );
    }
    final navigation = Container(
      width: wide ? 112 : null,
      height: wide ? null : 82,
      decoration: BoxDecoration(
        border: wide ? const Border(right: line) : const Border(top: line),
      ),
      child: Flex(
        direction: wide ? Axis.vertical : Axis.horizontal,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (final section in Section.values)
            Flexible(
              fit: FlexFit.tight,
              child: Center(
                child: Semantics(
                  selected: current == section,
                  child: TextButton(
                    key: ValueKey('nav-${section.name}'),
                    onPressed: () =>
                        ref.read(selection.notifier).select(section),
                    style: TextButton.styleFrom(
                      foregroundColor: section == current
                          ? Colors.white
                          : const Color(0xffaaaaaa),
                      minimumSize: const Size.square(48),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 6,
                      ),
                      textStyle: const TextStyle(fontSize: 10, height: 1.15),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CustomPaint(
                          size: const Size.square(24),
                          painter: LifeSymbol(
                            section.index,
                            section == current
                                ? Colors.white
                                : const Color(0xff777777),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(section.label, textAlign: TextAlign.center, maxLines: 2),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarDividerColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.light,
        systemNavigationBarContrastEnforced: false,
        systemStatusBarContrastEnforced: false,
      ),
      child: Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: wide
              ? Row(children: [navigation, page])
              : Column(children: [page, navigation]),
        ),
      ),
    );
  }
}

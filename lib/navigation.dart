import 'package:flutter/foundation.dart'
    show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'symbol.dart';

enum Section {
  shifts('Shifts'),
  ar('AR'),
  ap('AP'),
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
    title: 'Life App',
    debugShowCheckedModeBanner: false,
    theme: ThemeData.dark().copyWith(scaffoldBackgroundColor: Colors.black),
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
    final page = Expanded(child: SizedBox.expand(key: ValueKey(current)));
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
      width: wide ? 76 : null,
      height: wide ? null : 68,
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
                  label: section.label,
                  button: true,
                  selected: current == section,
                  child: IconButton(
                    onPressed: () =>
                        ref.read(selection.notifier).select(section),
                    style: IconButton.styleFrom(
                      minimumSize: const Size.square(48),
                    ),
                    icon: Column(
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
                        ExcludeSemantics(
                          child: Text(
                            section.label,
                            style: TextStyle(
                              fontSize: 11,
                              height: 1.15,
                              fontWeight: FontWeight.w400,
                              color: section == current
                                  ? Colors.white
                                  : const Color(0xffaaaaaa),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    return Scaffold(
      body: SafeArea(
        child: wide
            ? Row(children: [navigation, page])
            : Column(children: [page, navigation]),
      ),
    );
  }
}

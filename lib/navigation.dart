import 'package:material_ui/material_ui.dart';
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
    title: 'life app',
    debugShowCheckedModeBanner: false,
    theme: ThemeData.dark().copyWith(scaffoldBackgroundColor: Colors.black),
    home: const Shell(),
  );
}

class Shell extends ConsumerWidget {
  const Shell({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(selection);
    final wide = MediaQuery.sizeOf(context).width >= 720;
    const line = BorderSide(color: Color(0xff242424));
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
                    icon: CustomPaint(
                      size: const Size.square(24),
                      painter: LifeSymbol(
                        section.index,
                        section == current
                            ? Colors.white
                            : const Color(0xff777777),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
    final page = Expanded(child: SizedBox.expand(key: ValueKey(current)));
    return Scaffold(
      body: SafeArea(
        child: wide
            ? Row(children: [navigation, page])
            : Column(children: [page, navigation]),
      ),
    );
  }
}

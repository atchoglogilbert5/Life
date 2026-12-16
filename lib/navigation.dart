import 'package:flutter/foundation.dart'
    show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'design.dart';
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
      scaffoldBackgroundColor: const Color(0xff0b0c0e),
      inputDecorationTheme: InputDecorationThemeData(
        filled:true,fillColor:panel, floatingLabelBehavior:FloatingLabelBehavior.always,
        labelStyle:const TextStyle(color:muted,fontWeight:FontWeight.w500),
        contentPadding:const EdgeInsets.symmetric(horizontal:16,vertical:18),
        enabledBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(12),borderSide:const BorderSide(color:edge)),
        focusedBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(12),borderSide:const BorderSide(color:Colors.white)),
        border:OutlineInputBorder(borderRadius:BorderRadius.circular(12))),
      appBarTheme:const AppBarThemeData(backgroundColor:Color(0xff0b0c0e),centerTitle:false,titleTextStyle:TextStyle(fontFamily:'Inter',fontSize:21,fontWeight:FontWeight.w600,letterSpacing:-0.6)),
      dividerColor:edge,
      listTileTheme:const ListTileThemeData(titleTextStyle:TextStyle(fontFamily:'Inter',fontWeight:FontWeight.w600,fontSize:15,color:Colors.white),subtitleTextStyle:TextStyle(fontFamily:'Inter',fontSize:13,height:1.55,color:muted)),
      filledButtonTheme:FilledButtonThemeData(style:FilledButton.styleFrom(minimumSize:const Size(0,48),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(12)))),
      
      colorScheme: const ColorScheme.dark(
        primary: Colors.white,
        onPrimary: Colors.black,
        secondary: Color(0xffcccccc),
        onSecondary: Colors.black,
        surface: Color(0xff161616),
        onSurface: Colors.white,
      ),
      textTheme: ThemeData.dark().textTheme.apply(
        fontFamily: 'Inter', bodyColor: Colors.white, displayColor: Colors.white,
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
      height: wide ? null : 76,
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
                      textStyle: const TextStyle(fontFamily:'Inter',fontWeight:FontWeight.w500,fontSize: 11, height: 1.2),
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
                                : const Color(0xffaaaaaa),
                          ),
                        ),
                        const SizedBox(height: 4),
                        SizedBox(height:30,child:Text(section.label, textAlign: TextAlign.center, maxLines: 2)),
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
        backgroundColor: const Color(0xff0b0c0e),
        body: SafeArea(
          child: wide
              ? Row(children: [navigation, page])
              : Column(children: [page, navigation]),
        ),
      ),
    );
  }
}

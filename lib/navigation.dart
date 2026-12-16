import 'package:flutter/foundation.dart'
    show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'design.dart';
import 'appearance.dart';
import 'symbol.dart';
import 'records.dart';
import 'profile.dart';

enum Section {
  shifts('Shifts'),
  ar('AR'),
  ap('AP'),
  profile('Settings');

  const Section(this.label);
  final String label;
}

class Selection extends Notifier<Section> {
  @override
  Section build() => Section.shifts;
  void select(Section section) => state = section;
}

final selection = NotifierProvider<Selection, Section>(Selection.new);

class Life extends StatefulWidget {
  const Life({super.key});
  @override
  State<Life> createState()=>_LifeState();
}

class _LifeState extends State<Life> {
  @override
  void initState(){
    super.initState();
    loadDisplayMode().catchError((Object _){});
  }
  ThemeData appTheme(bool dark) {
    final base=dark?ThemeData.dark():ThemeData.light();
    final foreground=dark?Colors.white:Colors.black;
    final background=dark?const Color(0xff0b0c0e):Colors.white;
    final surface=dark?panel:const Color(0xfff2f2f2);
    final secondary=dark?muted:const Color(0xff626262);
    final border=dark?edge:const Color(0xffdddddd);
    return base.copyWith(
      scaffoldBackgroundColor:background,
      inputDecorationTheme:InputDecorationThemeData(
        filled:true,fillColor:surface,floatingLabelBehavior:FloatingLabelBehavior.always,
        labelStyle:TextStyle(color:secondary,fontWeight:FontWeight.w500),
        contentPadding:const EdgeInsets.symmetric(horizontal:16,vertical:18),
        enabledBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(12),borderSide:BorderSide(color:border)),
        focusedBorder:OutlineInputBorder(borderRadius:BorderRadius.circular(12),borderSide:BorderSide(color:foreground)),
        border:OutlineInputBorder(borderRadius:BorderRadius.circular(12))),
      appBarTheme:AppBarThemeData(backgroundColor:background,foregroundColor:foreground,centerTitle:false,
        titleTextStyle:TextStyle(color:foreground,fontFamily:'Inter',fontSize:21,fontWeight:FontWeight.w600,letterSpacing:-0.6),
        systemOverlayStyle:systemOverlay(dark)),
      dividerColor:border,
      listTileTheme:ListTileThemeData(titleTextStyle:TextStyle(fontFamily:'Inter',fontWeight:FontWeight.w600,fontSize:15,color:foreground),
        subtitleTextStyle:TextStyle(fontFamily:'Inter',fontSize:13,height:1.55,color:secondary)),
      filledButtonTheme:FilledButtonThemeData(style:FilledButton.styleFrom(minimumSize:const Size(0,48),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(12)))),
      colorScheme:base.colorScheme.copyWith(primary:foreground,onPrimary:background,
        secondary:secondary,onSecondary:background,surface:surface,onSurface:foreground),
      textTheme:base.textTheme.apply(fontFamily:'Inter',bodyColor:foreground,displayColor:foreground),
    );
  }
  @override
  Widget build(BuildContext context)=>ValueListenableBuilder<ThemeMode>(
    valueListenable:displayMode,
    builder:(context,mode,_)=>MaterialApp(
      title:'Ops',debugShowCheckedModeBanner:false,
      theme:appTheme(false),darkTheme:appTheme(true),themeMode:mode,
      home:const Shell(),
    ),
  );
}

SystemUiOverlayStyle systemOverlay(bool dark)=>SystemUiOverlayStyle(
  statusBarColor:Colors.transparent,
  statusBarIconBrightness:dark?Brightness.light:Brightness.dark,
  statusBarBrightness:dark?Brightness.dark:Brightness.light,
  systemStatusBarContrastEnforced:false,
  systemNavigationBarColor:Colors.transparent,
  systemNavigationBarDividerColor:Colors.transparent,
  systemNavigationBarIconBrightness:dark?Brightness.light:Brightness.dark,
  systemNavigationBarContrastEnforced:false,
);

class Shell extends ConsumerWidget {
  const Shell({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(selection);
    final wide = MediaQuery.sizeOf(context).width >= 720;
    final dark=isDark(context);
    final foreground=Theme.of(context).colorScheme.onSurface;
    final inactive=dark?const Color(0xffaaaaaa):const Color(0xff666666);
    final line=BorderSide(color:dark?const Color(0xff242424):const Color(0xffdddddd));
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
              decoration: BoxDecoration(border: Border(bottom: line)),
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
                                ? foreground
                                : inactive,
                            overlayColor: foreground,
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
        border: wide ? Border(right: line) : Border(top: line),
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
                          ? foreground
                          : inactive,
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
                                ? foreground
                                : inactive,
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
      value: systemOverlay(dark),
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: SafeArea(
          child: wide
              ? Row(children: [navigation, page])
              : Column(children: [page, navigation]),
        ),
      ),
    );
  }
}

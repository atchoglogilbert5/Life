import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'design.dart';
import 'appearance.dart';
import 'records.dart';
import 'profile.dart';

enum Section {
  shifts('Home'),
  money('Accounting'),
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
    final current=ref.watch(selection);
    final dark=isDark(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value:systemOverlay(dark),
      child:Scaffold(
        backgroundColor:Theme.of(context).scaffoldBackgroundColor,
        body:SafeArea(child:PopScope(
          canPop:current==Section.shifts,
          onPopInvokedWithResult:(didPop,_) {
            if(!didPop && current!=Section.shifts)ref.read(selection.notifier).select(Section.shifts);
          },
          child:Stack(children:[
            Offstage(offstage:current!=Section.shifts,child:const HomePage(key:ValueKey(Section.shifts))),
            if(current==Section.money)Column(key:const ValueKey(Section.money),crossAxisAlignment:CrossAxisAlignment.stretch,children:[
              Row(children:[
                IconButton(key:const ValueKey('nav-shifts'),tooltip:'Back to Home',onPressed:()=>ref.read(selection.notifier).select(Section.shifts),icon:const Icon(Icons.arrow_back)),
                Expanded(child:Text('Accounting',style:Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight:FontWeight.w600,fontSize:23,letterSpacing:-.8))),
              ]),
              const Expanded(child:MoneyPage()),
            ]),
            if(current==Section.profile)Column(key:const ValueKey(Section.profile),children:[
              Row(children:[
                IconButton(key:const ValueKey('nav-shifts'),tooltip:'Back to Home',onPressed:()=>ref.read(selection.notifier).select(Section.shifts),icon:const Icon(Icons.arrow_back)),
              ]),
              const Expanded(child:ProfilePage()),
            ]),
          ]),
        )),
      ),
    );
  }
}

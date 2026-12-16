import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'design.dart';

final displayMode=ValueNotifier<ThemeMode>(ThemeMode.dark);
const displayKey='ops.displayMode';

Future<void> loadDisplayMode() async {
  final saved=await SharedPreferencesAsync().getString(displayKey);
  displayMode.value=ThemeMode.values.firstWhere((mode)=>mode.name==saved,orElse:()=>ThemeMode.dark);
}

String modeLabel(ThemeMode mode)=>switch(mode){
  ThemeMode.system=>'Phone sync',
  ThemeMode.light=>'Light',
  ThemeMode.dark=>'Dark',
};

Future<void> setDisplayMode(ThemeMode mode) async {
  displayMode.value=mode;
  await SharedPreferencesAsync().setString(displayKey,mode.name);
}

Widget appearanceRow(BuildContext context,String title,String subtitle,VoidCallback onTap,{bool arrow=true})=>Material(
  color:panelColor(context),borderRadius:BorderRadius.circular(16),child:InkWell(
    borderRadius:BorderRadius.circular(16),onTap:onTap,
    child:Padding(padding:const EdgeInsets.all(15),child:Column(
      crossAxisAlignment:CrossAxisAlignment.stretch,spacing:6,children:[
        Row(children:[
          Expanded(child:Text(title,style:const TextStyle(fontSize:17,fontWeight:FontWeight.w600))),
          if(arrow) const Icon(Icons.chevron_right),
        ]),
        if(subtitle.isNotEmpty) Text(subtitle,style:TextStyle(color:mutedColor(context))),
      ],
    )),
  ),
);

class AppearanceEntry extends StatelessWidget {
  const AppearanceEntry({super.key});
  @override
  Widget build(BuildContext context)=>ValueListenableBuilder<ThemeMode>(
    valueListenable:displayMode,
    builder:(context,mode,_)=>appearanceRow(context,'Appearance',modeLabel(mode),()=>Navigator.of(context).push(MaterialPageRoute<void>(builder:(_)=>const AppearancePage()))),
  );
}

class AppearancePage extends StatelessWidget {
  const AppearancePage({super.key});
  @override
  Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('Appearance')),
    body:ListView(padding:const EdgeInsets.all(18),children:[
      ValueListenableBuilder<ThemeMode>(valueListenable:displayMode,builder:(context,mode,_)=>appearanceRow(context,'Mode',modeLabel(mode),()=>Navigator.of(context).push(MaterialPageRoute<void>(builder:(_)=>const ModePage())))),
    ]),
  );
}

class ModePage extends StatelessWidget {
  const ModePage({super.key});
  @override
  Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('Mode')),
    body:ValueListenableBuilder<ThemeMode>(valueListenable:displayMode,builder:(context,selected,_)=>ListView(
      padding:const EdgeInsets.all(18),children:[
        for(final mode in [ThemeMode.system,ThemeMode.light,ThemeMode.dark]) ...[
          appearanceRow(context,modeLabel(mode),selected==mode?'✓':'',() async {
            try{await setDisplayMode(mode);}catch(_){
              if(context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Could not save appearance preference.')));
            }
          },arrow:false),
          const SizedBox(height:12),
        ],
      ],
    )),
  );
}

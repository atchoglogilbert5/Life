import 'package:material_ui/material_ui.dart';

const panel = Color(0xff17191d);
const muted = Color(0xffa4a9b2);
const edge = Color(0xff303339);
bool isDark(BuildContext context)=>Theme.of(context).brightness==Brightness.dark;
Color panelColor(BuildContext context)=>isDark(context)?panel:const Color(0xfff2f2f2);
Color mutedColor(BuildContext context)=>isDark(context)?muted:const Color(0xff626262);
Color edgeColor(BuildContext context)=>isDark(context)?edge:const Color(0xffdddddd);

class SectionTabs extends StatelessWidget {
  const SectionTabs(this.items, this.selected, this.select,{super.key});
  final List<String> items;
  final String selected;
  final ValueChanged<String> select;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.fromLTRB(16,0,16,16),
    decoration: BoxDecoration(color: panelColor(context),borderRadius: BorderRadius.circular(13)),
    child: Row(children: [
      for(final item in items) Expanded(flex:item.length+6,child: Semantics(
        selected: selected==item,button:true,
        child: GestureDetector(onTap:()=>select(item),child: AnimatedContainer(
          duration: const Duration(milliseconds:160),height:44,margin:const EdgeInsets.all(3),
          padding:const EdgeInsets.symmetric(horizontal:3),
          decoration:BoxDecoration(color:selected==item? Theme.of(context).colorScheme.primary : Colors.transparent,borderRadius:BorderRadius.circular(10)),
          alignment:Alignment.center,
          child:FittedBox(fit:BoxFit.scaleDown,child:Text(item,style:TextStyle(fontSize:13,fontWeight:FontWeight.w600,color:selected==item?Theme.of(context).colorScheme.onPrimary:mutedColor(context)))),
        )))),
    ]));
}

class EditorPage extends StatelessWidget {
  const EditorPage({super.key,required this.title,required this.content,required this.actions});
  final Widget title,content;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context)=>Dialog.fullscreen(child:Scaffold(
    appBar:AppBar(automaticallyImplyLeading:false,title:title,actions:[actions.first,const SizedBox(width:8)]),
    body:SafeArea(child:Align(alignment:Alignment.topCenter,child:Container(
      constraints:const BoxConstraints(maxWidth:620),padding:const EdgeInsets.fromLTRB(20,12,20,0),child:content))),
    bottomNavigationBar:SafeArea(child:Padding(padding:const EdgeInsets.all(16),child:TextButtonTheme(
      data:TextButtonThemeData(style:TextButton.styleFrom(backgroundColor:Theme.of(context).colorScheme.primary,foregroundColor:Theme.of(context).colorScheme.onPrimary,minimumSize:const Size(0,50),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(12)))),
      child:actions.last))),
  ));
}

class Metric extends StatelessWidget {
  const Metric(this.label,this.value,{super.key});
  final String label,value;
  @override
  Widget build(BuildContext context)=>Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Text(label,style:TextStyle(color:mutedColor(context),fontSize:12)),
    const SizedBox(height:6),
    FittedBox(fit:BoxFit.scaleDown,child:Text(value,style:const TextStyle(fontSize:20,fontWeight:FontWeight.w600,letterSpacing:-0.6))),
  ]));
}

class Caption extends StatelessWidget {
  const Caption(this.title,{super.key});
  final String title;
  @override
  Widget build(BuildContext context)=>Text(title.toUpperCase(),style:TextStyle(fontSize:11,fontWeight:FontWeight.w600,color:mutedColor(context),letterSpacing:1.1));
}

class DashboardSection extends StatelessWidget {
  const DashboardSection(this.title, {super.key, required this.child, this.action});
  final String title;
  final Widget child;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
    padding: const EdgeInsets.fromLTRB(14, 6, 14, 16),
    decoration: BoxDecoration(color: panelColor(context), borderRadius: BorderRadius.circular(16), border: Border.all(color: edgeColor(context))),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(height: 48, child: Row(children: [
        Expanded(child: Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, letterSpacing: -0.4))),
        ?action,
      ])),
      Material(type: MaterialType.transparency, child: child),
    ]),
  );
}

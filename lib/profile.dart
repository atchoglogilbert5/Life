import 'backup.dart';
import 'appearance.dart';
import 'package:material_ui/material_ui.dart';
import 'design.dart';
import 'shift_tools.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _url = String.fromEnvironment('SUPABASE_URL');
const _anonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});
  @override
  State<ProfilePage> createState()=>_ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  static Future<Supabase>? _initialization;
  Map<String,dynamic>? profile;
  String? photoUrl;
  bool get configured=>_url.startsWith('https://') && _anonKey.isNotEmpty;

  @override
  void initState(){super.initState(); if(configured) load();}

  Future<void> load() async {
    try {
      _initialization ??= Supabase.initialize(url:_url,publishableKey:_anonKey);
      await _initialization;
      final db=Supabase.instance.client;
      final user=db.auth.currentUser;
      final data=user==null?null:await db.from('profiles')
        .select('full_name,country,age,place_of_birth,highest_education,photo_path')
        .eq('user_id',user.id).maybeSingle();
      String? url;
      final path=data?['photo_path'];
      if(path is String && path.isNotEmpty){
        try{url=await db.storage.from('profile-photos').createSignedUrl(path,300);}catch(_){}
      }
      if(mounted)setState((){profile=data;photoUrl=url;});
    }catch(_){if(mounted)setState((){});}
  }

  Widget portrait(double size)=>SizedBox.square(dimension:size,child:ClipOval(
    child:photoUrl==null?ColoredBox(color:panelColor(context),child:Icon(Icons.person_outline,size:size*.6)):
      Image.network(photoUrl!,fit:BoxFit.cover,errorBuilder:(_,_,_)=>Icon(Icons.person_outline,size:size*.6)),
  ));

  Future<void> details() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder:(context)=>Scaffold(
      appBar:AppBar(title:const Text('Personal profile')),
      body:ListView(padding:const EdgeInsets.all(16),children:[
        Center(child:portrait(96)),
        const SizedBox(height:16),
        Center(child:Text(profile?['full_name']?.toString()??'Personal profile',style:Theme.of(context).textTheme.titleLarge)),
        const SizedBox(height:24),
        Container(decoration:BoxDecoration(color:panelColor(context),borderRadius:BorderRadius.circular(16)),child:Column(children:[
          for(final entry in const {'Full name':'full_name','Country':'country','Age':'age','Place of birth':'place_of_birth','Highest education':'highest_education'}.entries)
            Padding(padding:const EdgeInsets.all(16),child:Row(children:[
              Expanded(child:Text(entry.key,style:TextStyle(color:mutedColor(context)))),
              Expanded(child:Text(profile?[entry.value]?.toString()??'—',textAlign:TextAlign.end)),
            ])),
        ])),
        if(profile==null) Padding(padding:const EdgeInsets.only(top:12),child:Text('Profile data is unavailable. The account must have a provisioned, signed-in profile.',style:TextStyle(color:mutedColor(context)))),
      ]),
    )));
  }

  @override
  Widget build(BuildContext context)=>ListView(
    physics:const AlwaysScrollableScrollPhysics(),padding:const EdgeInsets.all(16),children:[
      Text('Settings',style:Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight:FontWeight.w600,letterSpacing:-0.8)),
      const SizedBox(height:18),
      Material(color:panelColor(context),borderRadius:BorderRadius.circular(16),child:InkWell(
        key:const ValueKey('personal-profile-card'),borderRadius:BorderRadius.circular(16),onTap:details,
        child:Padding(padding:const EdgeInsets.all(14),child:Row(children:[
          portrait(54),const SizedBox(width:14),
          Expanded(child:Text(profile?['full_name']?.toString()??'Personal profile',style:const TextStyle(fontWeight:FontWeight.w600,fontSize:17))),
          Icon(Icons.chevron_right,color:mutedColor(context)),
        ])),
      )),
      const SizedBox(height:16),
      const Applications(settings:true),
      const SizedBox(height:16),
      const AppearanceEntry(),
      const SizedBox(height:16),
      const BackupPanel(),
    ],
  );
}

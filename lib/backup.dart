import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'design.dart';
import 'records.dart';

class BackupPanel extends ConsumerStatefulWidget {
  const BackupPanel({super.key});
  @override
  ConsumerState<BackupPanel> createState() => _BackupPanelState();
}

class _BackupPanelState extends ConsumerState<BackupPanel> {
  static const channel = DeviceRecordsStore.channel;
  Map<String,dynamic> status={};
  bool busy=false;
  String? notice;

  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh() async {
    try {
      final store=ref.read(recordsStoreProvider);
      if(store is! DeviceRecordsStore) return;
      await store.initialize();
      final data=await channel.invokeMapMethod<String,dynamic>('status');
      if(mounted) setState(()=>status=data??{});
    } catch (_) {
      if(mounted) setState(()=>notice='Could not open the local database.');
    }
  }

  Future<void> perform(String action,{bool setup=false}) async {
    final values=<String,String>{};
    if(setup || action=='restore') {
      final ok=await showDialog<bool>(context:context,builder:(context)=>AlertDialog(
        title:Text(action=='restore'?'Restore records?':'Connect GitHub'),
        scrollable:true,
        content:Column(mainAxisSize:MainAxisSize.min,spacing:16,children:[
          if(action=='restore') const Text('This replaces shifts, AR, AP, availability and calendar results on this phone with the GitHub copy.'),
          if(setup)...[
            const Text('Create a fine-grained token for Ops-Data only. Set Contents to Read and write. Keep the recovery phrase safe. You need it to restore on another phone.'),
            TextButton(onPressed:() async {
              try {
                await channel.invokeMethod<void>('tokenPage');
              } on PlatformException catch(e) {
                if(context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.message??'Unable to open GitHub')));
              }
            },child:const Text('Open GitHub token settings')),
            for(final key in ['token','pass'])
              TextField(obscureText:true,autocorrect:false,enableSuggestions:false,
                decoration:InputDecoration(labelText:key=='token'?'GitHub token':'Recovery phrase (12+ characters)'),
                onChanged:(v)=>values[key]=v),
          ],
        ]),
        actions:[
          TextButton(onPressed:()=>Navigator.pop(context),child:const Text('Cancel')),
          FilledButton(onPressed:()=>Navigator.pop(context,true),child:Text(action=='restore'?'Restore':'Back up')),
        ],
      ));
      if(!mounted || ok!=true) return;
      if(setup && ((values['token']??'').trim().isEmpty || (values['pass']??'').length<12)){
        setState(()=>notice='Enter a token and a recovery phrase of at least 12 characters.');
        return;
      }
    }
    setState((){busy=true;notice=null;});
    try {
      await channel.invokeMethod<void>(action,values);
      if(!mounted) return;
      notice=switch(action){
        'restore'=>'Restored records from GitHub.',
        'disconnect'=>'Automatic backup stopped. Your records are still on this device.',
        _=>'Encrypted backup saved.',
      };
      await refresh();
    } on PlatformException catch(e){
      notice=e.message;
    } finally {
      if(mounted) setState(()=>busy=false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled=status['enabled']==true;
    final time=int.tryParse(status['time']??'');
    return Container(padding:const EdgeInsets.all(16),decoration:BoxDecoration(
      color:panelColor(context),borderRadius:BorderRadius.circular(16)),child:Column(
      crossAxisAlignment:CrossAxisAlignment.stretch,spacing:10,children:[
        const Text('GitHub backup',style:TextStyle(fontSize:17,fontWeight:FontWeight.w600)),
        Text('Shifts, AR, AP, availability and results are stored on this phone. Back up encrypted copies to the private Ops-Data repository. Gmail stays separate.',style:TextStyle(color:mutedColor(context),fontSize:13)),
        if(enabled) Text(status['pending']==true?'Changes pending':'Automatic backup on'),
        if(time!=null) Text('Last sync · ${DateTime.fromMillisecondsSinceEpoch(time).toString().substring(0,16)}'),
        if(notice!=null || (status['error']??'')!='') Text(notice??status['error']),
        if(busy) const LinearProgressIndicator(),
        FilledButton(onPressed:busy?null:()=>perform('backup',setup:!enabled),child:Text(enabled?'Back up now':'Connect GitHub')),
        Wrap(alignment:WrapAlignment.spaceBetween,children:[
          TextButton(onPressed:busy?null:()=>perform('restore',setup:!enabled),child:const Text('Restore from GitHub')),
          if(enabled) TextButton(onPressed:busy?null:()=>perform('disconnect'),child:const Text('Disconnect')),
        ]),
      ]));
  }
}

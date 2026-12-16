import 'dart:async';
import 'design.dart';
import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> openTool(BuildContext context, Widget page) =>
    Navigator.push<void>(context, MaterialPageRoute(builder: (_) => page));

enum Outcome {
  sure('Sure', Color(0xff47cf89)),
  uni('Uni', Colors.black),
  possible('Possible', Color(0xffffd85c)),
  empty('Nothing yet', Color(0xffff7373));

  const Outcome(this.label, this.color);
  final String label;
  final Color color;
}

Outcome automatic(String day, List<Map<String,String>> shifts) {
  var result = Outcome.empty;
  for (final shift in shifts.where((s) => s['date'] == day)) {
    if (shift['status'] == 'Completed') return Outcome.sure;
    if (shift['status'] == 'Planned') result = Outcome.possible;
  }
  return result;
}

class Results extends StatefulWidget {
  const Results({super.key, required this.shifts});
  final List<Map<String,String>> shifts;
  @override
  State<Results> createState() => _ResultsState();
}

class _ResultsState extends State<Results> {
  static const key = 'ops.results.v1';
  final store = SharedPreferencesAsync();
  DateTime month = DateTime.now();
  Map<String,String>? marks;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final values = Map<String,String>.from(jsonDecode(await store.getString(key) ?? '{}'));
      if (mounted) setState(() => marks = values);
    } catch (_) {
      if (mounted) setState(() => error = 'Unable to load results');
    }
  }

  Widget dot(Outcome o) => Container(width: 14, height: 14,
    decoration: BoxDecoration(color: o.color, shape: BoxShape.circle, border: Border.all(color: Colors.white54)));

  Future<void> edit(String day) async {
    final choice = await showModalBottomSheet<String>(context: context, builder: (context) =>
      SafeArea(child: ListView(shrinkWrap: true, children: [
        ListTile(title: Text(day), subtitle: Text(widget.shifts.where((s) => s['date']==day)
          .map((s) => "${s['name']} · ${s['status']}").join('\n'))),
        for (final o in Outcome.values)
          ListTile(leading: dot(o), title: Text(o.label), selected: marks![day]==o.name,
            onTap: () => Navigator.pop(context,o.name)),
        ListTile(title: Text('Use shifts · ${automatic(day,widget.shifts).label}'),
          onTap: () => Navigator.pop(context,'auto')),
      ])));
    if (choice == null || !mounted) return;
    final next = {...marks!,day: choice};
    if (choice == 'auto') next.remove(day);
    try {
      await store.setString(key,jsonEncode(next));
      if (mounted) setState(() => marks = next);
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not save result')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final first = DateTime(month.year,month.month);
    final offset = first.weekday-1;
    return DashboardSection('Results', child: marks == null
      ? Center(child: error == null ? const CircularProgressIndicator() : Text(error!))
      : Column(children: [
        Row(children: [
          IconButton(tooltip: 'Previous month',icon: const Icon(Icons.chevron_left),onPressed: () => setState(() => month = DateTime(month.year,month.month-1))),
          Expanded(child: Center(child: Text(MaterialLocalizations.of(context).formatMonthYear(first),style: Theme.of(context).textTheme.titleMedium))),
          IconButton(tooltip: 'Next month',icon: const Icon(Icons.chevron_right),onPressed: () => setState(() => month = DateTime(month.year,month.month+1))),
        ]),
        Row(children: [for (final d in 'MTWTFSS'.split('')) Expanded(child: Center(child: Text(d)))]),
        const SizedBox(height: 12),
        GridView.builder(primary:false, padding:EdgeInsets.zero, shrinkWrap: true,physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 7,mainAxisSpacing: 5,crossAxisSpacing: 5,mainAxisExtent: 38),
          itemCount: offset + DateTime(month.year,month.month+1,0).day,
          itemBuilder: (_,i) {
            if (i < offset) return const SizedBox();
            final n = i-offset+1;
            final date = DateTime(month.year,month.month,n);
            final day = date.toIso8601String().substring(0,10);
            final o = marks!.containsKey(day) ? Outcome.values.byName(marks![day]!) : automatic(day,widget.shifts);
            return Semantics(label: '$day · ${o.label}',button: true,child: InkWell(onTap: () => edit(day),
              child: Container(alignment: Alignment.center,decoration: BoxDecoration(color: o==Outcome.uni ? Colors.black : o.color.withValues(alpha:0.14),
                borderRadius: BorderRadius.circular(9),border: Border.all(color: DateUtils.isSameDay(date,DateTime.now()) ? Colors.white : o==Outcome.uni ? Colors.white38 : Colors.transparent)),
                child: Text('$n',style: TextStyle(color: o==Outcome.uni ? Colors.white : o.color,
                  fontWeight: FontWeight.bold,decoration: DateUtils.isSameDay(date,DateTime.now()) ? TextDecoration.underline : null)))));
          }),
        const SizedBox(height: 14),
        Wrap(spacing: 12,runSpacing: 8,children: [for (final o in Outcome.values)
          Row(mainAxisSize: MainAxisSize.min,children: [dot(o),Text(' ${o.label}',style:const TextStyle(fontSize:12))])]),

      ]));
  }
}

class Applications extends StatefulWidget {
  const Applications({super.key,this.settings=false,this.preview=false});
  final bool settings,preview;
  @override
  State<Applications> createState() => _ApplicationsState();
}

class _ApplicationsState extends State<Applications> {
  static const mail = MethodChannel('ops/mail');
  List accounts = [];
  bool busy = false;
  String? error;
  Timer? timer;

  @override
  void initState() {
    super.initState();
    run('list');
    if (!widget.settings) {
      timer = Timer.periodic(const Duration(seconds: 10), (_) {
        if (!busy && accounts.isNotEmpty && ModalRoute.of(context)?.isCurrent == true) run('list');
      });
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> run(String action,[Map<String,dynamic>? args]) async {
    if (busy || !mounted) return;
    setState(() { busy=true; error=null; });
    try {
      final data = await mail.invokeListMethod(action,args) ?? [];
      if (!mounted) return;
      if (action=='inbox') {
        openTool(context,Scaffold(appBar: AppBar(title: Text(args!['email'])),body: data.isEmpty
          ? const Center(child: Text('Inbox empty'))
          : ListView(children: [const ListTile(title: Text('Latest 15 messages')),
            for (final m in data) ExpansionTile(title: Text(m['subject']),subtitle: Text(m['from']),
              children: [Padding(padding: const EdgeInsets.all(16),child: SelectableText(m['body']))])])));
      } else {
        accounts=data;
      }
    } on PlatformException catch (e) {
      error=e.message;
    } catch (_) {
      error='Gmail unavailable on this device.';
    } finally {
      if (mounted) setState(() => busy=false);
    }
  }

  Future<void> compose([String? email]) async {
    final connect = email==null;
    final fields = connect ? {'email':'Gmail address','password':'Google app password'} :
      {'to':'Recipient email','subject':'Subject','body':'Application message'};
    final values = <String,dynamic>{'email':email};
    final ok = await showDialog<bool>(context: context,builder: (context) => EditorPage(
      title: Text(connect ? 'App password' : 'New application'),
      content: SingleChildScrollView(child:Column(spacing:18,crossAxisAlignment:CrossAxisAlignment.stretch,mainAxisSize: MainAxisSize.min,children: [
        if(!connect) Text('From $email'),
        if (connect) const Text('Use a 16-character app password from Google Account → Security → 2-Step Verification. Never enter your normal password.'),
        for (final f in fields.entries) TextField(decoration: InputDecoration(labelText:f.value),
          obscureText: f.key=='password', autocorrect: false,enableSuggestions: false,
          maxLines: f.key=='body' ? 6 : 1,onChanged: (v) => values[f.key]=v),
        if (!connect) const Text('Sends once when applications are enabled for this account.'),
      ])),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context),child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(context,true),child: Text(connect ? 'Connect' : 'Queue application')),
      ]));
    if (ok==true) await run(connect ? 'connect' : 'queue',values);
  }

  Future<void> remove(String email) async {
    final ok = await showDialog<bool>(context: context,builder: (context) => AlertDialog(
      title: Text('Disconnect $email?'),content: const Text('Deletes its local queue and history. You can revoke access in your Google Account.'),
      actions: [TextButton(onPressed: () => Navigator.pop(context),child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(context,true),child: const Text('Disconnect'))]));
    if (ok==true) await run('remove',{'email':email});
  }

  Widget account(dynamic a) {
    final String email=a['email'];
    return Card(child: Column(children: [
      if (widget.settings) ListTile(title: Text(email),trailing: IconButton(tooltip:'Disconnect',onPressed: busy ? null : () => remove(email),icon: const Icon(Icons.link_off)))
      else SwitchListTile(title: Text(email),subtitle: Text(a['active'] ? 'Sending enabled' : 'Paused'),value:a['active'],
        onChanged: busy ? null : (v) => run('toggle',{'email':email,'active':v})),
      Wrap(children: [
        TextButton(onPressed: busy ? null : () => run('inbox',{'email':email}),child: const Text('Inbox')),
        if (!widget.settings) TextButton(onPressed: busy ? null : () => compose(email),child: const Text('New application')),
      ]),
      if (!widget.settings) for (final j in a['jobs'])
        ListTile(title: Text(j['subject']),subtitle: Text("${j['to']}\n${j['status']}"),
          trailing: j['status']=='Queued' ? IconButton(tooltip:'Cancel queued application',icon: const Icon(Icons.close),
            onPressed: busy ? null : () => run('cancel',{'email':email,'id':j['id']})) : null),
    ]));
  }

  @override
  Widget build(BuildContext context) {
    if (widget.preview) {
      final jobs = accounts.expand((a) => a['jobs'] as List);
      final active = accounts.where((a) => a['active']==true).length;
      return ListView(padding:EdgeInsets.zero,children:[
        DashboardSection('Applications',
          action: TextButton(onPressed: busy ? null : () async {
            await openTool(context, const Applications(settings:true));
            await run('list');
          }, child: Text(accounts.isEmpty ? 'Connect Gmail' : 'Accounts')),
          child: Row(spacing:10,children:[
            Metric('Active', '$active/${accounts.length}'),
            Metric('Queued', jobs.where((j)=>j['status']=='Queued').length.toString()),
            Metric('Sent', jobs.where((j)=>j['status']=='Sent').length.toString()),
          ])),
        if(error!=null) Padding(padding:const EdgeInsets.all(16),child:Text(error!,style:TextStyle(color:Theme.of(context).colorScheme.error))),
        if(accounts.isEmpty && !busy && error==null) const Padding(
          padding:EdgeInsets.symmetric(horizontal:32,vertical:48),
          child:Column(children:[
            Icon(Icons.outgoing_mail,size:38,color:muted),
            SizedBox(height:16),
            Text('No accounts connected',style:TextStyle(fontSize:17,fontWeight:FontWeight.w600)),
            SizedBox(height:8),
            Text('Connect Gmail to send applications and track their status here.',textAlign:TextAlign.center,style:TextStyle(color:muted)),
          ])),
        for(final a in accounts) Padding(padding:const EdgeInsets.symmetric(horizontal:12),child:account(a)),
      ]);
    }
    return Scaffold(
    appBar: AppBar(title: Text(widget.settings ? 'Gmail accounts' : 'Applications')),
    body: ListView(padding: const EdgeInsets.all(16),children: [
      if(widget.settings) const Caption('Google access'),
      if(widget.settings) const SizedBox(height:10),
      Text(widget.settings ? 'Choose a Google account to read mail and send applications. Gmail requires full mail access for IMAP and SMTP. Sending starts paused.'
        : 'Enabled accounts send queued applications in the background. Pausing stops new sends and keeps inbox access. A message already sending may finish.'),
      const SizedBox(height:16),
      FilledButton(onPressed: busy ? null : () async {
        if (widget.settings) {
          await run('google');
        } else {
          await openTool(context,const Applications(settings:true));
          await run('list');
        }
      },child: Text(widget.settings ? 'Continue with Google' : 'Manage Gmail accounts')),
      if(widget.settings) TextButton(onPressed:busy?null:()=>compose(),child:const Text('Use an app password instead')),
      if (busy) const LinearProgressIndicator(),
      if (error!=null) Text(error!,style: TextStyle(color:Theme.of(context).colorScheme.error)),
      for (final a in accounts) account(a),
    ]));
  }
}

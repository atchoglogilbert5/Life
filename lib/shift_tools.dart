import 'dart:async';
import 'design.dart';
import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'records.dart' show RecordsStore;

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
    if (shift['status'] == 'Completed' || shift['status'] == 'Confirmed') return Outcome.sure;
    if (shift['status'] == 'Planned') result = Outcome.possible;
  }
  return result;
}

// Only university blocks are manual. Legacy manual work outcomes are ignored.
Outcome calendarOutcome(String day, List<Map<String,String>> shifts, Map<String,String> marks) =>
    marks[day] == Outcome.uni.name ? Outcome.uni : automatic(day, shifts);

class Results extends StatefulWidget {
  const Results({super.key, required this.shifts,required this.store});
  final RecordsStore store;
  final List<Map<String,String>> shifts;
  @override
  State<Results> createState() => _ResultsState();
}

class _ResultsState extends State<Results> {
  static const key = 'ops.results.v1';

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
      final values = Map<String,String>.from(jsonDecode(await widget.store.read(key) ?? '{}'));
      values.removeWhere((_, value) => value != Outcome.uni.name);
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
        ListTile(leading: dot(Outcome.uni), title: Text(Outcome.uni.label), selected: marks![day]==Outcome.uni.name,
            onTap: () => Navigator.pop(context,Outcome.uni.name)),
        ListTile(title: Text('Automatic · ${automatic(day,widget.shifts).label}'),
          onTap: () => Navigator.pop(context,'auto')),
      ])));
    if (choice == null || !mounted) return;
    final next = {...marks!,day: choice};
    if (choice == 'auto') next.remove(day);
    try {
      await widget.store.write(key,jsonEncode(next));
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
            final o = calendarOutcome(day,widget.shifts,marks!);
            return Semantics(label: '$day · ${o.label}',button: true,child: InkWell(onTap: () => edit(day),
              child: Container(alignment: Alignment.center,decoration: BoxDecoration(color: o==Outcome.uni ? Colors.black : o.color.withValues(alpha:0.14),
                borderRadius: BorderRadius.circular(9),border: Border.all(color: DateUtils.isSameDay(date,DateTime.now()) ? Colors.white : o==Outcome.uni ? Colors.white38 : Colors.transparent)),
                child: Text('$n',style: TextStyle(color: o==Outcome.uni ? Colors.white : o.color,
                  fontWeight: FontWeight.bold,decoration: DateUtils.isSameDay(date,DateTime.now()) ? TextDecoration.underline : null)))));
          }),
        const SizedBox(height: 14),
        const Text('Work statuses are calculated from shift records. Only university days can be marked manually.',style:TextStyle(color:muted,fontSize:12)),
        const SizedBox(height: 8),
        Wrap(spacing: 12,runSpacing: 8,children: [for (final o in Outcome.values)
          Row(mainAxisSize: MainAxisSize.min,children: [dot(o),Text(' ${o.label}',style:const TextStyle(fontSize:12))])]),

      ]));
  }
}

class Applications extends StatefulWidget {
  const Applications({super.key,this.settings=false,this.onProfile});
  final bool settings;
  final VoidCallback? onProfile;
  @override
  State<Applications> createState() => _ApplicationsState();
}

class _ApplicationsState extends State<Applications> {
  static const mail = MethodChannel('ops/mail');
  List accounts = [];
  bool busy = false;
  String? error;
  String? verified;
  Timer? timer;

  @override
  void initState() {
    super.initState();
    run('list');
    timer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (!busy && accounts.isNotEmpty && ModalRoute.of(context)?.isCurrent == true) run('list');
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> run(String action,[Map<String,dynamic>? args]) async {
    if (busy || !mounted) return;
    setState(() { busy=true; if (action!='list') { error=null; verified=null; } });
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
        if(action=='list') {
          final diagnostics = await mail.invokeListMethod('diagnostics') ?? [];
          if (!mounted) return;
          final saved = diagnostics.isNotEmpty ? diagnostics.first['message'] as String? : null;
          if (saved != null && saved.isNotEmpty) error = saved;
        }
        if(action=='test'){
          verified='Inbox and sending access verified.';
        } else if(action=='google'){
          verified='Google connected. Inbox and sending access verified.';
        }
      }
    } on PlatformException catch (e) {
      error=e.message?.trim().isNotEmpty == true ? e.message : 'Gmail operation failed (${e.code}).';
    } catch (e) {
      error='Gmail operation failed (${e.runtimeType}).';
    } finally {
      if (mounted) setState(() => busy=false);
    }
  }

  Future<void> compose(String email) async {
    const fields = {'to':'Recipient email','subject':'Subject','body':'Application message'};
    final values = <String,dynamic>{'email':email};
    final ok = await showDialog<bool>(context: context,builder: (context) => EditorPage(
      title: const Text('New application'),
      content: SingleChildScrollView(child:Column(spacing:18,crossAxisAlignment:CrossAxisAlignment.stretch,mainAxisSize: MainAxisSize.min,children: [
        Text('From $email'),
        for (final f in fields.entries) TextField(decoration: InputDecoration(labelText:f.value),
          autocorrect: false,enableSuggestions: false,
          maxLines: f.key=='body' ? 6 : 1,onChanged: (v) => values[f.key]=v),
        const Text('Sends once when applications are enabled for this account.'),
      ])),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context),child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(context,true),child: const Text('Queue application')),
      ]));
    if (ok==true) await run('queue',values);
  }

  Future<void> remove(String email) async {
    final ok = await showDialog<bool>(context: context,builder: (context) => AlertDialog(
      title: Text('Disconnect $email?'),content: const Text('Deletes its local queue and history. You can revoke access in your Google Account.'),
      actions: [TextButton(onPressed: () => Navigator.pop(context),child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(context,true),child: const Text('Disconnect'))]));
    if (ok==true) await run('remove',{'email':email});
  }

  String accountLabel(String email) {
    final match = RegExp(r'^atchoglogilbert(\d*)@gmail\.com$', caseSensitive: false).firstMatch(email);
    if (match == null) return email;
    final number = match.group(1)!;
    return 'AG${number.isEmpty ? '0' : number}';
  }

  Future<void> accountActions(dynamic a) async {
    final String email = a['email'];
    final bool active = a['active'] == true;
    final action = await showModalBottomSheet<String>(context: context,
      builder: (context) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(title: Text(email), subtitle: Text(active ? 'Sending enabled' : 'Paused')),
        if (accountError(a).isNotEmpty) Padding(padding: const EdgeInsets.symmetric(horizontal:16),child:errorMessage(accountError(a))),
        ListTile(leading: Icon(active ? Icons.pause : Icons.play_arrow),
          title: Text(active ? 'Pause sending' : 'Resume sending'),
          onTap: () => Navigator.pop(context, 'toggle')),
        ListTile(leading: const Icon(Icons.mail_outline), title: const Text('Inbox'),
          onTap: () => Navigator.pop(context, 'inbox')),
        ListTile(leading: const Icon(Icons.add), title: const Text('New application'),
          onTap: () => Navigator.pop(context, 'compose')),
      ])));
    if (!mounted || action == null) return;
    if (action == 'toggle') await run('toggle', {'email':email,'active':!active});
    if (action == 'inbox') await run('inbox', {'email':email});
    if (action == 'compose') await compose(email);
  }

  String accountError(dynamic a) => (a['lastError'] as String?)?.trim() ?? '';

  Widget errorMessage(String message) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: SelectableText(message, style: TextStyle(color: Theme.of(context).colorScheme.error)),
  );

  Widget accountKpis(dynamic a) {
    final String email = a['email'];
    final List jobs = a['jobs'] as List;
    final sent = jobs.where((j) => j['status'] == 'Sent').length;
    final active = a['active'] == true;
    final failed = accountError(a).isNotEmpty;
    return Semantics(
      button: true,
      label: '${accountLabel(email)}${active ? ', Sending enabled' : ', Paused'}. Open account actions.',
      child: InkWell(
        onTap: busy ? null : () => accountActions(a),
        child: Padding(padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(children: [
            Tooltip(message: failed ? accountError(a) : active ? 'Sending enabled' : 'Paused',
              child: Container(width: 8, height: 8,
                decoration: BoxDecoration(shape: BoxShape.circle, color: failed ? Theme.of(context).colorScheme.error : active ? const Color(0xff47cf89) : muted))),
            const SizedBox(width: 8),
            Expanded(child: Tooltip(message: email, child: Text(accountLabel(email),
              maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600)))),
            Text(sent.toString(), key: ValueKey('sent-$email'),
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          ])),
      ),
    );
  }

  Widget account(dynamic a) {
    final String email=a['email'];
    return Card(child: Column(children: [
      if (widget.settings) ListTile(title: Text(email),subtitle:Text(a['oauth']==true?'Connected · test connection':'Reconnect with Google'),trailing: IconButton(tooltip:'Disconnect',onPressed: busy ? null : () => remove(email),icon: const Icon(Icons.link_off)))
      else SwitchListTile(title: Text(email),subtitle: Text(a['active'] ? 'Sending enabled' : 'Paused'),value:a['active'],
        onChanged: busy ? null : (v) => run('toggle',{'email':email,'active':v})),
      if (accountError(a).isNotEmpty) Padding(padding: const EdgeInsets.symmetric(horizontal:12), child:errorMessage(accountError(a))),
      Wrap(children: [
        TextButton(onPressed: busy ? null : () => run('inbox',{'email':email}),child: const Text('Inbox')),
        if(widget.settings && a['oauth']==true) TextButton(onPressed:busy?null:()=>run('test',{'email':email}),child:const Text('Test connection')),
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
    if (!widget.settings) {
      final linked = accounts.where((a)=>a['oauth']==true).toList();
      return ListView(padding:EdgeInsets.zero,children:[
        DashboardSection('Gmail accounts',
          action: TextButton(onPressed:widget.onProfile, child:const Text('Open Profile')),
          child: Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
            if(busy && linked.isEmpty) const LinearProgressIndicator(),
            if(error!=null) errorMessage(error!),
            if(linked.isEmpty && !busy) const Padding(
              padding:EdgeInsets.symmetric(vertical:12),
              child:Text('No accounts connected. Connect Gmail in Profile.',style:TextStyle(color:muted))),
            if(linked.isNotEmpty) const Padding(padding: EdgeInsets.only(bottom: 4),
              child: Row(children: [
                Expanded(child: Text('Gmail', style: TextStyle(color: muted, fontSize: 11))),
                Text('Sent', style: TextStyle(color: muted, fontSize: 11)),
              ])),
            for(final a in linked) ...[
              accountKpis(a),
              if(accountError(a).isNotEmpty) errorMessage('${accountLabel(a['email'])}: ${accountError(a)}'),
            ],
          ])),
        DashboardSection('Indeed Crawler', child: const ListTile(
          leading: Icon(Icons.search), title: Text('Coming soon'),
          subtitle: Text('Crawler not configured yet.'),
        )),
        if(linked.any((a)=>(a['jobs'] as List).isNotEmpty))
          DashboardSection('Application history', child: Column(children:[
            for(final a in linked.where((a)=>(a['jobs'] as List).isNotEmpty))
              ExpansionTile(title:Text(a['email']),children:[
                for(final j in a['jobs'])
                  ListTile(title: Text(j['subject']),subtitle: Text("${j['to']}\n${j['status']}"),
                    trailing: j['status']=='Queued' ? IconButton(tooltip:'Cancel queued application',icon:const Icon(Icons.close),
                      onPressed: busy ? null : () => run('cancel',{'email':a['email'],'id':j['id']})) : null),
              ]),
          ])),
      ]);
    }
    return Container(
      padding:const EdgeInsets.all(16),
      decoration:BoxDecoration(color:panel,borderRadius:BorderRadius.circular(16)),
      child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        const Row(children:[
          Icon(Icons.mail_outline,size:20), SizedBox(width:10),
          Expanded(child:Text('Gmail connections',style:TextStyle(fontSize:17,fontWeight:FontWeight.w600))),
        ]),
        const SizedBox(height:8),
        const Text('Shared across Shifts, Accounts Receivable and Accounts Payable. New accounts start paused.',style:TextStyle(color:muted,fontSize:13,height:1.45)),
        const SizedBox(height:12),
        FilledButton(onPressed:busy?null:()=>run('google'),child:const Text('Connect Gmail')),
        if(busy) const LinearProgressIndicator(),
        if(error!=null) errorMessage(error!),
        if(verified!=null) Text(verified!,style:const TextStyle(color:Color(0xff47cf89))),
        for(final a in accounts) account(a),
        const SizedBox(height:6),
        const Text('Choose an account on your phone. Ops verifies inbox and sending access before connecting. Test connection rechecks access without sending mail.',style:TextStyle(color:muted,fontSize:12)),
      ]));
  }
}

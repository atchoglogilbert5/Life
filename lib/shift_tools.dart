import 'dart:async';
import 'design.dart';
import 'calendar_mail.dart';
import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'records.dart' show RecordsStore;

Future<void> openTool(BuildContext context, Widget page) =>
    Navigator.push<void>(context, MaterialPageRoute(builder: (_) => page));

enum Outcome {
  sure('Confirmed', Color(0xff47cf89)),
  uni('University', Colors.black),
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

class InboxSnapshot {
  const InboxSnapshot(this.messages,this.errors,this.syncedAt,this.accounts,{this.accountErrors=const {}});
  final Map<String,String> accountErrors;
  final List<InboxMail> messages;
  final List<String> errors;
  final int syncedAt,accounts;
  static const empty = InboxSnapshot([],[],0,0);
  static Future<InboxSnapshot> fetch(bool sync) async {
    final rows = await const MethodChannel('ops/calendar').invokeListMethod(sync?'sync':'cached') ?? [];
    final messages = <InboxMail>[];
    final errors = <String>[];
    final accountErrors=<String,String>{};
    var syncedAt = 0;
    for(final a in rows.whereType<Map>()){
      final time=(a['syncedAt'] as num?)?.toInt()??0;
      if(time>0 && (syncedAt==0||time<syncedAt)) syncedAt=time;
      final error=a['error']?.toString()??'';
      if(error.isNotEmpty) {
        final email=a['email'].toString().toLowerCase();
        accountErrors[email]=error;
        errors.add("$email: $error");
      }
      for(final row in (a['messages'] as List? ?? []).whereType<Map>()) {
        messages.add(InboxMail.fromMap(row));
      }
    }
    return InboxSnapshot(messages,errors,syncedAt,rows.length,accountErrors:accountErrors);
  }
}

class InboxSync extends ChangeNotifier {
  InboxSnapshot snapshot=InboxSnapshot.empty;
  bool loading=false;
  String? failure;
  Future<void>? pending;
  Future<void> refresh() => pending ??= _refresh().whenComplete(()=>pending=null);
  Future<void> _refresh() async {
    loading=true; failure=null; notifyListeners();
    try {
      snapshot=await InboxSnapshot.fetch(false).timeout(const Duration(seconds:5));
      notifyListeners();
      snapshot=await InboxSnapshot.fetch(true).timeout(const Duration(seconds:110));
    } on TimeoutException {
      failure='Inbox refresh timed out. Cached results are retained. Tap Retry to try again.';
    } catch(e) {
      failure=e is PlatformException ? e.message??e.code : 'Inbox sync unavailable.';
    } finally { loading=false; notifyListeners(); }
  }
}

final inboxSync=InboxSync();

class SyncStatus extends StatelessWidget {
  const SyncStatus({super.key,required this.sync});
  final InboxSync sync;
  @override
  Widget build(BuildContext context) {
    final snapshot=sync.snapshot;
    final time=snapshot.syncedAt==0?null:DateTime.fromMillisecondsSinceEpoch(snapshot.syncedAt);
    return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Row(children:[
        Expanded(child:Text(sync.loading?'Checking Gmail inboxes…':time==null?'No successful inbox sync yet':'Last sync: ${MaterialLocalizations.of(context).formatShortDate(time)} ${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(time))}',style:TextStyle(color:mutedColor(context),fontSize:12))),
        IconButton(tooltip:'Refresh inboxes',onPressed:sync.loading?null:()=>sync.refresh(),icon:const Icon(Icons.refresh)),
      ]),
      if(sync.loading) const LinearProgressIndicator(),
      if(sync.failure!=null) Text(sync.failure!,style:TextStyle(color:Theme.of(context).colorScheme.error)),
      for(final error in snapshot.errors) Text(error,style:TextStyle(color:Theme.of(context).colorScheme.error)),
      if(!sync.loading && snapshot.accounts==0 && sync.failure==null) Text('Connect Gmail in Settings.',style:TextStyle(color:mutedColor(context),fontSize:12)),
      if(snapshot.accounts>0) Text('${snapshot.accounts} linked accounts · up to 300 recent messages each · last 90 days',style:TextStyle(color:mutedColor(context),fontSize:11)),
    ]);
  }
}

Widget mailDetails(BuildContext context,InboxMail mail) => Padding(padding:const EdgeInsets.fromLTRB(12,0,12,16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
  SelectableText(mail.subject,style:const TextStyle(fontWeight:FontWeight.w600)),
  const SizedBox(height:6),
  SelectableText('${mail.sender} → ${mail.account}'),
  Text(mail.received.toLocal().toString().substring(0,16),style:TextStyle(color:mutedColor(context),fontSize:12)),
  const SizedBox(height:8),
  SelectableText(mail.body),
]));

class ReceivableInbox extends StatefulWidget {
  const ReceivableInbox({super.key});
  @override
  State<ReceivableInbox> createState()=>_ReceivableInboxState();
}
class _ReceivableInboxState extends State<ReceivableInbox> {
  @override
  void initState(){super.initState(); inboxSync.addListener(changed); WidgetsBinding.instance.addPostFrameCallback((_) {if(mounted) inboxSync.refresh();});}
  void changed(){if(mounted)setState((){});}
  @override
  void dispose(){inboxSync.removeListener(changed);super.dispose();}
  @override
  Widget build(BuildContext context){
    final todos=paymentTodos(inboxSync.snapshot.messages);
    return DashboardSection('Payment follow-ups',child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Row(children:[Metric('To review',todos.length.toString()),Metric('Companies',todos.map((t)=>t.mail.sender).toSet().length.toString())]),
      const SizedBox(height:8),
      const SizedBox(height:8),
      if(todos.isEmpty) Text('No payment-related messages found in scanned inboxes.',style:TextStyle(color:mutedColor(context))),
      for(final todo in todos) ExpansionTile(
        leading:const Icon(Icons.pending_actions,color:Color(0xffffd85c)),
        title:Text(todo.mail.company.isEmpty?todo.mail.sender:todo.mail.company),
        subtitle:Text(todo.action),
        children:[mailDetails(context,todo.mail)],
      ),
      Text('Suggested actions only. Confirm receipt against your bank account.',style:TextStyle(color:mutedColor(context),fontSize:12)),
    ]));
  }
}

Outcome inboxOutcome(String day,List<Map<String,String>> shifts,Map<String,String> marks,List<ShiftMail> mail) {
  final base=calendarOutcome(day,shifts,marks);
  if(base==Outcome.uni||base==Outcome.sure)return base;
  final matches=mail.where((m)=>m.day==day);
  if(matches.any((m)=>m.outcome==MailOutcome.confirmed))return Outcome.sure;
  if(matches.any((m)=>m.outcome==MailOutcome.possible))return Outcome.possible;
  return Outcome.empty;
}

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
    inboxSync.addListener(changed);
    WidgetsBinding.instance.addPostFrameCallback((_) {if(mounted) inboxSync.refresh();});
  }

  void changed(){if(mounted)setState((){});}
  @override
  void dispose(){inboxSync.removeListener(changed);super.dispose();}

  Future<void> load() async {
    try {
      final values = Map<String,String>.from(jsonDecode(await widget.store.read(key) ?? '{}'));
      values.removeWhere((_, value) => value != Outcome.uni.name);
      if (mounted) setState(() => marks = values);
    } catch (_) {
      if (mounted) setState(() => error = 'Unable to load results');
    }
  }

  List<String> get scheduleErrors => [
    if(inboxSync.failure!=null) inboxSync.failure!,
    ...inboxSync.snapshot.errors,
  ];

  Future<void> showScheduleError() async {
    final retry=await showDialog<bool>(
      context:context,
      builder:(context)=>AlertDialog(
        title:const Text('Schedule refresh failed'),
        scrollable:true,
        content:SelectableText(scheduleErrors.join('\n\n')),
        actions:[
          TextButton(onPressed:()=>Navigator.pop(context,false),child:const Text('Close')),
          TextButton(onPressed:()=>Navigator.pop(context,true),child:const Text('Retry')),
        ],
      ),
    );
    if(retry==true && mounted) await inboxSync.refresh();
  }

  Widget scheduleRefreshButton(){
    if(inboxSync.loading){
      return SizedBox(width:48,height:48,child:Center(
        child:Semantics(label:'Refreshing schedule',child:const SizedBox.square(
          dimension:20,child:CircularProgressIndicator(strokeWidth:2),
        )),
      ));
    }
    if(scheduleErrors.isNotEmpty){
      return IconButton(tooltip:'Schedule refresh error',color:Theme.of(context).colorScheme.error,
        onPressed:showScheduleError,icon:const Icon(Icons.error_outline));
    }
    return IconButton(tooltip:'Refresh schedule',onPressed:()=>inboxSync.refresh(),icon:const Icon(Icons.refresh));
  }

  Widget dot(Outcome o) => Container(width: 14, height: 14,
    decoration: BoxDecoration(color: o.color, shape: BoxShape.circle, border: Border.all(color: Colors.white54)));

  Widget shiftDetailRow(IconData icon,String label,String value)=>Padding(
    padding:const EdgeInsets.symmetric(vertical:6),
    child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Icon(icon,size:17,color:mutedColor(context)),const SizedBox(width:10),
      Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(label,style:TextStyle(fontSize:11,color:mutedColor(context))),
        const SizedBox(height:3),Text(value,style:const TextStyle(fontWeight:FontWeight.w500)),
      ])),
    ]),
  );

  Widget shiftOfferCard(ShiftMail m){
    final outcome=m.outcome==MailOutcome.confirmed?Outcome.sure:m.outcome==MailOutcome.possible?Outcome.possible:Outcome.empty;
    final label=m.outcome==MailOutcome.confirmed?'Confirmed':m.outcome==MailOutcome.possible?'Possible shift':'Cancelled';
    return Container(
      margin:const EdgeInsets.only(bottom:12),
      padding:const EdgeInsets.all(14),
      decoration:BoxDecoration(color:panelColor(context),borderRadius:BorderRadius.circular(14),
        border:Border.all(color:edgeColor(context))),
      child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(children:[
          Expanded(child:Text(m.mail.company.isEmpty?m.mail.sender:m.mail.company,style:const TextStyle(fontSize:16,fontWeight:FontWeight.w600))),
          dot(outcome),const SizedBox(width:6),Text(label,style:TextStyle(color:outcome.color,fontSize:12)),
        ]),
        const SizedBox(height:8),
        shiftDetailRow(Icons.schedule,'Hours',m.hours),
        shiftDetailRow(Icons.location_on_outlined,'Location',m.location),
        shiftDetailRow(Icons.work_outline,'Details',m.offer.subject),
        ExpansionTile(tilePadding:EdgeInsets.zero,title:const Text('Offer details'),children:[
          SelectableText(m.dayDetails.isEmpty?m.offer.current:m.dayDetails),
        ]),
        ExpansionTile(tilePadding:EdgeInsets.zero,title:const Text('Latest email'),children:[mailDetails(context,m.mail)]),
      ]),
    );
  }

  Future<void> edit(String day) async {
    final matches=classifyMail(inboxSync.snapshot.messages).where((m)=>m.day==day).toList()..sort((a,b)=>b.mail.received.compareTo(a.mail.received));
    final logged=widget.shifts.where((s)=>s['date']==day).toList();
    final choice=await showModalBottomSheet<String>(context:context,isScrollControlled:true,showDragHandle:true,builder:(context)=>
      SafeArea(child:SizedBox(height:MediaQuery.sizeOf(context).height*.78,child:ListView(
        padding:const EdgeInsets.fromLTRB(18,4,18,16),children:[
          Text(MaterialLocalizations.of(context).formatFullDate(DateTime.parse(day)),style:Theme.of(context).textTheme.titleLarge),
          const SizedBox(height:8),
          Text('${matches.where((m)=>m.outcome!=MailOutcome.cancelled).length} shift offers',style:TextStyle(color:mutedColor(context))),
          const SizedBox(height:16),
          if(matches.isEmpty) const Text('No concrete shift offers found for this day.'),
          for(final m in matches) shiftOfferCard(m),
          if(logged.isNotEmpty) ...[
            const Text('Work Log',style:TextStyle(fontWeight:FontWeight.w600)),
            for(final r in logged) ListTile(contentPadding:EdgeInsets.zero,title:Text(r['name']??''),subtitle:Text("${r['start']??'—'} – ${r['end']??'—'} · ${r['status']??''}")),
          ],
          const Divider(),
          ListTile(leading:dot(Outcome.uni),title:const Text('University'),selected:marks![day]==Outcome.uni.name,onTap:()=>Navigator.pop(context,Outcome.uni.name)),
          ListTile(title:Text('Automatic · ${inboxOutcome(day,widget.shifts,{},matches).label}'),onTap:()=>Navigator.pop(context,'auto')),
        ],
      ))));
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
    final mail=classifyMail(inboxSync.snapshot.messages);
    return DashboardSection('Schedule', action:scheduleRefreshButton(), child: marks == null
      ? Text(error??'')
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
            final o = inboxOutcome(day,widget.shifts,marks!,mail);
            final work=inboxOutcome(day,widget.shifts,{},mail);
            final split=o==Outcome.uni&&(work==Outcome.possible||work==Outcome.sure);
            final today=DateUtils.isSameDay(date,DateTime.now());
            return Semantics(label:split?'$day · University + ${work.label}':'$day · ${o.label}',button:true,child:InkWell(onTap:()=>edit(day),
              child:Container(alignment:Alignment.center,decoration:BoxDecoration(
                color:split?null:o==Outcome.uni?Colors.black:o.color.withValues(alpha:.14),
                gradient:split?LinearGradient(begin:Alignment.topLeft,end:Alignment.bottomRight,colors:[Colors.black,Colors.black,work.color,work.color],stops:const [0,.5,.5,1]):null,
                borderRadius:BorderRadius.circular(9),border:Border.all(color:today?Theme.of(context).colorScheme.onSurface:o==Outcome.uni?Colors.white38:Colors.transparent)),
                child:Text('$n',style:TextStyle(color:o==Outcome.uni?Colors.white:o.color,fontWeight:FontWeight.bold,
                  shadows:split?const [Shadow(color:Colors.black,blurRadius:3)]:null,decoration:today?TextDecoration.underline:null)))));

          }),
        const SizedBox(height: 14),
        Wrap(spacing: 12,runSpacing: 8,children: [for (final o in Outcome.values)
          Row(mainAxisSize: MainAxisSize.min,children: [dot(o),Text(' ${o.label}',style:const TextStyle(fontSize:12))])]),

      ]));
  }
}

class Applications extends StatefulWidget {
  const Applications({super.key,this.settings=false,this.details=false,this.embedded=false,this.onProfile,this.calendar,this.onRefresh});
  final bool settings,details,embedded;
  final VoidCallback? onProfile;
  final Widget? calendar;
  final Future<void> Function()? onRefresh;
  @override
  State<Applications> createState() => _ApplicationsState();
}

class _ApplicationsState extends State<Applications> {
  static const mail = MethodChannel('ops/mail');
  List accounts = [];
  final retryingAccounts=<String>{};
  static const activityChannel=MethodChannel('ops/activity');
  final liveActivity=ValueNotifier<Map<dynamic,dynamic>>({});
  bool activityBusy=false;
  bool crawlerChecking=false;
  Timer? activityTimer;
  bool busy = false;
  String? error;

  Timer? timer;

  @override
  void initState() {
    super.initState();
    inboxSync.addListener(inboxChanged);
    run('list');
    refreshActivity();
    activityTimer=Timer.periodic(const Duration(seconds:2),(_)=>refreshActivity());
    timer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (!busy && ModalRoute.of(context)?.isCurrent == true) run('list');
    });
  }

  void inboxChanged(){if(mounted)setState((){});}

  Future<void> refreshActivity() async {
    if(activityBusy||!mounted)return;
    activityBusy=true;
    try {
      final value=await activityChannel.invokeMapMethod<dynamic,dynamic>('status');
      if(mounted&&value!=null){liveActivity.value=value;setState((){});}
    } catch(_) {
      // Do not infer activity from the enabled flag when the live channel is unavailable.
      if(mounted){liveActivity.value={};setState((){});}
    } finally {activityBusy=false;}
  }

  Map<dynamic,dynamic> activityFor(String email)=>(liveActivity.value['accounts'] as Map?)?[email] as Map? ?? {};
  bool isWorking(String email){final activity=activityFor(email);return (activity['sending'] as String?)?.isNotEmpty==true||activity['checkingInbox']==true;}

  @override
  void dispose() {
    inboxSync.removeListener(inboxChanged);
    timer?.cancel();
    activityTimer?.cancel();
    liveActivity.dispose();
    super.dispose();
  }

  Future<void> run(String action,[Map<String,dynamic>? args]) async {
    if (busy || !mounted) return;
    setState(() { busy=true; if (action!='list') { error=null; } });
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
          error=saved?.trim().isNotEmpty==true?saved:null;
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
    const fields = {'company':'Target company (optional)','to':'Recipient email','subject':'Subject','body':'Application message'};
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
        ListTile(title: Text(email), subtitle: Text(sendingStatus(a))),
        ListTile(title:const Text('Sent since last start'),trailing:Text((a['sessionSent']??0).toString())),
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

  String accountError(dynamic a) {
    final sending=(activityFor(a['email'].toString())['error'] as String? ?? a['lastError'] as String? ?? '').trim();
    final inbox=inboxSync.snapshot.accountErrors[a['email'].toString().toLowerCase()]??'';
    return [if(sending.isNotEmpty)sending,if(inbox.isNotEmpty && inbox!=sending)inbox].join('\n');
  }

  Widget errorMessage(String message) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: SelectableText(message, style: TextStyle(color: Theme.of(context).colorScheme.error)),
  );

  String sendingStatus(dynamic a) {
    final email=a['email'].toString();
    if(retryingAccounts.contains(email))return 'Retrying';
    final activity=activityFor(email);
    if(accountError(a).isNotEmpty) return 'Error';
    if((activity['sending'] as String?)?.isNotEmpty==true)return 'Sending';
    if(activity['checkingInbox']==true)return 'Checking inbox';
    return a['active']==true?'Enabled · idle':'Paused';
  }

  Color statusColor(dynamic a) => accountError(a).isNotEmpty?const Color(0xffe65353):
    a['active']==true?(isDark(context)?const Color(0xff47cf89):const Color(0xff16844b)):
      (isDark(context)?const Color(0xffffd85c):const Color(0xffa66d00));

  Widget accountKpis(dynamic a) {
    final String email=a['email'];
    final active=a['active']==true;
    final sent=(a['sessionSent'] as num?)?.toInt()??0;
    final color=statusColor(a);
    return Padding(padding:const EdgeInsets.symmetric(vertical:6),child:Row(children:[
      Expanded(child:InkWell(onTap:busy?null:()=>accountActions(a),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(accountLabel(email),style:const TextStyle(fontWeight:FontWeight.w600)),
        Text(sendingStatus(a),style:TextStyle(color:color,fontSize:12)),
      ]))),
      SizedBox(width:44,child:Text(sent.toString(),textAlign:TextAlign.center,key:ValueKey('sent-$email'),style:const TextStyle(fontSize:18,fontWeight:FontWeight.w600))),
      IconButton(tooltip:active?'Pause sending':'Resume sending',onPressed:busy?null:()=>run('toggle',{'email':email,'active':!active}),icon:Icon(active?Icons.pause_circle_outline:Icons.play_circle_outline,color:color)),
    ]));
  }

  Widget account(dynamic a) {
    final String email=a['email'];
    final name=(a['fullName'] as String? ?? '').trim();
    final nickname=accountLabel(email);
    final linked=a['oauth']==true;
    return ListTile(
      contentPadding:EdgeInsets.zero,
      title:Text(nickname==email?email.split('@').first:nickname),
      subtitle:Text(name.isEmpty?email:name),
      onLongPress:busy?null:()=>remove(email),
      trailing:linked?const _Connected():TextButton(onPressed:busy?null:()=>run('google'),child:const Text('Connect')),
    );
  }

  Future<void> applicationDetails() async {
    await openTool(context,Scaffold(appBar:AppBar(title:const Text('Gmail applications')),
      body:Applications(details:true,onProfile:widget.onProfile)));
    if(mounted) await run('list');
  }

  Widget applicationPreview(Map application,{required bool current}){
    final company=application['company']?.toString().trim()??'';
    final recipient=application['recipient']?.toString()??'';
    final domain=recipient.contains('@')?recipient.split('@').last:'';
    final target=company.isNotEmpty?company:domain.isNotEmpty?'$domain (recipient domain; company not recorded)':'Company not recorded';
    return Card(child:Padding(padding:const EdgeInsets.all(10),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      Text(target,style:const TextStyle(fontWeight:FontWeight.w600)),
      const SizedBox(height:4),
      SelectableText(recipient),
      const SizedBox(height:4),
      Text(application['subject']?.toString()??''),
      if(!current)const Text('Sent',style:TextStyle(color:Color(0xff47cf89),fontSize:12)),
      ExpansionTile(tilePadding:EdgeInsets.zero,title:const Text('Application message',style:TextStyle(fontSize:13)),children:[SelectableText(application['body']?.toString()??'')]),
    ])));
  }

  Future<void> accountStatusPopup(dynamic a) async {
    final String email=a['email'];
    final issue=accountError(a);
    if(issue.isNotEmpty){
      final retry=await showDialog<bool>(context:context,builder:(context)=>AlertDialog(
        title:Text('${accountLabel(email)} — Error'),scrollable:true,
        content:SelectableText(issue),
        actions:[TextButton(onPressed:()=>Navigator.pop(context,false),child:const Text('Close')),TextButton(onPressed:()=>Navigator.pop(context,true),child:const Text('Retry'))],
      ));
      if(retry==true&&mounted&&!retryingAccounts.contains(email)){
        setState(()=>retryingAccounts.add(email));
        try{
          if((activityFor(email)['error'] as String? ?? a['lastError'] as String? ?? '').trim().isNotEmpty){
            try{await mail.invokeListMethod('test',{'email':email});}on PlatformException catch(_){}
          }
          await inboxSync.refresh();
          await run('list');
          await refreshActivity();
        }finally{if(mounted)setState(()=>retryingAccounts.remove(email));}
      }
      return;
    }
    await showDialog<String>(context:context,builder:(context)=>AlertDialog(
      title:Text(accountLabel(email)),
      scrollable:true,
      content:ValueListenableBuilder<Map<dynamic,dynamic>>(valueListenable:liveActivity,builder:(context,value,_){
        final activity=activityFor(email);
        final sending=activity['sending'] as String? ?? '';
        final checking=activity['checkingInbox']==true;
        final status=activity.isEmpty?'Live activity unavailable':sending.isNotEmpty?sending:checking?'Checking Gmail inbox':(activity['active']==true?'Enabled — idle':'Sending paused');
        final current=activity['currentApplication'] as Map? ?? {};
        final recent=activity['recentApplications'] as List? ?? [];
        final jobs=a['jobs'] as List? ?? [];
        final queued=activity['queued']??jobs.where((j)=>j['status']=='Queued').length;
        final liveError=activity['error'] as String? ?? '';
        final inboxError=inboxSync.snapshot.accountErrors[email.toLowerCase()]??'';
        final displayedError=activity.isEmpty?issue:[if(liveError.isNotEmpty)liveError,if(inboxError.isNotEmpty&&inboxError!=liveError)inboxError].join('\n');
        return Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(email),
          const SizedBox(height:12),
          Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
            if(sending.isNotEmpty||checking)const Padding(padding:EdgeInsets.only(right:8,top:2),child:SizedBox.square(dimension:16,child:CircularProgressIndicator(strokeWidth:2))),
            Expanded(child:Text(status,style:const TextStyle(fontWeight:FontWeight.w600))),
          ]),
          if(sending.isNotEmpty&&checking)const Text('Also checking inbox'),
          if(displayedError.isNotEmpty)Padding(padding:const EdgeInsets.only(top:8),child:SelectableText(displayedError,style:TextStyle(color:Theme.of(context).colorScheme.error))),
          const SizedBox(height:12),
          Text('Queued: $queued'),
          Text("Sent this session: ${activity['sent']??a['sessionSent']??0}"),
          if(current.isNotEmpty)...[
            const SizedBox(height:12),
            const Text('Current application',style:TextStyle(fontWeight:FontWeight.w600)),
            applicationPreview(current,current:true),
          ],
          if(recent.isNotEmpty)...[
            const SizedBox(height:12),
            const Text('Recently sent',style:TextStyle(fontWeight:FontWeight.w600)),
            for(final item in recent.whereType<Map>())applicationPreview(item,current:false),
          ],
        ]);
      }),
      actions:[TextButton(onPressed:()=>Navigator.pop(context),child:const Text('Close'))],
    ));
  }

  Widget accountSummary(dynamic a) {
    final String email=a['email'];
    final active=a['active']==true;
    final color=statusColor(a);
    final status=sendingStatus(a);
    return Row(mainAxisSize:MainAxisSize.min,children:[
      InkWell(onTap:applicationDetails,child:Padding(padding:const EdgeInsets.symmetric(vertical:8),child:Text(accountLabel(email),style:const TextStyle(fontWeight:FontWeight.w600,fontSize:12)))),
      if(retryingAccounts.contains(email)||(status!='Error'&&isWorking(email)&&status!='Sending')) SizedBox(key:ValueKey('summary-status-$email'),width:28,height:40,child:InkWell(onTap:retryingAccounts.contains(email)?null:()=>accountStatusPopup(a),child:Center(child:Semantics(label:'${accountLabel(email)}: $status',child:SizedBox.square(dimension:16,child:CircularProgressIndicator(strokeWidth:2,color:retryingAccounts.contains(email)?color:const Color(0xff47cf89)))))))
      else IconButton(key:ValueKey('summary-status-$email'),tooltip:'${accountLabel(email)}: $status',
        onPressed:()=>accountStatusPopup(a),constraints:const BoxConstraints.tightFor(width:28,height:40),padding:EdgeInsets.zero,
        icon:Icon(status=='Error'?Icons.error_outline:active?Icons.send_outlined:Icons.pause_circle_outline,color:color,size:18)),
      Tooltip(message:'Distinct contacted targets (company name or recipient domain/address)',child:Text('${activityFor(email)['sentTargets']??a['sentTargets']??0}',key:ValueKey('target-count-$email'),style:const TextStyle(fontSize:12,fontWeight:FontWeight.w600))),
      if(status=='Sending'||status=='Enabled · idle'||status=='Paused') IconButton(tooltip:active?'Pause ${accountLabel(email)}':'Resume ${accountLabel(email)}',
        onPressed:busy?null:()=>run('toggle',{'email':email,'active':!active}),
        constraints:const BoxConstraints.tightFor(width:28,height:40),padding:EdgeInsets.zero,
        icon:Icon(active?Icons.pause_circle_outline:Icons.play_circle_outline,size:18,color:mutedColor(context))),
    ]);
  }

  Future<void> crawlerDetails() async {
    final retry=await showDialog<bool>(context:context,builder:(context)=>AlertDialog(
      title:const Text('Indeed Crawler'),
      content:ValueListenableBuilder<Map<dynamic,dynamic>>(valueListenable:liveActivity,builder:(context,value,_){
        final crawler=value['crawler'] as Map?;
        return Text(crawler?['message']?.toString()??'Crawler status unavailable. No active crawler is configured.');
      }),
      actions:[TextButton(onPressed:()=>Navigator.pop(context,true),child:const Text('Retry')),TextButton(onPressed:()=>Navigator.pop(context,false),child:const Text('Close'))],
    ));
    if(retry==true&&mounted){
      setState(()=>crawlerChecking=true);
      try{await refreshActivity();}finally{if(mounted)setState(()=>crawlerChecking=false);}
    }
  }

  Widget crawlerSummary()=>Row(mainAxisSize:MainAxisSize.min,children:[
    InkWell(onTap:crawlerDetails,child:const Padding(padding:EdgeInsets.symmetric(vertical:8),child:Text('Crawler',style:TextStyle(fontWeight:FontWeight.w600,fontSize:12)))),
    if(crawlerChecking||(liveActivity.value['crawler'] as Map?)?['running']==true) const SizedBox(width:28,height:40,child:Center(child:SizedBox.square(dimension:16,child:CircularProgressIndicator(strokeWidth:2))))
    else IconButton(tooltip:'Crawler: Not configured',onPressed:crawlerDetails,constraints:const BoxConstraints.tightFor(width:28,height:40),
      padding:EdgeInsets.zero,icon:Icon(Icons.error_outline,color:Theme.of(context).colorScheme.error,size:18)),
    Tooltip(message:'Companies discovered',child:Text('${(liveActivity.value['crawler'] as Map?)?['foundCompanies']??0}',key:const ValueKey('crawler-target-count'),style:const TextStyle(fontSize:12,fontWeight:FontWeight.w600))),
  ]);

  Widget overviewControls(List linked)=>Padding(
    padding:const EdgeInsets.fromLTRB(16,0,16,8),
    child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      SingleChildScrollView(scrollDirection:Axis.horizontal,child:Row(mainAxisSize:MainAxisSize.min,children:[
        if(linked.isEmpty) TextButton(onPressed:applicationDetails,child:const Text('No connected accounts')),
        for(final a in linked) ...[accountSummary(a),const SizedBox(width:8)],
        crawlerSummary(),
      ])),
      if(error!=null) Align(alignment:Alignment.centerRight,child:IconButton(tooltip:'Gmail connection error',color:Theme.of(context).colorScheme.error,icon:const Icon(Icons.error_outline),onPressed:()=>showDialog<void>(context:context,builder:(context)=>AlertDialog(title:const Text('Gmail connection error'),content:SelectableText(error??''),actions:[TextButton(onPressed:()=>Navigator.pop(context),child:const Text('Close'))])))),
    ]),
  );

  @override
  Widget build(BuildContext context) {
    if (!widget.settings) {
      final linked = accounts.where((a)=>a['oauth']==true).toList();
      if(widget.embedded) return Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[overviewControls(linked),if(widget.calendar!=null)widget.calendar!]);
      return RefreshIndicator(onRefresh:() async {await run('list'); await widget.onRefresh?.call();},child:ListView(physics:const AlwaysScrollableScrollPhysics(),padding:EdgeInsets.zero,children:[
        if(!widget.details) ...[
          overviewControls(linked),
          if(widget.calendar!=null) widget.calendar!,
        ] else ...[
          DashboardSection('Gmail accounts',
            action:TextButton(onPressed:() async {
              await openTool(context,Scaffold(appBar:AppBar(title:const Text('Connected Accounts')),
                body:ListView(padding:const EdgeInsets.all(16),children:const [Applications(settings:true)])));
              if(mounted) await run('list');
            },child:const Text('Connections')),
            child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
              if(error!=null) errorMessage(error!),
              if(linked.isEmpty) const Text('No connected accounts'),
              const Row(children:[
                Expanded(child:Text('Account')),
                SizedBox(width:44,child:Text('Sent',textAlign:TextAlign.center)),
                SizedBox(width:48),
              ]),
              for(final a in linked) ...[
                accountKpis(a),
                if(accountError(a).isNotEmpty) errorMessage('${accountLabel(a['email'])}: ${accountError(a)}'),
              ],
              const SizedBox(height:8),
              Text('Sent counts are for the current sending session. Sending means automation is enabled; only queued applications are sent.',style:TextStyle(color:mutedColor(context),fontSize:12)),
            ]),
          ),
          DashboardSection('Inbox sync',child:ListenableBuilder(listenable:inboxSync,builder:(context,_)=>SyncStatus(sync:inboxSync))),
          if(linked.any((a)=>(a['jobs'] as List).isNotEmpty))
            DashboardSection('Application history',child:Column(children:[
              for(final a in linked.where((a)=>(a['jobs'] as List).isNotEmpty))
                ExpansionTile(title:Text(a['email']),children:[
                  for(final j in a['jobs']) ListTile(title:Text(j['subject']),subtitle:Text("${j['to']}\n${j['status']}"),
                    trailing:j['status']=='Queued'?IconButton(tooltip:'Cancel queued application',icon:const Icon(Icons.close),
                      onPressed:busy?null:()=>run('cancel',{'email':a['email'],'id':j['id']})):null),
                ]),
            ])),
        ],
      ]));
    }
    return Container(
      padding:const EdgeInsets.all(16),
      decoration:BoxDecoration(color:panelColor(context),borderRadius:BorderRadius.circular(16)),
      child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Row(children:[
          const Expanded(child:Text('Gmail Accounts',style:TextStyle(fontSize:17,fontWeight:FontWeight.w600))),
          TextButton(key:const ValueKey('gmail-connect'),onPressed:busy?null:()=>run('google'),child:const Text('Connect')),
        ]),
        if(busy) const LinearProgressIndicator(),
        if(error!=null) errorMessage(error!),
        for(final a in accounts) account(a),
        const Divider(height:28),
        const _OpenAIAccount(),
      ]));
  }
}

class _Connected extends StatelessWidget {
  const _Connected();
  @override
  Widget build(BuildContext context)=>Text('Connected',style:TextStyle(fontWeight:FontWeight.w600,
    color:Theme.of(context).brightness==Brightness.dark?const Color(0xff47cf89):const Color(0xff137442)));
}

class _OpenAIAccount extends StatefulWidget {
  const _OpenAIAccount();
  @override
  State<_OpenAIAccount> createState()=>_OpenAIAccountState();
}

class _OpenAIAccountState extends State<_OpenAIAccount> {
  static const channel=MethodChannel('ops/openai');
  bool connected=false,busy=false;
  String? error;

  @override
  void initState(){
    super.initState();
    update('status');
  }

  Future<void> update(String method,[String? key]) async {
    setState((){busy=true;error=null;});
    try {
      connected=await channel.invokeMethod<bool>(method,key)??false;
    } on PlatformException catch(e) {
      error=e.message;
    } on MissingPluginException {
      error='OpenAI unavailable on this device.';
    } finally {
      if(mounted) setState(()=>busy=false);
    }
  }

  Future<void> change() async {
    var key='';
    final confirmed=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:Text(connected?'Disconnect OpenAI?':'Connect OpenAI'),
      content:connected?null:TextField(autofocus:true,obscureText:true,enableSuggestions:false,autocorrect:false,
        decoration:const InputDecoration(labelText:'OpenAI API key'),onChanged:(v)=>key=v.trim()),
      actions:[
        TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancel')),
        TextButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(connected?'Disconnect':'Connect')),
      ]));
    if(confirmed==true && mounted) await update(connected?'disconnect':'connect',key);
  }

  @override
  Widget build(BuildContext context)=>Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Row(children:[
      const Expanded(child:Text('OpenAI',style:TextStyle(fontSize:17,fontWeight:FontWeight.w600))),
      if(busy) const SizedBox.square(dimension:20,child:CircularProgressIndicator(strokeWidth:2))
      else TextButton(key:const ValueKey('openai-connect'),onPressed:change,child:connected?const _Connected():const Text('Connect')),
    ]),
    if(error!=null) Text(error!,style:TextStyle(color:Theme.of(context).colorScheme.error)),
  ]);
}

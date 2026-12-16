import 'package:flutter/services.dart';
import 'design.dart';
import 'navigation.dart' show selection, Section;
import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'shift_tools.dart';

enum RecordKind { shift, income, obligation }

abstract interface class RecordsStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
}

class DeviceRecordsStore implements RecordsStore {
  static const channel = MethodChannel('ops/progress');
  static const keys = ['ops_records_v1_shift','ops_records_v1_income','ops_records_v1_obligation','ops_availability_v1','ops.results.v1'];
  Future<void>? opening;

  Future<void> initialize() => opening ??= migrate();

  Future<void> migrate() async {
    try {
      final status=await channel.invokeMapMethod<String,dynamic>('status');
      if(status?['initialized']==true) return;
      final old = SharedPreferencesAsync();
      final values = <String,String?>{};
      for(final key in keys) {
        values[key]=await old.getString(key);
      }
      await channel.invokeMethod<void>('init',values);
    } catch (_) {
      opening=null;
      rethrow;
    }
  }

  @override
  Future<String?> read(String key) async {
    await initialize();
    return channel.invokeMethod<String>('read',{'key':key});
  }

  @override
  Future<void> write(String key,String value) async {
    await initialize();
    await channel.invokeMethod<void>('write',{'key':key,'value':value});
  }
}

final recordsStoreProvider = Provider<RecordsStore>((ref) => DeviceRecordsStore());

class RecordsPage extends ConsumerStatefulWidget {
  const RecordsPage({super.key, required this.kind,this.embedded=false,this.workOnly=false,this.logOnly=false,this.includeWorkLog=false});
  final bool embedded,workOnly,logOnly,includeWorkLog;
  final RecordKind kind;
  @override
  ConsumerState<RecordsPage> createState() => _RecordsPageState();
}

class _RecordsPageState extends ConsumerState<RecordsPage> {
  List<Map<String, String>> records = [];
  bool loaded = false;
  bool refreshing=false;
  String? error;
  String? filterDate;
  String tab = 'All';
  static const pages = ['Overview','Work Log'];
  final pager = PageController(keepPage:false);
  int page = 0;

  @override
  void dispose() {
    if(income) inboxSync.removeListener(inboxChanged);
    pager.dispose();
    super.dispose();
  }

  String obligationFilter = 'All';
  bool saving = false;
  bool loadFailed = false;
  String get key => 'ops_records_v1_${widget.kind.name}';
  bool get shift => widget.kind == RecordKind.shift;
  bool get income => widget.kind == RecordKind.income;
  List<String> get types => shift
      ? ['Gig', 'Fixed shift', 'Other']
      : income
          ? ['Salary', 'Gig payment', 'Refund', 'Other']
          : ['Bill', 'Debt', 'Accommodation', 'Registration', 'Legal', 'Compliance', 'Tax', 'Insurance', 'Contract', 'Dispute', 'Claim', 'Correspondence', 'Other'];
  @override
  void initState() {
    super.initState();
    if(income) inboxSync.addListener(inboxChanged);
    load();
  }

  void inboxChanged(){if(mounted)setState((){});}

  Future<void> load() async {
    if(refreshing)return;
    refreshing=true;
    try {
      final raw = await ref.read(recordsStoreProvider).read(key).timeout(const Duration(seconds:10));
      final list = raw == null ? <Map<String, String>>[] : (jsonDecode(raw) as List)
          .map((e) => Map<String, String>.from(e as Map)).toList();
      if (mounted) setState(() { records = list; loaded = true; loadFailed = false; error = null; });
    } catch (_) {
      if (mounted) setState(() { error = 'Unable to load records.'; loaded = true; loadFailed = true; });
    } finally {refreshing=false;if(mounted)setState((){});}
  }

  Future<void> refreshSection() async {
    if(refreshing)return;
    setState(()=>refreshing=true);
    try {
      final raw=await ref.read(recordsStoreProvider).read(key).timeout(const Duration(seconds:10));
      final list=raw==null?<Map<String,String>>[]:(jsonDecode(raw) as List).map((e)=>Map<String,String>.from(e as Map)).toList();
      if(mounted)setState((){records=list;loaded=true;loadFailed=false;error=null;});
      if(income)await inboxSync.refresh();
    }catch(e){if(mounted)setState(()=>error='Unable to refresh records (${e.runtimeType}).');}
    finally{if(mounted)setState(()=>refreshing=false);}
  }

  List<String> get sectionErrors=>[
    ?error,
    if(income && inboxSync.failure!=null)inboxSync.failure!,
    if(income)...inboxSync.snapshot.errors,
  ];

  Future<void> showSectionError() async {
    final retry=await showDialog<bool>(context:context,builder:(context)=>AlertDialog(
      title:Text(income?'Accounts Receivable error':'Accounts Payable error'),
      scrollable:true,content:SelectableText(sectionErrors.join('\n\n')),
      actions:[TextButton(onPressed:()=>Navigator.pop(context,false),child:const Text('Close')),
        TextButton(onPressed:()=>Navigator.pop(context,true),child:const Text('Retry'))],
    ));
    if(retry==true && mounted)await refreshSection();
  }

  Widget sectionRefreshButton(){
    if(!loaded||refreshing||(income&&inboxSync.loading))return const SizedBox(width:48,height:48,child:Center(child:SizedBox.square(dimension:20,child:CircularProgressIndicator(strokeWidth:2))));
    if(sectionErrors.isNotEmpty)return IconButton(tooltip:income?'AR error':'AP error',onPressed:showSectionError,icon:Icon(Icons.error_outline,color:Theme.of(context).colorScheme.error));
    return IconButton(tooltip:income?'Refresh AR':'Refresh AP',onPressed:refreshSection,icon:const Icon(Icons.refresh));
  }

  Future<void> save(List<Map<String, String>> next) async {
    if (saving) return;
    setState(() => saving = true);
    try {
      await ref.read(recordsStoreProvider).write(key, jsonEncode(next));
      if (mounted) setState(() { records = next; error = null; });
    } catch (_) {
      if (mounted) setState(() => error = 'Unable to save records.');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  String today() {
    final n = DateTime.now();
    return '${n.year}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}';
  }

  int? minutes(String s) {
    final m = RegExp(r'^([01]\d|2[0-3]):([0-5]\d)$').firstMatch(s);
    return m == null ? null : int.parse(m[1]!) * 60 + int.parse(m[2]!);
  }

  int duration(Map<String, String> r) {
    final a = minutes(r['start'] ?? '');
    final b = minutes(r['end'] ?? '');
    return a == null || b == null ? 0 : (b - a + 1440) % 1440;
  }

  int paidMinutes(Map<String, String> r) {
    final breaks = int.tryParse(r['breaks'] ?? '') ?? 0;
    return (duration(r) - breaks).clamp(0, 1440).toInt();
  }

  double? money(String? value) => double.tryParse((value ?? '').replaceAll(',', '.'));

  double? earnings(Map<String, String> r) {
    final hourly = money(r['wage']);
    return hourly == null ? money(r['amount']) : paidMinutes(r) / 60 * hourly;
  }

  String dateString(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> chooseDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse(filterDate ?? '') ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (mounted && date != null) {
      setState(() => filterDate = dateString(date));
    }
  }

  Future<void> edit([int? index]) async {
    if (saving) return;
    final old = index == null ? <String, String>{} : records[index];
    final fields = <String, TextEditingController>{
      'name': TextEditingController(text: old['name'] ?? ''),
      'date': TextEditingController(text: old['date'] ?? filterDate ?? today()),
      'start': TextEditingController(text: old['start'] ?? ''),
      'end': TextEditingController(text: old['end'] ?? ''),
      'breaks': TextEditingController(text: old['breaks'] ?? '0'),
      'wage': TextEditingController(text: old['wage'] ?? ''),
      'amount': TextEditingController(text: old['amount'] ?? ''),
      'notes': TextEditingController(text: old['notes'] ?? ''),
    };
    String type = old['type'] ?? (!shift && !income && obligationFilter == 'Legal & Compliance' ? 'Legal' : types.first);
    final statuses = shift ? ['Planned', 'Confirmed', 'Completed', 'Cancelled'] : ['Open', 'Pending', 'Done'];
    String status = old['status'] ?? statuses.first;
    const payments = ['Unpaid', 'Partially paid', 'Paid'];
    String payment = old['payment'] ?? 'Unpaid';
    const priorities = ['Low', 'Normal', 'High', 'Urgent'];
    String priority = old['priority'] ?? 'Normal';
    final form = GlobalKey<FormState>();
    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (context) => StatefulBuilder(builder: (context, update) => EditorPage(
        title: Text("${index == null ? 'New' : 'Edit'} ${shift ? 'shift' : income ? 'receivable' : 'payable'}"),
        content: SizedBox(width: double.infinity, child: SingleChildScrollView(child: Form(
          key: form,
          child: Column(spacing:18,crossAxisAlignment:CrossAxisAlignment.stretch,mainAxisSize: MainAxisSize.min, children: [
            const Caption('Details'),
            TextFormField(controller: fields['name'], decoration: InputDecoration(labelText: shift ? 'Company / employer' : 'Name / counterparty'), validator: (v) => v == null || v.trim().isEmpty ? 'Required' : null),
            DropdownButtonFormField<String>(initialValue: type, decoration: const InputDecoration(labelText: 'Type'), items: types.map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(), onChanged: (v) => update(() => type = v!)),
            TextFormField(controller: fields['date'], readOnly:true,onTap:() async {
              final day=await showDatePicker(context:context,initialDate:DateTime.tryParse(fields['date']!.text)??DateTime.now(),firstDate:DateTime(1),lastDate:DateTime(9999,12,31));
              if(day!=null && context.mounted) fields['date']!.text=dateString(day);
            },decoration: InputDecoration(suffixIcon:const Icon(Icons.calendar_today_outlined,size:18),labelText: shift ? 'Shift date' : 'Due date'), validator: (v) {
              final s = v ?? '';
              final d = DateTime.tryParse(s);
              return RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(s) && d != null && d.toIso8601String().startsWith(s) ? null : 'Use a valid YYYY-MM-DD date';
            }),
            if (shift) ...[
              Row(spacing:12,children:[for(final k in ['start','end']) Expanded(child:TextFormField(
                controller:fields[k],readOnly:true,onTap:() async {
                  final n=minutes(fields[k]!.text)??(k=='start'?540:1020);
                  final t=await showTimePicker(context:context,initialTime:TimeOfDay(hour:n~/60,minute:n%60));
                  if(t!=null && context.mounted) fields[k]!.text="${t.hour.toString().padLeft(2,'0')}:${t.minute.toString().padLeft(2,'0')}";
                },decoration:InputDecoration(labelText:k=='start'?'Start':'End',hintText:'00:00',suffixIcon:const Icon(Icons.schedule,size:18)),
                validator:(v)=>minutes(v??'')==null?'Select time':null))]),
              TextFormField(controller: fields['breaks'], decoration: const InputDecoration(labelText: 'Unpaid break (minutes)'), keyboardType: TextInputType.number, validator: (v) {
                final b = int.tryParse(v ?? '');
                final a = minutes(fields['start']!.text);
                final z = minutes(fields['end']!.text);
                if (b == null || b < 0 || (a != null && z != null && b > (z - a + 1440) % 1440)) {
                  return 'Enter a break within the shift';
                }
                return null;
              }),
              const Caption('Compensation'),
              TextFormField(controller: fields['wage'], decoration: const InputDecoration(labelText: 'Hourly gross wage (€)', helperText: 'Leave blank for a fixed payment'), keyboardType: const TextInputType.numberWithOptions(decimal: true), validator: (v) {
                if (v == null || v.trim().isEmpty) return null;
                final n = money(v);
                return n == null || !n.isFinite || n < 0 ? 'Enter a valid wage' : null;
              }),
              DropdownButtonFormField<String>(initialValue: payment, decoration: const InputDecoration(labelText: 'Payment status'), items: payments.map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(), onChanged: (v) => update(() => payment = v!)),
            ],
            TextFormField(controller: fields['amount'], decoration: InputDecoration(labelText: shift ? 'Fixed gross pay (€)' : 'Amount in EUR (optional)'), keyboardType: const TextInputType.numberWithOptions(decimal: true), validator: (v) {
              if (v == null || v.trim().isEmpty) return null;
              final n = double.tryParse(v.replaceAll(',', '.'));
              return n == null || !n.isFinite || n < 0 ? 'Enter a valid amount' : null;
            }),
            const Caption('Tracking'),
            DropdownButtonFormField<String>(initialValue: status, decoration: const InputDecoration(labelText: 'Status'), items: statuses.map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(), onChanged: (v) => update(() => status = v!)),
            DropdownButtonFormField<String>(initialValue: priority, decoration: const InputDecoration(labelText: 'Urgency'), items: priorities.map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(), onChanged: (v) => update(() => priority = v!)),
            TextFormField(controller: fields['notes'], decoration: const InputDecoration(labelText: 'Notes / reference'), maxLines: 3),
          ]),
        ))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          TextButton(onPressed: () {
            if (form.currentState!.validate()) {
              Navigator.pop(context, {
                for (final e in fields.entries) e.key: e.value.text.trim(),
                'type': type, 'status': status, 'priority': priority, if (shift) 'payment': payment,
              });
            }
          }, child: const Text('Save')),
        ],
      )),
    );
    for (final c in fields.values) { c.dispose(); }
    if (!mounted || result == null) return;
    final next = List<Map<String, String>>.of(records);
    if (index == null) { next.add(result); } else { next[index] = result; }
    await save(next);
  }

  Future<void> remove(int index) async {
    if (saving) return;
    final ok = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: const Text('Delete record?'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
      ],
    ));
    if (ok == true && mounted) await save(List<Map<String, String>>.of(records)..removeAt(index));
  }

  @override
  Widget build(BuildContext context) {
    const legalTypes = ['Legal', 'Compliance', 'Tax', 'Insurance', 'Contract', 'Dispute', 'Claim', 'Correspondence', 'Registration'];
    final visible = records.asMap().entries.where((e) => (!income || tab=='All' || (tab=='Received' ? e.value['status']=='Done' : e.value['status']!='Done')) && (!shift || filterDate == null || e.value['date'] == filterDate) && (shift || income || obligationFilter == 'All' || (obligationFilter == 'Legal & Compliance' ? legalTypes.contains(e.value['type']) : !legalTypes.contains(e.value['type'])))).toList()
      ..sort((a, b) => (b.value['date'] ?? '').compareTo(a.value['date'] ?? ''));
    final completed = visible.map((e) => e.value).where((r) => r['status'] == 'Completed');
    final total = completed.fold<int>(0, (n, r) => n + paidMinutes(r));
    final gross = completed.fold<double>(0, (n, r) => n + (earnings(r) ?? 0));
    final unpaid = completed.where((r) => (r['payment'] ?? 'Unpaid') != 'Paid').length;
    final scroll = CustomScrollView(shrinkWrap:widget.embedded,primary:false,physics:widget.embedded?const NeverScrollableScrollPhysics():const AlwaysScrollableScrollPhysics(),slivers:[
      if(income && tab!='Received') const SliverToBoxAdapter(child:ReceivableInbox()),
        if(shift) SliverToBoxAdapter(child:
          DashboardSection('Work Log',
            action:Row(mainAxisSize:MainAxisSize.min,children:[
              TextButton.icon(onPressed:chooseDate,icon:const Icon(Icons.calendar_today_outlined,size:15),label:Text(filterDate??'All dates')),
              if(filterDate!=null) IconButton(onPressed:()=>setState(()=>filterDate=null),icon:const Icon(Icons.clear,size:16))]),
            child:Row(spacing:10,children:[Metric('Paid hours',(total/60).toStringAsFixed(2)),Metric('Gross pay','€${gross.toStringAsFixed(2)}'),Metric('Payment due','$unpaid')])),
        ),
      if(loaded && !loadFailed && visible.isNotEmpty) SliverToBoxAdapter(child:Padding(padding:const EdgeInsets.symmetric(horizontal:16,vertical:8),child:OutlinedButton(onPressed:saving?null:()=>edit(),child:Text(shift?'Add shift':income?'Add receivable':'Add payable')))),
      if (shift && error != null) SliverToBoxAdapter(child:Padding(padding: const EdgeInsets.all(16), child: Text(error!))),
      if (loadFailed) SliverToBoxAdapter(child: Center(child: TextButton(onPressed: load, child: const Text('Retry loading records'))))
      else if (!loaded) SliverToBoxAdapter(child:shift?const Center(child:CircularProgressIndicator()):const SizedBox.shrink())
      else if (visible.isEmpty) SliverToBoxAdapter(child:Padding(padding:EdgeInsets.symmetric(vertical:shift?12:64),child:Center(child:Column(mainAxisSize:MainAxisSize.min,children:[
        Icon(shift?Icons.event_available_outlined:Icons.receipt_long_outlined,size:36,color:mutedColor(context)),
        const SizedBox(height:14),
        Text(shift?'No shifts scheduled':income?'No receivables':'No payables',style:const TextStyle(fontSize:17,fontWeight:FontWeight.w600)),
        const SizedBox(height:6),
        Text(records.isEmpty?'Add your first entry to get started.':'No entries match this filter.',style:TextStyle(color:mutedColor(context),fontSize:13)),
        const SizedBox(height:16),
        OutlinedButton(onPressed:saving?null:()=>edit(),child:Text(shift?'Add shift':income?'Add receivable':'Add payable')),
      ]))))
      else SliverList.builder(itemCount: visible.length, itemBuilder: (context, i) {
        final index = visible[i].key;
        final r = visible[i].value;
        return Card(color:panelColor(context),margin:const EdgeInsets.fromLTRB(16,10,16,0),child:ListTile(
          title: Text(r['name'] ?? ''),
          subtitle: Text([r['type'], r['date'], if (shift) "${r['start']}–${r['end']} · ${(paidMinutes(r) / 60).toStringAsFixed(2)} paid h", if (shift && earnings(r) != null) '€${earnings(r)!.toStringAsFixed(2)} gross', if (shift) r['payment'] ?? 'Unpaid', if (!shift && (r['amount'] ?? '').isNotEmpty) "€${r['amount']}", r['status'], if (r['priority'] != null && r['priority'] != 'Normal') r['priority']].whereType<String>().join(' · ')),
          onTap: saving ? null : () => edit(index),
          trailing: IconButton(tooltip: 'Delete', icon: const Icon(Icons.delete_outline), onPressed: saving ? null : () => remove(index)),
        ));
      }),
      const SliverToBoxAdapter(child:SizedBox(height:20)),
    ]);
    final log=widget.embedded?scroll:RefreshIndicator(onRefresh:() async {await load(); if(income) await inboxSync.refresh();},child:scroll);
    if(widget.logOnly)return log;
    if(widget.workOnly){return Applications(embedded:true,
      onProfile:()=>ref.read(selection.notifier).select(Section.profile),
      calendar:loaded&&!loadFailed?Results(shifts:records,store:ref.read(recordsStoreProvider)):Text(error??'Loading schedule…'));}
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if(widget.embedded && shift) ...[
        Padding(padding:const EdgeInsets.all(16),child:Text('Work',style:Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight:FontWeight.w600,letterSpacing:-0.8,fontSize:23))),
        Applications(embedded:true,onProfile:()=>ref.read(selection.notifier).select(Section.profile),calendar:loaded&&!loadFailed?Results(shifts:records,store:ref.read(recordsStoreProvider)):Text(error??'Loading schedule…')),
        const SizedBox(height:12),
      ] else Padding(padding: const EdgeInsets.all(16), child: Row(children: [
        Expanded(child: Text(shift ? 'Shifts' : income ? 'Accounts Receivable' : 'Accounts Payable', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight:FontWeight.w600,letterSpacing:-0.8,fontSize:23))),
        
        if(!shift) sectionRefreshButton(),
      ])),
      if (shift && !widget.embedded) SectionTabs(pages,pages[page],(name){
        final index = pages.indexOf(name);
        if ((page-index).abs()>1) {
          pager.jumpToPage(index);
        } else {
          pager.animateToPage(index,duration:const Duration(milliseconds:250),curve:Curves.easeOutCubic);
        }
      }) else if(!shift && !widget.embedded) SectionTabs(
        income ? const ['All','Outstanding','Received'] : const ['All','Payments','Legal & Compliance'],
        income ? tab : obligationFilter,(value)=>setState((){
          if(income){tab=value;}else{obligationFilter=value;}
        })),
      if(widget.includeWorkLog) const RecordsPage(kind:RecordKind.shift,embedded:true,logOnly:true),
      if(widget.embedded) log else Expanded(child:shift ? PageView(
        controller:pager,
        onPageChanged:(index)=>setState(()=>page=index),
        children:[
          Applications(
            onProfile:()=>ref.read(selection.notifier).select(Section.profile),
            onRefresh:() async {await load(); await inboxSync.refresh();},
            calendar:loaded&&!loadFailed?Results(shifts:records,store:ref.read(recordsStoreProvider)):Center(child:Text(error??'Loading results…')),
          ),
          log,
        ],
      ) : log),
    ]);
  }
}


class MoneyPage extends StatefulWidget {
  const MoneyPage({super.key,this.embedded=false});
  final bool embedded;
  @override
  State<MoneyPage> createState()=>_MoneyPageState();
}
class _MoneyPageState extends State<MoneyPage> {
  final receivable=GlobalKey<_RecordsPageState>();
  final payable=GlobalKey<_RecordsPageState>();
  final workLog=GlobalKey<_RecordsPageState>();
  final bank=GlobalKey();
  @override
  Widget build(BuildContext context){
    final content=Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
      if(!widget.embedded)Padding(padding:const EdgeInsets.fromLTRB(16,16,16,8),child:Text('Accounting',style:Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight:FontWeight.w600))),
      Padding(padding:const EdgeInsets.symmetric(horizontal:12,vertical:2),child:Row(children:[
        for(final entry in <String,GlobalKey>{'Work Log':workLog,'AR':receivable,'Bank':bank,'AP':payable}.entries)
          Expanded(child:TextButton(style:TextButton.styleFrom(padding:EdgeInsets.zero,minimumSize:const Size(0,34),textStyle:const TextStyle(fontSize:12)),onPressed:(){final target=entry.value.currentContext;if(target!=null)Scrollable.ensureVisible(target,duration:const Duration(milliseconds:250),curve:Curves.easeOutCubic);},child:Text(entry.key))),
      ])),
      RecordsPage(key:workLog,kind:RecordKind.shift,embedded:true,logOnly:true),
      const Divider(indent:16,endIndent:16),
      RecordsPage(key:receivable,kind:RecordKind.income,embedded:true),
      const Divider(indent:16,endIndent:16),
      KeyedSubtree(key:bank,child:DashboardSection('Bank Accounts',child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[
        Row(children:[
          Expanded(child:Text('Account',style:TextStyle(color:mutedColor(context),fontSize:12))),
          SizedBox(width:90,child:Text('Balance',textAlign:TextAlign.end,style:TextStyle(color:mutedColor(context),fontSize:12))),
          SizedBox(width:64,child:Text('Status',textAlign:TextAlign.end,style:TextStyle(color:mutedColor(context),fontSize:12))),
        ]),
        const SizedBox(height:12),
        const Row(children:[
          Expanded(child:Text('No bank accounts connected',style:TextStyle(fontSize:13))),
          SizedBox(width:90,child:Text('—',textAlign:TextAlign.end)),
          SizedBox(width:64,child:Text('—',textAlign:TextAlign.end)),
        ]),
        const SizedBox(height:12),
        Text('Coming soon',style:TextStyle(color:mutedColor(context),fontSize:12)),
      ]))),
      const Divider(indent:16,endIndent:16),
      RecordsPage(key:payable,kind:RecordKind.obligation,embedded:true),
    ]);
    if(widget.embedded)return content;
    return RefreshIndicator(onRefresh:() async {
      await Future.wait([if(receivable.currentState!=null)receivable.currentState!.load(),if(payable.currentState!=null)payable.currentState!.load(),inboxSync.refresh()]);
    },child:SingleChildScrollView(physics:const AlwaysScrollableScrollPhysics(),child:content));
  }
}

class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});
  @override
  ConsumerState<HomePage> createState()=>_HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  static const tabs=['Work','Accounting'];
  String selected=tabs.first;
  @override
  Widget build(BuildContext context)=>Column(
    crossAxisAlignment:CrossAxisAlignment.stretch,
    children:[
      Padding(padding:const EdgeInsets.fromLTRB(16,8,8,4),child:Row(children:[
        Expanded(child:Text('Home',style:Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight:FontWeight.w600,fontSize:23,letterSpacing:-.8))),
        IconButton(key:const ValueKey('nav-profile'),tooltip:'Settings',onPressed:()=>ref.read(selection.notifier).select(Section.profile),icon:const Icon(Icons.settings_outlined)),
      ])),
      SectionTabs(tabs,selected,(value)=>setState(()=>selected=value)),
      Expanded(child:SingleChildScrollView(
        key:ValueKey(selected),
        physics:const AlwaysScrollableScrollPhysics(),
        child:selected=='Work'
          ?const RecordsPage(kind:RecordKind.shift,embedded:true,workOnly:true)
          :const MoneyPage(embedded:true),
      )),
    ],
  );
}

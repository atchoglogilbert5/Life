import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum RecordKind { shift, income, obligation }

class RecordsPage extends StatefulWidget {
  const RecordsPage({super.key, required this.kind});
  final RecordKind kind;
  @override
  State<RecordsPage> createState() => _RecordsPageState();
}

class _RecordsPageState extends State<RecordsPage> {
  final store = SharedPreferencesAsync();
  List<Map<String, String>> records = [];
  bool loaded = false;
  String? error;
  String get key => 'ops_records_v1_${widget.kind.name}';
  bool get shift => widget.kind == RecordKind.shift;
  bool get income => widget.kind == RecordKind.income;
  List<String> get types => shift
      ? ['Gig', 'Fixed shift', 'Other']
      : income
          ? ['Salary', 'Gig payment', 'Refund', 'Other']
          : ['Bill', 'Debt', 'Accommodation', 'Registration', 'Legal', 'Compliance', 'Tax', 'Insurance', 'Other'];
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final raw = await store.getString(key);
      final list = raw == null ? <Map<String, String>>[] : (jsonDecode(raw) as List)
          .map((e) => Map<String, String>.from(e as Map)).toList();
      if (mounted) setState(() { records = list; loaded = true; });
    } catch (_) {
      if (mounted) setState(() { error = 'Unable to load records.'; loaded = true; });
    }
  }

  Future<void> save(List<Map<String, String>> next) async {
    try {
      await store.setString(key, jsonEncode(next));
      if (mounted) setState(() { records = next; error = null; });
    } catch (_) {
      if (mounted) setState(() => error = 'Unable to save records.');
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

  Future<void> edit([int? index]) async {
    final old = index == null ? <String, String>{} : records[index];
    final fields = <String, TextEditingController>{
      'name': TextEditingController(text: old['name'] ?? ''),
      'date': TextEditingController(text: old['date'] ?? today()),
      'start': TextEditingController(text: old['start'] ?? ''),
      'end': TextEditingController(text: old['end'] ?? ''),
      'amount': TextEditingController(text: old['amount'] ?? ''),
      'notes': TextEditingController(text: old['notes'] ?? ''),
    };
    String type = old['type'] ?? types.first;
    final statuses = shift ? ['Planned', 'Completed', 'Cancelled'] : ['Open', 'Pending', 'Done'];
    String status = old['status'] ?? statuses.first;
    final form = GlobalKey<FormState>();
    final result = await showDialog<Map<String, String>>(
      context: context,
      builder: (context) => StatefulBuilder(builder: (context, update) => AlertDialog(
        title: Text(index == null ? 'New record' : 'Edit record'),
        content: SizedBox(width: 440, child: SingleChildScrollView(child: Form(
          key: form,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(controller: fields['name'], decoration: InputDecoration(labelText: shift ? 'Company / employer' : 'Name / counterparty'), validator: (v) => v == null || v.trim().isEmpty ? 'Required' : null),
            DropdownButtonFormField<String>(initialValue: type, decoration: const InputDecoration(labelText: 'Type'), items: types.map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(), onChanged: (v) => update(() => type = v!)),
            TextFormField(controller: fields['date'], decoration: InputDecoration(labelText: shift ? 'Date (YYYY-MM-DD)' : 'Due date (YYYY-MM-DD)'), validator: (v) {
              final s = v ?? '';
              final d = DateTime.tryParse(s);
              return RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(s) && d != null && d.toIso8601String().startsWith(s) ? null : 'Use a valid YYYY-MM-DD date';
            }),
            if (shift) ...[
              for (final k in ['start', 'end']) TextFormField(controller: fields[k], decoration: InputDecoration(labelText: '${k == 'start' ? 'Start' : 'End'} (HH:MM)'), validator: (v) => minutes(v ?? '') == null ? 'Use HH:MM' : null),
            ],
            TextFormField(controller: fields['amount'], decoration: const InputDecoration(labelText: 'Amount in EUR (optional)'), keyboardType: const TextInputType.numberWithOptions(decimal: true), validator: (v) {
              if (v == null || v.trim().isEmpty) return null;
              final n = double.tryParse(v.replaceAll(',', '.'));
              return n == null || !n.isFinite || n < 0 ? 'Enter a valid amount' : null;
            }),
            DropdownButtonFormField<String>(initialValue: status, decoration: const InputDecoration(labelText: 'Status'), items: statuses.map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(), onChanged: (v) => update(() => status = v!)),
            TextFormField(controller: fields['notes'], decoration: const InputDecoration(labelText: 'Notes / reference'), maxLines: 3),
          ]),
        ))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          TextButton(onPressed: () {
            if (form.currentState!.validate()) {
              Navigator.pop(context, {
                for (final e in fields.entries) e.key: e.value.text.trim(),
                'type': type, 'status': status,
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
    final total = records.where((r) => r['status'] == 'Completed').fold<int>(0, (n, r) => n + duration(r));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsets.all(16), child: Row(children: [
        Expanded(child: Text(shift ? 'Shifts' : income ? 'AR' : 'AP', style: Theme.of(context).textTheme.headlineSmall)),
        IconButton(tooltip: 'Add record', onPressed: loaded && error == null ? () => edit() : null, icon: const Icon(Icons.add)),
      ])),
      if (shift) Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Text('Completed hours: ${(total / 60).toStringAsFixed(2)}')),
      if (!shift && !income) const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Text('Payments · Legal & compliance · Accommodation · Registration')),
      if (error != null) Padding(padding: const EdgeInsets.all(16), child: Text(error!)),
      if (!loaded) const Expanded(child: Center(child: CircularProgressIndicator()))
      else if (records.isEmpty) const Expanded(child: Center(child: Text('No records yet.')))
      else Expanded(child: ListView.builder(itemCount: records.length, itemBuilder: (context, i) {
        final r = records[i];
        return ListTile(
          title: Text(r['name'] ?? ''),
          subtitle: Text([r['type'], r['date'], if (shift) "${r['start']}–${r['end']} · ${(duration(r) / 60).toStringAsFixed(2)} h", if ((r['amount'] ?? '').isNotEmpty) "€${r['amount']}", r['status']].whereType<String>().join(' · ')),
          onTap: () => edit(i),
          trailing: IconButton(tooltip: 'Delete', icon: const Icon(Icons.delete_outline), onPressed: () => remove(i)),
        );
      })),
    ]);
  }
}

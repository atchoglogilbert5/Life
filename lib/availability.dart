import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'records.dart';

class AvailabilityPage extends ConsumerStatefulWidget {
  const AvailabilityPage({super.key});
  @override
  ConsumerState<AvailabilityPage> createState() => _AvailabilityPageState();
}

class _AvailabilityPageState extends ConsumerState<AvailabilityPage> {
  static const storageKey = 'ops_availability_v1';
  static const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  List<Map<String, dynamic>> entries = [];
  bool loaded = false;
  bool saving = false;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final raw = await ref.read(recordsStoreProvider).read(storageKey);
      final result = raw == null ? <Map<String, dynamic>>[] :
        (jsonDecode(raw) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      if (mounted) setState(() { entries = result; loaded = true; error = null; });
    } catch (_) {
      if (mounted) setState(() => error = 'Unable to load availability.');
    }
  }

  Future<void> save(List<Map<String, dynamic>> next) async {
    if (saving) return;
    setState(() => saving = true);
    try {
      await ref.read(recordsStoreProvider).write(storageKey, jsonEncode(next));
      if (mounted) setState(() { entries = next; error = null; });
    } catch (_) {
      if (mounted) setState(() => error = 'Unable to save availability.');
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  String date(DateTime d) => d.toIso8601String().substring(0, 10);
  String time(TimeOfDay t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> edit([int? index]) async {
    final old = index == null ? null : entries[index];
    final now = DateTime.now();
    var range = DateTimeRange(start: DateTime.tryParse(old?['from'] ?? '') ?? now, end: DateTime.tryParse(old?['to'] ?? '') ?? now);
    TimeOfDay parse(String? s, int fallback) {
      final parts = s?.split(':');
      return parts?.length == 2 ? TimeOfDay(hour: int.parse(parts![0]), minute: int.parse(parts[1])) : TimeOfDay(hour: fallback, minute: 0);
    }
    var start = parse(old?['start'], 9);
    var end = parse(old?['end'], 17);
    final days = Set<String>.from(old?['days'] ?? weekdays);
    var kind = old?['kind'] as String? ?? 'Free';
    var urgency = old?['urgency'] as String? ?? 'Normal';
    final label = TextEditingController(text: old?['label'] ?? '');
    final result = await showDialog<Map<String, dynamic>>(context: context, builder: (context) => StatefulBuilder(builder: (context, update) => AlertDialog(
      title: Text(index == null ? 'New availability' : 'Edit availability'),
      content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(controller: label, decoration: const InputDecoration(labelText: 'Name / reason (optional)')),
        DropdownButtonFormField<String>(initialValue: kind, decoration: const InputDecoration(labelText: 'Type'), items: const ['Free', 'Blocked'].map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(), onChanged: (v) => update(() => kind = v!)),
        TextButton(onPressed: () async {
          final chosen = await showDateRangePicker(context: context, firstDate: DateTime(2000), lastDate: DateTime(2100), initialDateRange: range);
          if (chosen != null && context.mounted) update(() => range = chosen);
        }, child: Text('${date(range.start)} – ${date(range.end)}')),
        const Text('Repeat on days'),
        Wrap(spacing: 4, children: [for (final day in weekdays) FilterChip(label: Text(day), selected: days.contains(day), onSelected: (selected) => update(() { if (selected) { days.add(day); } else { days.remove(day); } }))]),
        TextButton(onPressed: () async {
          final chosen = await showTimePicker(context: context, initialTime: start);
          if (chosen != null && context.mounted) update(() => start = chosen);
        }, child: Text('Start: ${time(start)}')),
        TextButton(onPressed: () async {
          final chosen = await showTimePicker(context: context, initialTime: end);
          if (chosen != null && context.mounted) update(() => end = chosen);
        }, child: Text('End: ${time(end)}')),
        DropdownButtonFormField<String>(initialValue: urgency, decoration: const InputDecoration(labelText: 'Urgency'), items: const ['Low', 'Normal', 'High', 'Urgent'].map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(), onChanged: (v) => update(() => urgency = v!)),
      ])),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        TextButton(onPressed: days.isEmpty || time(start) == time(end) ? null : () => Navigator.pop(context, <String, dynamic>{
          'label': label.text.trim(), 'kind': kind, 'from': date(range.start), 'to': date(range.end),
          'days': weekdays.where(days.contains).toList(), 'start': time(start), 'end': time(end), 'urgency': urgency,
        }), child: const Text('Save')),
      ],
    )));
    label.dispose();
    if (!mounted || result == null) return;
    final next = List<Map<String, dynamic>>.of(entries);
    if (index == null) { next.add(result); } else { next[index] = result; }
    await save(next);
  }

  Future<void> remove(int index) async {
    final confirmed = await showDialog<bool>(context: context, builder: (context) => AlertDialog(title: const Text('Delete availability?'), actions: [
      TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
      TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
    ]));
    if (mounted && confirmed == true) {
      await save(List<Map<String, dynamic>>.of(entries)..removeAt(index));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white, title: const Text('Availability & blockers')),
    body: SafeArea(child: Column(children: [
      if (error != null) Padding(padding: const EdgeInsets.all(16), child: Text(error!)),
      if (!loaded) Expanded(child: Center(child: error == null ? const CircularProgressIndicator() : TextButton(onPressed: load, child: const Text('Retry'))))
      else ...[
        TextButton(onPressed: saving ? null : () => edit(), child: const Text('Add date range')),
        if (entries.isEmpty) const Expanded(child: Center(child: Text('No availability or blockers set.')))
        else Expanded(child: ListView.builder(itemCount: entries.length, itemBuilder: (context, i) {
          final e = entries[i];
          return ListTile(
            title: Text([e['kind'], e['label']].where((s) => s != null && s.toString().isNotEmpty).join(' · ')),
            subtitle: Text("${e['from']} – ${e['to']}\n${(e['days'] as List).join(', ')} · ${e['start']}–${e['end']} · ${e['urgency']}"),
            onTap: saving ? null : () => edit(i),
            trailing: IconButton(onPressed: saving ? null : () => remove(i), icon: const Icon(Icons.delete_outline), tooltip: 'Delete'),
          );
        })),
      ],
    ])),
  );
}

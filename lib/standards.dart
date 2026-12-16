import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'design.dart';

const _channel = MethodChannel('ops/standards');

class StandardsPage extends StatelessWidget {
  const StandardsPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Standards')),
    body: ListView(
      children: [
        ListTile(
          leading: const Icon(Icons.mail_outline),
          title: const Text('Email'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => const _EmailPage()),
          ),
        ),
      ],
    ),
  );
}

class _EmailPage extends StatefulWidget {
  const _EmailPage();
  @override
  State<_EmailPage> createState() => _EmailPageState();
}

class _EmailPageState extends State<_EmailPage> {
  final title = TextEditingController(), body = TextEditingController();
  bool ready = false, saving = false;
  String? error;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final data = await _channel.invokeMapMethod<String, String>('read');
      if (!mounted) return;
      title.text = data!['title']!;
      body.text = data['body']!;
      setState(() => ready = true);
    } catch (_) {
      if (mounted) setState(() => error = 'Could not load the standard email.');
    }
  }

  @override
  void dispose() {
    title.dispose();
    body.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (title.text.trim().isEmpty || body.text.trim().isEmpty) {
      setState(() => error = 'Enter a title and body.');
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await _channel.invokeMethod('save', {
        'title': title.text.trim(),
        'body': body.text.trim(),
      });
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() {
          saving = false;
          error = 'Could not save your email.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Email'),
      actions: [
        TextButton(
          onPressed: ready && !saving ? save : null,
          child: const Text('Save'),
        ),
      ],
    ),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (!ready && error == null) const LinearProgressIndicator(),
          if (error != null)
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (ready) ...[
            TextField(
              controller: title,
              enabled: !saving,
              decoration: const InputDecoration(labelText: 'Title'),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: body,
              enabled: !saving,
              minLines: 10,
              maxLines: null,
              decoration: const InputDecoration(
                labelText: 'Body',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Ops fills in {company}, {role} and {name} for each new application.',
            ),
          ],
        ],
      ),
    ),
  );
}

class LocalJobs extends StatefulWidget {
  const LocalJobs({super.key});
  @override
  State<LocalJobs> createState() => _LocalJobsState();
}

class _LocalJobsState extends State<LocalJobs> {
  List rows = [];
  bool offline = false;
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final data = await _channel.invokeMapMethod<String, dynamic>('jobs');
      if (mounted && data != null) {
        setState(() {
          rows = jsonDecode(data['rows']);
          offline = data['offline'] == true;
        });
      }
    } catch (_) {
      if (mounted) setState(() => offline = true);
    }
  }

  Future<void> open(dynamic row) async {
    try {
      await _channel.invokeMethod('open', row['ref']);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: SelectableText(row['source'])));
      }
    }
  }

  @override
  Widget build(BuildContext context) => DashboardSection(
    'Dortmund · 30 km',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextButton.icon(
          onPressed: () => open(const {'ref':'instaff','source':'https://www.instaff.jobs/kurzfristige-mini-jobs/dortmund'}),
          icon:const Icon(Icons.open_in_new,size:16),
          label:const Text('InStaff · Upcoming shifts'),
        ),
        if (offline)
          const Text('Job feed unavailable. Ops will retry automatically.'),
        if (!offline && rows.isEmpty)
          const Text('No matching jobs yet. Ops checks every six hours.'),
        for (final row in rows)
          TextButton(
            onPressed: () => open(row),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(row['company']),
                      Text(
                        "${row['role']} · ${row['city']}",
                        style: TextStyle(
                          color: mutedColor(context),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.open_in_new, size: 16),
              ],
            ),
          ),
      ],
    ),
  );
}

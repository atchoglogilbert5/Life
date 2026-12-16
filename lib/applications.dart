import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'design.dart';

List sentJobs(dynamic account) =>
    (account['jobs'] as List).where((j) => j['status'] == 'Sent').toList()
      ..sort(
        (a, b) =>
            (b['sentAt'] as int? ?? 0).compareTo(a['sentAt'] as int? ?? 0),
      );

class SentApplications extends StatelessWidget {
  const SentApplications({super.key, required this.account});
  final dynamic account;
  @override
  Widget build(BuildContext context) {
    final jobs = sentJobs(account);
    return Scaffold(
      appBar: AppBar(title: Text('Sent applications (${jobs.length})')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SelectableText(
              account['email'],
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            if (jobs.isEmpty) const Text('No applications sent yet.'),
            for (final job in jobs)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  (job['company'] ?? '').toString().trim().isEmpty
                      ? job['to']
                      : job['company'],
                ),
                subtitle: Text("${job['to']}\n${job['subject']}"),
                isThreeLine: true,
                trailing: (job['sentAt'] ?? 0) > 0
                    ? Text(
                        MaterialLocalizations.of(context).formatShortDate(
                          DateTime.fromMillisecondsSinceEpoch(job['sentAt']),
                        ),
                      )
                    : null,
              ),
          ],
        ),
      ),
    );
  }
}

Future<bool> reviewApplication(
  BuildContext context,
  List accounts, {

  String? sender,
}) async {
  final form = GlobalKey<FormState>();
  var from = sender ?? accounts.first['email'] as String;
  String signature() =>
      accounts.firstWhere((a) => a['email'] == from)['fullName'] ?? '';
  final values = <String, String>{};
  var version = 0;
  var generating = false;
  final variants = [
    'direct and concise',
    'warm and conversational',
    'formal and focused',
    'enthusiastic and practical',
  ]..shuffle();
  String previousDraft = '';
  var saving = false;
  String? error;
  final sent = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, refresh) {
        final active =
            accounts.firstWhere((a) => a['email'] == from)['active'] == true;
        final previous = accounts.any(
          (a) => (a['jobs'] as List).any(
            (j) =>
                j['to'].toString().toLowerCase() == values['to']?.toLowerCase(),
          ),
        );
        return PopScope(
          canPop: !saving,
          child: EditorPage(
            title: const Text('New application'),
            content: SingleChildScrollView(
              child: Form(
                key: form,
                child: Column(
                  spacing: 14,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: from,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'From'),
                      items: [
                        for (final a in accounts)
                          DropdownMenuItem<String>(
                            value: a['email'],
                            child: Text(
                              a['email'],
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: saving || generating
                          ? null
                          : (v) => refresh(() => from = v!),
                    ),
                    for (final f in const {
                      'company': 'Company',
                      'to': 'Recipient email',
                      'role': 'Role and details',
                    }.entries)
                      TextFormField(
                        enabled: !saving && !generating,
                        decoration: InputDecoration(labelText: f.value),
                        keyboardType: f.key == 'to'
                            ? TextInputType.emailAddress
                            : TextInputType.text,
                        maxLines: f.key == 'role' ? 3 : 1,
                        validator: (v) =>
                            f.key != 'role' && (v ?? '').trim().isEmpty
                            ? 'Required'
                            : null,
                        onChanged: (v) {
                          values[f.key] = v.trim();
                          if (f.key == 'to') refresh(() {});
                        },
                      ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.auto_awesome_outlined),
                      label: Text(
                        generating
                            ? 'Writing…'
                            : version == 0
                            ? 'Generate with OpenAI'
                            : 'Generate another version',
                      ),
                      onPressed: saving || generating
                          ? null
                          : () async {
                              if ((values['company'] ?? '').isEmpty ||
                                  (values['role'] ?? '').isEmpty) {
                                refresh(
                                  () => error = 'Enter a company and role to generate an application.',
                                );
                                return;
                              }
                              refresh(() {
                                generating = true;
                                error = null;
                              });
                              try {
                                final draft =
                                    await const MethodChannel(
                                      'ops/applications',
                                    ).invokeMapMethod<String, String>(
                                      'draft',
                                      jsonEncode({
                                        'company': values['company'],
                                        'role': values['role'],
                                        'style':
                                            variants[version % variants.length],
                                        if (previousDraft.isNotEmpty)
                                          'previous': previousDraft,
                                      }),
                                    );
                                if (!ctx.mounted) return;
                                if (draft == null ||
                                    draft['subject'] == null ||
                                    draft['body'] == null) {
                                  throw const FormatException();
                                }
                                refresh(() {
                                  values['subject'] = draft['subject']!;
                                  values['body'] = draft['body']!;
                                  previousDraft = jsonEncode(draft);
                                  version++;
                                });
                              } on PlatformException catch (e) {
                                error = e.message;
                              } catch (_) {
                                error =
                                    'Unable to generate a draft. Try again.';
                              } finally {
                                if (ctx.mounted) { refresh(() => generating = false); }
                              }
                            },
                    ),
                    if (error != null)
                      Text(
                        error!,
                        style: TextStyle(
                          color: Theme.of(ctx).colorScheme.error,
                        ),
                      ),
                    for (final f in const {
                      'subject': 'Subject',
                      'body': 'Application message',
                    }.entries)
                      TextFormField(
                        key: ValueKey('${f.key}-$version'),
                        initialValue: values[f.key],
                        enabled: !saving && !generating,
                        decoration: InputDecoration(labelText: f.value),
                        minLines: f.key == 'body' ? 5 : 1,
                        maxLines: f.key == 'body' ? null : 1,
                        validator: (v) =>
                            (v ?? '').trim().isEmpty ? 'Required' : null,
                        onChanged: (v) => values[f.key] = v.trim(),
                      ),
                    TextFormField(
                      key: ValueKey(from),
                      initialValue: signature(),
                      enabled: !saving && !generating,
                      decoration: const InputDecoration(labelText: 'Signature'),
                      validator: (v) =>
                          (v ?? '').trim().isEmpty ? 'Enter your name' : null,
                      onSaved: (v) => values['signature'] = v!.trim(),
                    ),
                    if (previous)
                      const Text(
                        'This address already appears in your application history.',
                      ),
                    if (!active)
                      const Text(
                        'Sending is paused. This application will wait until you resume.',
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: saving || generating
                    ? null
                    : () async {
                        if (!form.currentState!.validate()) return;
                        form.currentState!.save();
                        refresh(() {
                          saving = true;
                          error = null;
                        });
                        try {
                          await const MethodChannel('ops/mail')
                              .invokeMethod('queue', {
                                'email': from,
                                'company': values['company'] ?? '',
                                'to': values['to'],
                                'subject': values['subject'],
                                'body': [
                                  values['body'],
                                  values['signature'],
                                ].whereType<String>().join('\n\n'),
                              });
                          if (ctx.mounted) Navigator.pop(ctx, true);
                        } on PlatformException catch (e) {
                          if (ctx.mounted) {
                            refresh(() {
                              saving = false;
                              error = e.message;
                            });
                          }
                        }
                      },
                child: Text(
                  saving
                      ? 'Queuing…'
                      : active
                      ? 'Send application'
                      : 'Queue application',
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
  if (sent == true && context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Application queued')));
  }
  return sent == true;
}

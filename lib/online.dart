import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:supabase/supabase.dart';

class OnlineStore {
  final SupabaseClient client;
  final String app;
  final Map<String, int> versions = {};
  final Map<String, String> values = {};
  OnlineStore(this.client, this.app);
  String get user => client.auth.currentUser!.id;
  Future<void> open() async {
    final rows = await client
        .from('app_records')
        .select('collection,payload,revision')
        .eq('owner_id', user)
        .eq('app', app);
    for (final row in rows) {
      versions[row['collection']] = row['revision'];
      values[row['collection']] = jsonEncode(row['payload']);
    }
  }

  Future<void> write(String key, String data) async {
    if (values[key] == data) return;
    final old = versions[key] ?? 0;
    final fields = {'payload': jsonDecode(data), 'revision': old + 1};
    final table = client.from('app_records');
    if (old == 0) {
      await table.insert({
        ...fields,
        'owner_id': user,
        'app': app,
        'collection': key,
      });
    } else {
      await table
          .update(fields)
          .eq('owner_id', user)
          .eq('app', app)
          .eq('collection', key)
          .eq('revision', old)
          .select('revision')
          .single();
    }
    versions[key] = old + 1;
    values[key] = data;
  }

  Future<void> importOnce(Map<String, String> data) async {
    if (versions.isNotEmpty || data.isEmpty) return;
    await client.from('app_records').insert([
      for (final e in data.entries)
        {
          'owner_id': user,
          'app': app,
          'collection': e.key,
          'payload': jsonDecode(e.value),
          'revision': 1,
        },
    ]);
    for (final e in data.entries) {
      versions[e.key] = 1;
      values[e.key] = e.value;
    }
  }
}

late OnlineStore online;

class CloudLogin extends StatefulWidget {
  final String app;
  final Future<Map<String, String>> Function() legacy;
  final Future<void> Function() start;
  const CloudLogin(this.app, this.legacy, this.start, {super.key});
  @override
  State<CloudLogin> createState() => _CloudLoginState();
}

class _CloudLoginState extends State<CloudLogin> {
  static const url = String.fromEnvironment('SUPABASE_URL');
  static const key = String.fromEnvironment('SUPABASE_ANON_KEY');
  final host = TextEditingController(text: url),
      publishable = TextEditingController(text: key);
  final email = TextEditingController(), password = TextEditingController();
  bool busy = false;
  String error = '';
  @override
  void dispose() {
    for (final c in [host, publishable, email, password]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> login() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = '';
    });
    try {
      final endpoint = host.text.trim();
      if (!RegExp(r'^https://[a-z0-9-]+\.supabase\.co/?$').hasMatch(endpoint) ||
          publishable.text.trim().isEmpty)
        throw const FormatException();
      final client = SupabaseClient(
        endpoint.replaceFirst(RegExp(r'/$'), ''),
        publishable.text.trim(),
      );
      await client.auth.signInWithPassword(
        email: email.text.trim(),
        password: password.text,
      );
      password.clear();
      online = OnlineStore(client, widget.app);
      await online.open();
      if (online.versions.isEmpty) {
        final data = await widget.legacy();
        if (data.isNotEmpty && mounted) {
          final agreed = await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('Import existing records?'),
              content: Text(
                'Copy earlier ${widget.app} progress to ${email.text.trim()} at $endpoint? The original will stay untouched.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Import'),
                ),
              ],
            ),
          );
          if (agreed != true) return;
          await online.importOnce(data);
        }
      }
      await widget.start();
    } on AuthException {
      error = 'Sign-in failed. Check your account.';
    } on FormatException {
      error = 'Enter your Supabase project URL and publishable key.';
    } catch (_) {
      error = 'Cannot open the online database. Check your connection and database setup.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 430),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: [
                Text(
                  widget.app,
                  style: Theme.of(context).textTheme.headlineLarge,
                ),
                const Text(
                  'Sign in to access your online records. An internet connection is required.',
                ),
                if (url.isEmpty || key.isEmpty) ...[
                  TextField(
                    controller: host,
                    decoration: const InputDecoration(
                      labelText: 'Supabase project URL',
                    ),
                  ),
                  TextField(
                    controller: publishable,
                    decoration: const InputDecoration(
                      labelText: 'Publishable key',
                    ),
                  ),
                ],
                TextField(
                  controller: email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Email'),
                ),
                TextField(
                  controller: password,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Password'),
                ),
                if (error.isNotEmpty)
                  Text(
                    error,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                FilledButton(
                  onPressed: busy ? null : login,
                  child: Text(busy ? 'Connecting…' : 'Sign in'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

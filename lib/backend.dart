import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> initializeBackend() async {
  const url = String.fromEnvironment('SUPABASE_URL');
  const key = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
  if (url.isEmpty && key.isEmpty) return;
  if (Uri.tryParse(url)?.scheme != 'https' ||
      !key.startsWith('sb_publishable_')) {
    throw StateError(
      'Provide an HTTPS Supabase URL and public publishable key together.',
    );
  }
  await Supabase.initialize(url: url, publishableKey: key);
}

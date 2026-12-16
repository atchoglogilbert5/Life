import 'package:flutter/foundation.dart'
    show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'online.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'navigation.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }
  runApp(
    MaterialApp(
      theme: ThemeData.dark(),
      debugShowCheckedModeBanner: false,
      home: CloudLogin('Ops', oldRecords, () async {
        runApp(const ProviderScope(child: Life()));
      }),
    ),
  );
}

Future<Map<String, String>> oldRecords() async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return {};
  final data = await const MethodChannel('ops/progress')
      .invokeMapMethod<String, String>('legacy');
  if (data != null) return data;
  final old = SharedPreferencesAsync();
  final result = <String, String>{};
  for (final key in [
    'ops_records_v1_shift',
    'ops_records_v1_income',
    'ops_records_v1_obligation',
    'ops_availability_v1',
    'ops.results.v1',
  ]) {
    final value = await old.getString(key);
    if (value != null) result[key] = value;
  }
  return result;
}

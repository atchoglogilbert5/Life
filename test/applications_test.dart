import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:life/applications.dart';

void main() {
  testWidgets('Only a confirmed draft reaches the chosen Gmail queue', (
    tester,
  ) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var n = 0;
    messenger.setMockMethodCallHandler(
      const MethodChannel('ops/applications'),
      (call) async {
        expect(call.method, 'draft');
        expect(call.arguments, isNot(contains('@example.org')));
        n++;
        return {'subject': 'Subject $n', 'body': 'Hello $n'};
      },
    );
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(const MethodChannel('ops/mail'), (
      call,
    ) async {
      calls.add(call);
      return [];
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) => TextButton(
              onPressed: () => reviewApplication(ctx, [
                for (final name in ['One', 'Two'])
                  {
                    'email': '$name@example.org',
                    'fullName': name,
                    'active': true,
                    'jobs': [],
                  },
              ]),
              child: const Text('Apply'),
            ),
          ),
        ),
      ),
    );
    Future<void> tap(String text) async {
      await tester.ensureVisible(find.text(text).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text(text).last);
      await tester.pumpAndSettle();
    }

    await tap('Apply');
    await tap('One@example.org');
    await tap('Two@example.org');
    for (final entry in [
      'Example',
      'jobs@example.org',
      'Warehouse',
    ].asMap().entries) {
      await tester.enterText(find.byType(TextField).at(entry.key), entry.value);
    }
    await tap('Generate with OpenAI');
    await tap('Generate another version');
    expect(calls, isEmpty);
    await tap('Send application');
    expect(calls.single.method, 'queue');
    expect(calls.single.arguments['email'], 'Two@example.org');
    expect(calls.single.arguments['company'], 'Example');
    expect(calls.single.arguments['subject'], 'Subject 2');
    expect(calls.single.arguments['body'], 'Hello 2\n\nTwo');
    await tester.pump(const Duration(seconds: 5));
  });
}

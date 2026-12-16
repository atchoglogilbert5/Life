import 'package:life/standards.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:life/shift_tools.dart';

void main() {
  testWidgets('Gmail works without an OpenAI key', (tester) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const error = 'OpenAI is not connected.';
    const activity = MethodChannel('ops/activity');
    messenger.setMockMethodCallHandler(
      activity,
      (call) async => {'openaiError': error},
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('ops/mail'),
      (call) async => call.method == 'list'
          ? [
              for (final n in [4, 5])
                {
                  'email': 'atchoglogilbert$n@gmail.com',
                  'active': true,
                  'oauth': true,
                  'jobs': [],
                },
            ]
          : [],
    );
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: Applications(embedded: true))),
    );
    await tester.pumpAndSettle();
    expect(find.text('Apply'), findsNothing);
    expect(find.byTooltip('AG4: Enabled · idle'), findsOneWidget);
    expect(find.byTooltip('AG5: Enabled · idle'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('Edit and reopen the default email', (tester) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var saved = {'title': 'Bewerbung als Aushilfe', 'body': 'Guten Tag'};
    messenger.setMockMethodCallHandler(const MethodChannel('ops/standards'), (
      call,
    ) async {
      if (call.method == 'save') {
        saved = Map<String, String>.from(call.arguments);
      }
      return saved;
    });
    await tester.pumpWidget(const MaterialApp(home: StandardsPage()));
    await tester.tap(find.text('Email'));
    await tester.pumpAndSettle();
    expect(find.text('Guten Tag'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Eventservice');
    await tester.enterText(find.byType(TextField).last, 'Hallo {company}');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Email'));
    await tester.pumpAndSettle();
    expect(find.text('Eventservice'), findsOneWidget);
    expect(find.text('Hallo {company}'), findsOneWidget);
  });
}

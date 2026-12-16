import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart' show debugDefaultTargetPlatformOverride;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life/navigation.dart';
import 'package:flutter/services.dart';
import 'package:life/symbol.dart';
import 'package:life/records.dart';
import 'package:life/shift_tools.dart';
import 'package:life/calendar_mail.dart';
import 'package:life/appearance.dart';

class MemoryRecordsStore implements RecordsStore {
  final values = <String, String>{};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }
}

void main() {
  const mail = MethodChannel('ops/mail');
  const calendar = MethodChannel('ops/calendar');
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  setUp(() {
    messenger.setMockMethodCallHandler(mail, (call) async => []);
    messenger.setMockMethodCallHandler(calendar, (call) async => []);
  });
  tearDown(() {messenger.setMockMethodCallHandler(mail, null); messenger.setMockMethodCallHandler(calendar,null);});

  testWidgets('Profile shows failed authorization and checks both services without sending', (tester) async {
    final calls = <String>[];
    messenger.setMockMethodCallHandler(mail,(call) async {
      calls.add(call.method);
      if(call.method=='google') throw PlatformException(code:'oauth',message:'Consent denied');
      return [{'email':'demo@example.org','active':false,'oauth':true,'jobs':[]}];
    });
    await tester.pumpWidget(ProviderScope(overrides:[recordsStoreProvider.overrideWithValue(MemoryRecordsStore())],child:const Life()));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('nav-profile')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Connected Gmail Accounts'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Connect Gmail'));
    await tester.pumpAndSettle();
    expect(find.text('Consent denied'),findsOneWidget);
    await tester.ensureVisible(find.text('Test connection'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Test connection'));
    await tester.pumpAndSettle();
    expect(find.text('Inbox and sending access verified.'),findsOneWidget);
    expect(calls, ['list','diagnostics','list','diagnostics','google','test']);
  });

  testWidgets('Successful connection is verified and can be rechecked', (tester) async {
    final calls = <String>[];
    messenger.setMockMethodCallHandler(mail, (call) async {
      calls.add(call.method);
      if (call.method == 'list') return [];
      return [{'email':'demo@example.org','active':false,'oauth':true,'jobs':[]}];
    });
    await tester.pumpWidget(ProviderScope(overrides:[recordsStoreProvider.overrideWithValue(MemoryRecordsStore())],child:const Life()));
    await tester.pumpAndSettle();
    expect(find.text('Connect Gmail'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('nav-profile')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Connected Gmail Accounts'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Connect Gmail'));
    await tester.pumpAndSettle();
    expect(find.text('Google connected. Inbox and sending access verified.'), findsOneWidget);
    expect(find.text('Inbox and sending access verified.'), findsNothing);
    await tester.ensureVisible(find.text('Test connection'));
    await tester.tap(find.text('Test connection'));
    await tester.pumpAndSettle();
    expect(find.text('Inbox and sending access verified.'), findsOneWidget);
    expect(calls, ['list','diagnostics','list','diagnostics','google','test']);
  });

  testWidgets('Saved Google and background errors are shown in app', (tester) async {
    messenger.setMockMethodCallHandler(mail, (call) async {
      if (call.method == 'diagnostics') return [{'message':'Google OAuth error (10)'}];
      return [{'email':'atchoglogilbert4@gmail.com','active':false,'oauth':true,
        'lastError':'SMTP failed (MessagingException)','jobs':[]}];
    });
    await tester.pumpWidget(ProviderScope(overrides:[recordsStoreProvider.overrideWithValue(MemoryRecordsStore())],child:const Life()));
    await tester.pumpAndSettle();
    expect(find.byTooltip('AG4: Error'), findsOneWidget);
    await tester.tap(find.text('AG4'));
    await tester.pumpAndSettle();
    expect(find.text('Google OAuth error (10)'), findsOneWidget);
    expect(find.text('AG4: SMTP failed (MessagingException)'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('nav-profile')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Connected Gmail Accounts'));
    await tester.pumpAndSettle();
    expect(find.text('Google OAuth error (10)'), findsOneWidget);
    expect(find.text('SMTP failed (MessagingException)'), findsOneWidget);
  });

  testWidgets('Settings Appearance Mode navigation and theme selection', (tester) async {
    displayMode.value=ThemeMode.dark;
    addTearDown(()=>displayMode.value=ThemeMode.dark);
    await tester.pumpWidget(ProviderScope(overrides:[recordsStoreProvider.overrideWithValue(MemoryRecordsStore())],child:const Life()));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('nav-profile')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('personal-profile-card')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Appearance'));
    await tester.tap(find.text('Appearance'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mode'));
    await tester.pumpAndSettle();
    expect(find.text('Phone sync'),findsOneWidget);
    expect(find.text('Light'),findsOneWidget);
    expect(find.text('Dark'),findsOneWidget);
    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();
    expect(displayMode.value,ThemeMode.light);
    expect(tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,ThemeMode.light);
    await tester.tap(find.text('Phone sync'));
    await tester.pumpAndSettle();
    expect(displayMode.value,ThemeMode.system);
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(displayMode.value,ThemeMode.dark);
  });

  testWidgets('Schedule refresh and account-specific inbox errors', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(600, 1200);
    addTearDown(tester.view.reset);
    messenger.setMockMethodCallHandler(mail,(call) async => call.method=='diagnostics'?[]:[
      {'email':'atchoglogilbert5@gmail.com','active':true,'oauth':true,'jobs':[]},
      {'email':'atchoglogilbert4@gmail.com','active':true,'oauth':true,'jobs':[]},
    ]);
    messenger.setMockMethodCallHandler(calendar,(call) async => [
      {'email':'atchoglogilbert5@gmail.com','messages':[],'error':'Inbox sync failed (FolderClosedException)','syncedAt':0},
      {'email':'atchoglogilbert4@gmail.com','messages':[],'error':'','syncedAt':1},
    ]);
    await tester.pumpWidget(ProviderScope(overrides:[recordsStoreProvider.overrideWithValue(MemoryRecordsStore())],child:const Life()));
    await tester.pumpAndSettle();
    expect(find.byTooltip('AG5: Error'),findsOneWidget);
    expect(find.byTooltip('AG4: Sending'),findsOneWidget);
    expect(find.text('atchoglogilbert5@gmail.com: Inbox sync failed (FolderClosedException)'),findsOneWidget);
    await tester.ensureVisible(find.byTooltip('Schedule refresh error'));
    await tester.tap(find.byTooltip('Schedule refresh error'));
    await tester.pumpAndSettle();
    expect(find.text('Schedule refresh failed'),findsOneWidget);
    expect(find.text('atchoglogilbert5@gmail.com: Inbox sync failed (FolderClosedException)'),findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Schedule refresh error'),findsOneWidget);
    await tester.ensureVisible(find.text('AG5'));
    await tester.tap(find.byTooltip('AG5: Error'));
    await tester.pumpAndSettle();
    expect(find.text('Inbox sync failed (FolderClosedException)'),findsOneWidget);
  });

  test('Inbox shift confirmation, possible offer, cancellation and payment todos', () {
    final date=DateTime(2026,12,16,12);
    InboxMail row(String subject,String body,{int hours=0})=>InboxMail('demo@example.org','work@example.org','MKS',subject,body,date.add(Duration(hours:hours)));
    final offer=row('Schicht 18.12.2026','Bist du verfügbar?');
    final confirmed=row('Einsatz 19.12.2026','Du bist verbindlich gebucht.');
    final cancel=row('Re: Einsatz 19.12.2026','Abgesagt',hours:1);
    expect(classifyMail([offer,confirmed]).map((m)=>m.outcome),[MailOutcome.possible,MailOutcome.confirmed]);
    expect(inboxOutcome('2026-12-19',[],{},classifyMail([confirmed,cancel])),Outcome.empty);
    expect(inboxOutcome('2026-12-18',[],{},classifyMail([offer])),Outcome.possible);
    expect(paymentTodos([row('Lohnabrechnung','Bitte prüfen')]).single.action,'Review payslip / check bank receipt');
  });

  test('Calendar ignores legacy manual work colors and derives actual outcomes', () {
    const day = '2026-12-16';
    expect(calendarOutcome(day, [], {day:'sure'}), Outcome.empty);
    expect(calendarOutcome(day, [], {day:'possible'}), Outcome.empty);
    expect(calendarOutcome(day, [{ 'date':day, 'status':'Planned'}], {}), Outcome.possible);
    expect(calendarOutcome(day, [{ 'date':day, 'status':'Confirmed'}], {day:'empty'}), Outcome.sure);
    expect(calendarOutcome(day, [{ 'date':day, 'status':'Completed'}], {}), Outcome.sure);
    expect(calendarOutcome(day, [{ 'date':day, 'status':'Cancelled'}], {}), Outcome.empty);
    expect(calendarOutcome(day, [], {day:'uni'}), Outcome.uni);
  });

  testWidgets('Applications shows one Sent count per Gmail and crawler placeholder', (tester) async {
    messenger.setMockMethodCallHandler(mail, (call) async => [
      {'email':'atchoglogilbert4@gmail.com','active':true,'oauth':true,'sessionSent':1,'sessionStartedAt':1,'jobs':[
        {'id':'1','to':'a@example.org','subject':'A','status':'Sent'},
        {'id':'2','to':'b@example.org','subject':'B','status':'Queued'}]},
      {'email':'atchoglogilbert5@gmail.com','active':false,'oauth':true,'jobs':[]},
    ]);
    await tester.pumpWidget(ProviderScope(overrides:[recordsStoreProvider.overrideWithValue(MemoryRecordsStore())],child:const Life()));
    await tester.pumpAndSettle();
    expect(find.text('Schedule'), findsOneWidget);
    expect(find.text('AG4'), findsOneWidget);
    expect(find.text('AG5'), findsOneWidget);
    expect(find.text('Sent'), findsNothing);
    expect(find.byTooltip('AG4: Sending'), findsOneWidget);
    expect(find.byTooltip('AG5: Paused'), findsOneWidget);
    expect(find.text('Crawler'), findsOneWidget);
    expect(find.text('Checking Gmail inboxes…'), findsNothing);
    await tester.tap(find.byTooltip('AG4: Sending'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Details'));
    await tester.pumpAndSettle();
    expect(find.text('Sent'), findsOneWidget);
    expect(find.text('Queued'), findsNothing);
    expect(find.text('Review'), findsNothing);
    expect(tester.widget<Text>(find.byKey(const ValueKey('sent-atchoglogilbert4@gmail.com'))).data, '1');
    expect(tester.widget<Text>(find.byKey(const ValueKey('sent-atchoglogilbert5@gmail.com'))).data, '0');
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Crawler'), findsOneWidget);
    expect(find.text('Overview'), findsOneWidget);
    expect(find.text('Work Log'), findsOneWidget);
  });

  testWidgets('Compact phone tabs and shift editor', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 760);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(overrides: [recordsStoreProvider.overrideWithValue(MemoryRecordsStore())], child: const Life()));
    await tester.pumpAndSettle();
    for (final label in ['Overview','Work Log']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('No connected accounts'), findsOneWidget);
    expect(find.text('Paid hours'), findsNothing);
    for (final name in ['Work Log']) {
      await tester.fling(find.byType(PageView),const Offset(-290,0),900);
      await tester.pumpAndSettle();
      final PageController? pager = tester.widget<PageView>(find.byType(PageView)).controller;
      expect(pager!.page,['Overview','Work Log'].indexOf(name).toDouble());
    }
    expect(find.text('Paid hours'), findsOneWidget);
    expect(find.text('Availability'), findsNothing);
    await tester.tap(find.text('Add shift'));
    await tester.pumpAndSettle();
    expect(find.text('New shift'), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Overview'));
    await tester.pumpAndSettle();
    expect(find.text('Crawler'), findsOneWidget);
    expect(find.byTooltip('Crawler: Not configured'), findsOneWidget);
    await tester.tap(find.text('Work Log'));
    await tester.pumpAndSettle();
    expect(find.text('Paid hours'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('nav-money')));
    await tester.pumpAndSettle();
    expect(find.text('AR'), findsNothing);
    expect(find.text('AP'), findsNothing);
    expect(find.text('Accounts Receivable'), findsOneWidget);
    expect(find.text('Accounts Payable'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Accounts Receivable')).dy,lessThan(tester.getTopLeft(find.text('Accounts Payable')).dy));
    expect(find.text('Outstanding'),findsNothing);
    expect(find.text('Received'),findsNothing);
    expect(find.text('Legal & Compliance'),findsNothing);
    expect(find.text('Payments'),findsNothing);
    expect(tester.getTopLeft(find.text('Accounts Receivable')).dy,lessThan(tester.getTopLeft(find.text('Bank Accounts')).dy));
    expect(tester.getTopLeft(find.text('Bank Accounts')).dy,lessThan(tester.getTopLeft(find.text('Accounts Payable')).dy));
    expect(find.byTooltip('Refresh AR'),findsOneWidget);
    expect(find.byTooltip('Refresh AP'),findsOneWidget);
    expect(find.byTooltip('Add record'),findsNothing);
  });
  testWidgets('Android navigation keeps selection and three labeled symbols', (tester) async {

    final app = ProviderScope(overrides: [recordsStoreProvider.overrideWithValue(MemoryRecordsStore())], child: const Life());
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Section selected = Section.shifts;
    for (final width in [390.0, 720.0, 1200.0]) {
      tester.view.physicalSize = Size(width, 800);
      await tester.pumpWidget(app);
      await tester.pumpAndSettle();
      expect(find.byKey(ValueKey(selected)), findsOneWidget);
      for (final section in Section.values) {
        final item = find.byKey(ValueKey('nav-${section.name}'));
        expect(item, findsOneWidget);
        expect(find.descendant(of: item, matching: find.text(section.label)), findsOneWidget);
        await tester.tap(item);
        await tester.pumpAndSettle();
        selected = section;
        expect(find.byKey(ValueKey(section)), findsOneWidget);
        if (section == Section.profile) {
          expect(find.text('Connected Gmail Accounts'), findsOneWidget);
          expect(find.text('Backup'), findsOneWidget);
          expect(find.text('Connect Gmail'), findsNothing);
          expect(find.byKey(const ValueKey('personal-profile-card')), findsOneWidget);
          expect(find.text('Country'), findsNothing);
          await tester.tap(find.byKey(const ValueKey('personal-profile-card')));
          await tester.pumpAndSettle();
          for (final label in ['Full name', 'Country', 'Age', 'Place of birth', 'Highest education']) {
            expect(find.text(label), findsOneWidget);
          }
          await tester.pageBack();
          await tester.pumpAndSettle();
          expect(find.text('Edit'), findsNothing);
          expect(find.text('Save'), findsNothing);
        }
        final symbols = tester.widgetList<CustomPaint>(find.byType(CustomPaint)).where((p) => p.painter is LifeSymbol).toList();
        expect(symbols.length, 3);
        for (final paint in symbols) {
          final symbol = paint.painter! as LifeSymbol;
          expect(paint.size, const Size.square(24));
          expect(symbol.color, symbol.index == (section == Section.profile ? 3 : section.index) ? Colors.white : const Color(0xffaaaaaa));
        }
      }
    }
  });
}

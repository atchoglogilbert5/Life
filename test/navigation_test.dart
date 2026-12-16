import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart' show debugDefaultTargetPlatformOverride;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life/navigation.dart';
import 'package:flutter/services.dart';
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
  const ai = MethodChannel('ops/openai');
  setUp(() {
    messenger.setMockMethodCallHandler(ai,(call) async => call.method=='connect' && call.arguments=='sample');
    messenger.setMockMethodCallHandler(mail, (call) async => []);
    messenger.setMockMethodCallHandler(calendar, (call) async => []);
  });
  tearDown(() {messenger.setMockMethodCallHandler(ai,null); messenger.setMockMethodCallHandler(mail, null); messenger.setMockMethodCallHandler(calendar,null);});

  testWidgets('Connected Accounts shows failed authorization', (tester) async {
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
    await tester.tap(find.text('Connected Accounts'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('gmail-connect')));
    await tester.pumpAndSettle();
    expect(find.text('Consent denied'),findsOneWidget);
    expect(find.text('Test connection'),findsNothing);
    expect(calls.last,'google');
  });

  testWidgets('Connected Accounts shows Gmail status and OpenAI', (tester) async {
    final calls = <String>[];
    messenger.setMockMethodCallHandler(mail, (call) async {
      calls.add(call.method);
      if (call.method == 'list') return [];
      return [{'email':'demo@example.org','active':false,'oauth':true,'jobs':[]}];
    });
    await tester.pumpWidget(ProviderScope(overrides:[recordsStoreProvider.overrideWithValue(MemoryRecordsStore())],child:const Life()));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('gmail-connect')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('nav-profile')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Connected Accounts'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('gmail-connect')));
    await tester.pumpAndSettle();
    expect(find.text('Connected'), findsOneWidget);
    expect(find.text('Gmail Accounts'), findsOneWidget);
    expect(find.text('OpenAI'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('openai-connect')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField),'sample');
    await tester.tap(find.descendant(of:find.byType(AlertDialog),matching:find.text('Connect')));
    await tester.pumpAndSettle();
    expect(find.text('Connected'),findsNWidgets(2));
    expect(find.text('Inbox and sending access verified.'), findsNothing);
    expect(find.text('Test connection'),findsNothing);
    expect(calls.last,'google');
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
    await tester.tap(find.text('Connected Accounts'));
    await tester.pumpAndSettle();
    expect(find.text('Google OAuth error (10)'), findsOneWidget);
    expect(find.text('SMTP failed (MessagingException)'), findsNothing);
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
    expect(find.byTooltip('AG4: Enabled · idle'),findsOneWidget);
    expect(find.text('atchoglogilbert5@gmail.com: Inbox sync failed (FolderClosedException)'),findsNothing);
    await tester.ensureVisible(find.byTooltip('Schedule refresh error'));
    await tester.tap(find.byTooltip('Schedule refresh error'));
    await tester.pumpAndSettle();
    expect(find.text('Schedule refresh failed'),findsOneWidget);
    expect(find.descendant(of:find.byType(AlertDialog),matching:find.text('atchoglogilbert5@gmail.com: Inbox sync failed (FolderClosedException)')),findsOneWidget);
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
    final offer=row('Schicht 18.12.2026','Bist du verfügbar? 17:30–23:00 Uhr');
    final confirmed=row('Einsatz 19.12.2026','Du bist verbindlich gebucht.');
    final cancel=row('Re: Einsatz 19.12.2026','Abgesagt',hours:1);
    expect(classifyMail([offer,confirmed]).map((m)=>m.outcome),[MailOutcome.possible,MailOutcome.confirmed]);
    expect(inboxOutcome('2026-12-19',[],{},classifyMail([confirmed,cancel])),Outcome.empty);
    expect(inboxOutcome('2026-12-18',[],{},classifyMail([offer])),Outcome.possible);
    expect(paymentTodos([row('Lohnabrechnung','Bitte prüfen')]).single.action,'Review payslip / check bank receipt');
  });

  test('Yellow requires a specific shift offer; hours and location are sourced', () {
    final date=DateTime(2026,12,16,12);
    InboxMail row(String subject,String body,{int hours=0})=>InboxMail('demo@example.org','work@example.org','MKS',subject,body,date.add(Duration(hours:hours)));
    final offer=row('Schicht 18.12.2026','Bist du verfügbar?\n17:30–23:00 Uhr\nEinsatzort: Dortmund, Signal Iduna Park');
    final reply=row('Re: Schicht 18.12.2026','Vielen Dank für deine Rückmeldung.',hours:1);
    final interview=row('Vorstellungsgespräch 20.12.2026','Wir haben deine Bewerbung als Aushilfe erhalten.');
    final generic=row('Bewerbung 21.12.2026','Wir melden uns bei dir wegen möglicher Schichten.');
    final noHours=row('Schicht 22.12.2026','Bist du verfügbar?');
    final results=classifyMail([offer,reply,interview,generic,noHours]);
    expect(results.length,1);
    expect(results.single.day,'2026-12-18');
    expect(results.single.outcome,MailOutcome.possible);
    expect(results.single.hours,'17:30 – 23:00');
    expect(results.single.location,'Dortmund, Signal Iduna Park');
    expect(inboxOutcome('2026-12-21',[],{},results),Outcome.empty);
    expect(inboxOutcome('2026-12-21',[{'date':'2026-12-21','status':'Planned'}],{},results),Outcome.empty);
  });

  test('Out-of-office replies and office hours never create or change a shift offer', () {
    final date=DateTime(2026,12,16,12);
    final automatic=InboxMail('demo@example.org','nicole@example.org','Otten, Nicole',
      'Nicole Otten ist nicht im Haus Re: Anfrage für einen kurzfristigen Einsatz am 16.12. – Randstad',
      'vom 14. bis zum 18. Dezember 2026 befinde ich mich nicht im Büro.\n\nSie erreichen mich sonst in der Zeit von Montag bis Donnerstag von 8.00 Uhr bis 15.00 Uhr und am Freitag von 8.00 Uhr bis 13.00 Uhr.\n\nIch werde Ihre Nachricht gerne nach meiner Rückkehr beantworten.',date);
    final officeHours=InboxMail('demo@example.org','work@example.org','MKS','Re: Einsatz 18.12.2026',
      'Vielen Dank für Ihre Nachricht. Sie erreichen mich von 8.00 Uhr bis 15.00 Uhr.',date);
    final headerAuto=InboxMail('demo@example.org','work@example.org','MKS','Schicht 18.12.2026','Bist du verfügbar? 17:30–23:00 Uhr',date,automatic:true);
    final genuine=InboxMail('demo@example.org','work@example.org','MKS','Schicht 18.12.2026','Bist du verfügbar?\n17:30–23:00 Uhr',date);
    expect(classifyMail([automatic,officeHours,headerAuto]),isEmpty);
    expect(inboxOutcome('2026-12-18',[],{},classifyMail([automatic])),Outcome.empty);
    final result=classifyMail([genuine,automatic,headerAuto]);
    expect(result.single.mail,genuine);
    expect(result.single.outcome,MailOutcome.possible);
    expect(result.single.hours,'17:30 – 23:00');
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

  testWidgets('Applications shows one Sent count per Gmail without a manual Apply action', (tester) async {
    messenger.setMockMethodCallHandler(mail, (call) async => [
      {'email':'atchoglogilbert4@gmail.com','active':true,'oauth':true,'sessionSent':1,'sessionStartedAt':1,'jobs':[
        {'id':'1','to':'a@example.org','company':'Alpha GmbH','subject':'A','status':'Sent'},
        {'id':'2','to':'b@example.org','subject':'B','status':'Queued'}]},
      {'email':'atchoglogilbert5@gmail.com','active':false,'oauth':true,'jobs':[]},
    ]);
    await tester.pumpWidget(ProviderScope(overrides:[recordsStoreProvider.overrideWithValue(MemoryRecordsStore())],child:const Life()));
    await tester.pumpAndSettle();
    expect(find.text('Schedule'), findsOneWidget);
    expect(find.text('AG4'), findsOneWidget);
    expect(find.text('AG5'), findsOneWidget);
    expect(find.text('Sent'), findsNothing);
    expect(find.byTooltip('AG4: Enabled · idle'), findsOneWidget);
    expect(find.byTooltip('AG5: Paused'), findsOneWidget);
    final count=find.byKey(const ValueKey('target-count-atchoglogilbert4@gmail.com'));
    expect(tester.widget<Text>(count).data,'1');
    await tester.tap(count);
    await tester.pumpAndSettle();
    expect(find.text('Alpha GmbH'),findsOneWidget);
    expect(find.textContaining('b@example.org'),findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Apply'), findsNothing);
    expect(find.text('Checking Gmail inboxes…'), findsNothing);
    await tester.tap(find.byTooltip('AG4: Enabled · idle'));
    await tester.pumpAndSettle();
    expect(find.text('Details'), findsNothing);
    expect(find.text('Pause'), findsNothing);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('AG4'));
    await tester.pumpAndSettle();
    expect(find.text('Sent'), findsOneWidget);
    expect(find.text('Queued'), findsNothing);
    expect(find.text('Review'), findsNothing);
    expect(tester.widget<Text>(find.byKey(const ValueKey('sent-atchoglogilbert4@gmail.com'))).data, '1');
    expect(tester.widget<Text>(find.byKey(const ValueKey('sent-atchoglogilbert5@gmail.com'))).data, '0');
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Apply'), findsNothing);
    expect(find.text('Overview'), findsNothing);
    expect(find.text('Work Log'), findsNothing);
  });

  testWidgets('Accounting opens from header and subtabs show only selected content', (tester) async {
    tester.view.devicePixelRatio=1;
    tester.view.physicalSize=const Size(360,760);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(overrides:[recordsStoreProvider.overrideWithValue(MemoryRecordsStore())],child:const Life()));
    await tester.pumpAndSettle();
    expect(find.text('Work'),findsNothing);
    expect(find.text('Accounting'),findsNothing);
    expect(find.text('Schedule'),findsOneWidget);
    expect(find.byKey(const ValueKey('nav-money')),findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('nav-money')));
    await tester.pumpAndSettle();
    expect(find.text('Accounting'),findsOneWidget);
    expect(find.text('Schedule'),findsNothing);
    expect(find.text('Accounts Receivable'),findsNothing);
    expect(find.text('Work Log'),findsNWidgets(2));
    await tester.ensureVisible(find.text('Add shift'));
    await tester.tap(find.text('Add shift'));
    await tester.pumpAndSettle();
    expect(find.text('New shift'),findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('AR'));
    await tester.pumpAndSettle();
    expect(find.text('Accounts Receivable'),findsOneWidget);
    expect(find.byTooltip('Refresh AR'),findsOneWidget);
    expect(find.text('Bank Accounts'),findsNothing);
    await tester.tap(find.text('Bank'));
    await tester.pumpAndSettle();
    expect(find.text('Bank Accounts'),findsOneWidget);
    expect(find.text('Accounts Receivable'),findsNothing);
    await tester.tap(find.text('AP'));
    await tester.pumpAndSettle();
    expect(find.text('Accounts Payable'),findsOneWidget);
    expect(find.byTooltip('Refresh AP'),findsOneWidget);
    expect(find.text('Bank Accounts'),findsNothing);
    await tester.tap(find.byKey(const ValueKey('nav-shifts')));
    await tester.pumpAndSettle();
    expect(find.text('Schedule'),findsOneWidget);
  });
  testWidgets('Real worker activity appears in clickable account status and popup', (tester) async {
    const activity=MethodChannel('ops/activity');
    var working=true;
    messenger.setMockMethodCallHandler(activity,(call) async => {
      'accounts':{'atchoglogilbert5@gmail.com':{'sending':working?'Sending application':'','currentApplication':working?{'company':'Demo Company','recipient':'demo@example.org','subject':'Example application','body':'Actual queued message'}:{},'recentApplications':working?[]:[{'company':'Demo Company','recipient':'demo@example.org','subject':'Example application','body':'Actual queued message','status':'Sent'}],'checkingInbox':false,'queued':working?2:1,'sent':working?1:2,'active':true,'error':''}},

    });
    addTearDown(()=>messenger.setMockMethodCallHandler(activity,null));
    messenger.setMockMethodCallHandler(mail,(call) async => call.method=='diagnostics'?[]:[
      {'email':'atchoglogilbert5@gmail.com','active':true,'oauth':true,'jobs':[]},
    ]);
    await tester.pumpWidget(ProviderScope(overrides:[recordsStoreProvider.overrideWithValue(MemoryRecordsStore())],child:const Life()));
    await tester.pump(const Duration(milliseconds:500));
    await tester.pump(const Duration(milliseconds:500));
    final status=find.byKey(const ValueKey('summary-status-atchoglogilbert5@gmail.com'));
    expect(find.byTooltip('AG5: Sending'),findsOneWidget);
    await tester.tap(status);
    await tester.pump(const Duration(milliseconds:300));
    await tester.pump(const Duration(milliseconds:300));
    expect(find.text('Sending application'),findsOneWidget);
    expect(find.text('Demo Company'),findsOneWidget);
    expect(find.text('demo@example.org'),findsOneWidget);
    expect(find.text('Example application'),findsOneWidget);
    expect(find.text('Queued: 2'),findsOneWidget);
    expect(find.text('Sent this session: 1'),findsOneWidget);
    working=false;
    await tester.pump(const Duration(seconds:2));
    await tester.pumpAndSettle();
    expect(find.text('Enabled — idle'),findsOneWidget);
    expect(find.text('Queued: 1'),findsOneWidget);
    expect(find.text('Sent this session: 2'),findsOneWidget);
    expect(find.text('Recently sent'),findsOneWidget);
    expect(find.text('Demo Company'),findsOneWidget);
    await tester.ensureVisible(find.text('Application message'));
    await tester.tap(find.text('Application message'));
    await tester.pumpAndSettle();
    expect(find.text('Actual queued message'),findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('AG5: Enabled · idle'),findsOneWidget);
  });

  testWidgets('Settings is in Home header and returns to Home', (tester) async {
    debugDefaultTargetPlatformOverride=TargetPlatform.android;
    addTearDown(()=>debugDefaultTargetPlatformOverride=null);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.reset);
    for(final width in [390.0,720.0,1200.0]){
      tester.view.physicalSize=Size(width,800);
      await tester.pumpWidget(ProviderScope(overrides:[recordsStoreProvider.overrideWithValue(MemoryRecordsStore())],child:const Life()));
      await tester.pumpAndSettle();
      expect(find.text('Home'),findsOneWidget);
      final settings=find.byKey(const ValueKey('nav-profile'));
      expect(settings,findsOneWidget);
      expect(tester.getCenter(settings).dx,greaterThan(width/2));
      expect(find.byKey(const ValueKey('nav-shifts')),findsNothing);
      await tester.tap(settings);
      await tester.pumpAndSettle();
      expect(find.text('Connected Accounts'),findsOneWidget);
      expect(find.text('Backup'),findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('personal-profile-card')));
      await tester.pumpAndSettle();
      for(final label in ['Full name','Country','Age','Place of birth','Highest education']){
        expect(find.text(label),findsOneWidget);
      }
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('nav-shifts')));
      await tester.pumpAndSettle();
      expect(find.text('Home'),findsOneWidget);
      expect(find.text('Schedule'),findsOneWidget);
      expect(find.byKey(const ValueKey('nav-shifts')),findsNothing);
    }
  });
}

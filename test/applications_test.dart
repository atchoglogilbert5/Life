import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:life/shift_tools.dart';

void main(){
 testWidgets('Each Gmail shows missing OpenAI and recovers when connected',(tester)async{
   final messenger=TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
   var error='OpenAI is not connected.';
   const activity=MethodChannel('ops/activity');
   messenger.setMockMethodCallHandler(activity,(call)async=>{'openaiError':error});
   messenger.setMockMethodCallHandler(const MethodChannel('ops/mail'),(call)async=>call.method=='list'?[
     for(final n in [4,5]){'email':'atchoglogilbert$n@gmail.com','active':true,'oauth':true,'jobs':[]}
   ]:[]);
   await tester.pumpWidget(const MaterialApp(home:Scaffold(body:Applications(embedded:true))));
   await tester.pumpAndSettle();
   expect(find.text('Apply'),findsNothing);
   expect(find.byTooltip('AG4: Error'),findsOneWidget);
   expect(find.byTooltip('AG5: Error'),findsOneWidget);
   await tester.tap(find.byTooltip('AG5: Error'));
   await tester.pumpAndSettle();
   expect(find.text(error),findsOneWidget);
   await tester.tap(find.text('Close'));
   error='';
   await tester.pump(const Duration(seconds:3));
   await tester.pumpAndSettle();
   expect(find.byTooltip('AG5: Enabled · idle'),findsOneWidget);
   await tester.pumpWidget(const SizedBox());
 });
}

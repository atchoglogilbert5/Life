enum MailOutcome { possible, confirmed, cancelled }
class InboxMail {
  InboxMail(this.account,this.sender,this.company,this.subject,this.body,this.received);
  final String account,sender,company,subject,body;
  final DateTime received;
  factory InboxMail.fromMap(Map row) => InboxMail(row['account']?.toString()??'',row['from']?.toString()??'',row['company']?.toString()??'',row['subject']?.toString()??'',row['body']?.toString()??'',DateTime.fromMillisecondsSinceEpoch((row['received'] as num?)?.toInt()??0));
  String get thread =>  '${sender.toLowerCase()}|${subject.toLowerCase().replaceFirst(RegExp(r'^(?:(?:re|aw|fw|fwd|wg):\s*)+',caseSensitive:false),'').trim()}';
  String get current => body.split(RegExp(r'^\s*(?:>|On .+ wrote:|Am .+ schrieb.*:|[- ]*Original Message[- ]*|[- ]*Ursprüngliche Nachricht[- ]*|From:|Von:)',caseSensitive:false,multiLine:true)).first;
  String get text => '$subject\n$current';
}
String dayKey(DateTime d) => d.toIso8601String().substring(0,10);
Set<String> mailDates(InboxMail m) {
  final dates = <String>{};
  void add(int y,int month,int day) {
    if(y<100) y+=2000;
    final d=DateTime(y,month,day);
    if(d.year==y && d.month==month && d.day==day && y>=2020 && y<=2100) dates.add(dayKey(d));
  }
  int inferYear(int month,int day) {
    final d=DateTime(m.received.year,month,day);
    return d.difference(m.received).inDays < -180 ? m.received.year+1 : m.received.year;
  }
  for(final match in RegExp(r'\b(20\d{2})-(\d{1,2})-(\d{1,2})\b').allMatches(m.text)) {
    add(int.parse(match[1]!),int.parse(match[2]!),int.parse(match[3]!));
  }
  for(final match in RegExp(r'\b(\d{1,2})\.(\d{1,2})\.(?:(\d{4}|\d{2})\b)?(?!\d)').allMatches(m.text)) {
    final day=int.parse(match[1]!); final month=int.parse(match[2]!);
    add(match[3]==null?inferYear(month,day):int.parse(match[3]!),month,day);
  }
  const months=['januar','februar','märz','april','mai','juni','juli','august','september','oktober','november','dezember'];
  const en=['january','february','march','april','may','june','july','august','september','october','november','december'];
  for(final match in RegExp(r'\b(\d{1,2})\.?\s+([A-Za-zÄä]+)(?:\s+(20\d{2}))?\b').allMatches(m.text)) {
    final name=match[2]!.toLowerCase(); var month=months.indexOf(name)+1; if(month==0) month=en.indexOf(name)+1;
    if(month!=0){final day=int.parse(match[1]!); add(match[3]==null?inferYear(month,day):int.parse(match[3]!),month,day);}
  }
  return dates;
}
class ShiftMail {
  ShiftMail(this.mail,this.day,this.outcome);
  final InboxMail mail; final String day; final MailOutcome outcome;
}
List<ShiftMail> classifyMail(List<InboxMail> messages) {
  final sorted=[...messages]..sort((a,b)=>a.received.compareTo(b.received));
  final threads=<String,Map<String,ShiftMail>>{};
  final work=RegExp(r'\b(schicht\w*|einsatz\w*|dienst\w*|veranstaltung\w*|job\w*|shift\w*|assignment\w*|booking\w*|aushilfe\w*)\b',caseSensitive:false);
  final yes=RegExp(r'\b(?:verbindlich (?:gebucht|eingeteilt|bestätigt)|fest eingeplant|du bist (?:gebucht|eingeteilt)|sie sind (?:gebucht|eingeteilt)|einsatz (?:ist )?bestätigt|schicht (?:ist )?bestätigt|(?:shift|booking|assignment) (?:is |has been )?confirmed|you are (?:booked|scheduled|confirmed))\b',caseSensitive:false);
  final no=RegExp(r'\b(?:abgesagt|storniert|nicht (?:gebucht|eingeteilt|bestätigt)|keine zusage|cancelled|canceled|not confirmed|not booked|leider.*absagen)\b',caseSensitive:false);
  final uncertain=RegExp(r'\b(?:falls|wenn|voraussichtlich|unverbindlich|anfrage|interesse|verfügbar|rückmeldung|bewerbung|interview|tentative|if|pending|available|availability|could|would)\b',caseSensitive:false);
  for(final m in sorted){
    final existing=threads[m.thread]; final dates=mailDates(m);
    if(!work.hasMatch(m.text) && existing==null) continue;
    if(dates.isEmpty && existing==null) continue;
    final entries=threads.putIfAbsent(m.thread,()=>{});
    final status=no.hasMatch(m.text)?MailOutcome.cancelled:yes.hasMatch(m.text)&&!uncertain.hasMatch(m.text)?MailOutcome.confirmed:MailOutcome.possible;
    // An undated reply can cancel a known date, but never creates a new confirmation.
    final relevant=dates.isNotEmpty?dates:entries.keys.toSet();
    for(final d in relevant){
      final previous=entries[d];
      final outcome=dates.isEmpty && status!=MailOutcome.cancelled?previous?.outcome??MailOutcome.possible:status;
      entries[d]=ShiftMail(m,d,outcome);
    }
  }
  return threads.values.expand((e)=>e.values).toList();
}
class PaymentTodo {
  PaymentTodo(this.mail,this.action); final InboxMail mail; final String action;
}
List<PaymentTodo> paymentTodos(List<InboxMail> messages){
  final latest=<String,InboxMail>{};
  final sorted=[...messages]..sort((a,b)=>a.received.compareTo(b.received));
  final pay=RegExp(r'\b(lohn\w*|gehalt\w*|vergütung|honorar|zahlung\w*|auszahlung\w*|abrechnung\w*|überweisung\w*|stundenzettel\w*|payslip|payroll|salary|payment\w*|timesheet\w*)\b',caseSensitive:false);
  for(final m in sorted){if(pay.hasMatch(m.text)||latest.containsKey(m.thread)) latest[m.thread]=m;}
  return latest.values.toList().reversed.map((m){
    final text=m.text.toLowerCase();
    final action=RegExp(r'stundenzettel|timesheet').hasMatch(text)?'Check or submit timesheet':
      RegExp(r'abrechnung|payslip|payroll').hasMatch(text)?'Review payslip / check bank receipt':
      'Check payment date and bank receipt; follow up if overdue';
    return PaymentTodo(m,action);
  }).toList();
}

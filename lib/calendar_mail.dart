enum MailOutcome { possible, confirmed, cancelled }
class InboxMail {
  InboxMail(this.account,this.sender,this.company,this.subject,this.body,this.received,{this.automatic=false});
  final String account,sender,company,subject,body;
  final DateTime received;
  final bool automatic;
  factory InboxMail.fromMap(Map row) => InboxMail(row['account']?.toString()??'',row['from']?.toString()??'',row['company']?.toString()??'',row['subject']?.toString()??'',row['body']?.toString()??'',DateTime.fromMillisecondsSinceEpoch((row['received'] as num?)?.toInt()??0),automatic:row['automatic']==true);
  String get thread =>  '${account.toLowerCase()}|${sender.toLowerCase()}|${subject.toLowerCase().replaceFirst(RegExp(r'^(?:(?:re|aw|fw|fwd|wg):\s*)+',caseSensitive:false),'').trim()}';
  String get current => body.split(RegExp(r'^\s*(?:>|On .+ wrote:|Am .+ schrieb.*:|[- ]*Original Message[- ]*|[- ]*Ursprüngliche Nachricht[- ]*|From:|Von:)',caseSensitive:false,multiLine:true)).first;
  String get text => '$subject\n$current';
  bool get isAutomatic {
    if(automatic)return true;
    final subjectAuto=RegExp(r'\b(?:automatische antwort|abwesenheitsnotiz|abwesenheitsmeldung|abwesenheitsassistent|nicht im haus|nicht im büro|out of office|auto[ -]?reply|automatic reply|automated response|delivery status notification|undeliverable|unzustellbar)\b',caseSensitive:false);
    final bodyAuto=RegExp(r'\b(?:ich (?:bin|befinde mich|werde mich).{0,180}(?:nicht im büro|nicht im haus|im urlaub|abwesend|außer haus)|während meiner abwesenheit|nach meiner rückkehr|keinen zugriff auf meine e-mails|dies ist eine automatische (?:antwort|nachricht)|(?:i am|i.m|i will be) (?:currently )?(?:out of (?:the )?office|away from (?:the )?office|on vacation)|upon my return|this is an automated (?:reply|response|message)|this is an automatic reply)\b',caseSensitive:false,dotAll:true);
    return subjectAuto.hasMatch(subject)||bodyAuto.hasMatch(current)||RegExp(r'^(?:mailer-daemon|postmaster)@',caseSensitive:false).hasMatch(sender);
  }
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
  ShiftMail(this.mail,this.day,this.outcome,{InboxMail? offer}):offer=offer??mail;
  final InboxMail mail,offer;
  final String day;
  final MailOutcome outcome;

  String get dayDetails {
    // Contact/office hours are not working hours. Never extract a range from them.
    final contactHours=RegExp(r'(?:^|[^a-zäöüß])(?:bürozeiten|sprechzeiten|öffnungszeiten|küchenzeiten|küchenöffnungszeiten|restaurantzeiten|kitchen hours|erreichbarkeit|erreichen sie mich|sie erreichen mich|du erreichst mich|telefonzeiten|geschäftszeiten|office hours|business hours|opening hours|you can reach me|available by phone|telefonisch erreichbar)\b',caseSensitive:false);
    final text=offer.text.split(RegExp(r'\n\s*\n')).where((paragraph)=>!contactHours.hasMatch(paragraph)).join('\n\n');
    if(mailDates(offer).length<=1)return text;
    final selected=<String>[];
    var include=false;
    for(final line in text.split('\n')){
      final dates=mailDates(InboxMail(offer.account,offer.sender,offer.company,'',line,offer.received));
      if(dates.isNotEmpty)include=dates.length==1 && dates.contains(day);
      if(include)selected.add(line);
    }
    return selected.join('\n');
  }

  bool get hasConcreteHours => hours!='Not specified' && (hours.contains(' – ') || (hours.contains('Start:') && hours.contains('End:')));

  String get hours {
    final text=dayDetails;
    final range=RegExp(r'\b(2[0-3]|[01]?\d)(?:[:.]([0-5]\d))?\s*(?:uhr)?\s*(?:–|—|-|bis|to)\s*(2[0-3]|[01]?\d)(?:[:.]([0-5]\d))?\s*(?:uhr|h\b)?',caseSensitive:false);
    for(final m in range.allMatches(text)){
      if(m[2]==null && m[4]==null && !RegExp(r'uhr|\bh\b',caseSensitive:false).hasMatch(m[0]!))continue;
      if(RegExp(r'^\d{1,2}\.\d{2}\.\d',caseSensitive:false).hasMatch(text.substring(m.start)))continue;
      String clock(String h,String? min)=>'${h.padLeft(2,'0')}:${min??'00'}';
      return '${clock(m[1]!,m[2])} – ${clock(m[3]!,m[4])}';
    }
    final start=RegExp(r'(?:beginn|start|treffzeit|schichtbeginn|einsatzbeginn)\s*:?\s*([0-2]?\d[:.][0-5]\d|\d{1,2}\s*uhr)',caseSensitive:false).firstMatch(text);
    final end=RegExp(r'(?:ende|end|schichtende|einsatzende)\s*:?\s*([0-2]?\d[:.][0-5]\d|\d{1,2}\s*uhr)',caseSensitive:false).firstMatch(text);
    if(start!=null||end!=null)return [if(start!=null)'Start: ${start[1]}',if(end!=null)'End: ${end[1]}'].join(' · ');
    return 'Not specified';
  }

  String get location {
    final field=RegExp(r'^\s*(?:einsatzort|arbeitsort|veranstaltungsort|location|venue|address|adresse|ort|treffpunkt)\s*[:–-]\s*(.+)',caseSensitive:false);
    for(final line in dayDetails.split('\n')){
      final m=field.firstMatch(line);
      if(m!=null && !RegExp(r'^\d{1,2}[:.]\d{2}\s*(?:uhr)?$',caseSensitive:false).hasMatch(m[1]!.trim()))return m[1]!.trim();
    }
    return 'Not specified';
  }
}

List<ShiftMail> classifyMail(List<InboxMail> messages) {
  final sorted=[...messages]..sort((a,b)=>a.received.compareTo(b.received));
  final threads=<String,Map<String,ShiftMail>>{};
  final work=RegExp(r'\b(schicht\w*|einsatz\w*|dienst\w*|veranstaltung\w*|shift\w*|assignment\w*|booking\w*|aushilfe\w*|jobangebot\w*)\b',caseSensitive:false);
  final yes=RegExp(r'\b(?:verbindlich (?:gebucht|eingeteilt|bestätigt)|fest eingeplant|du bist (?:gebucht|eingeteilt)|sie sind (?:gebucht|eingeteilt)|einsatz (?:ist )?bestätigt|schicht (?:ist )?bestätigt|(?:shift|booking|assignment) (?:is |has been )?confirmed|you are (?:booked|scheduled|confirmed))\b',caseSensitive:false);
  final no=RegExp(r'\b(?:abgesagt|storniert|nicht (?:gebucht|eingeteilt|bestätigt)|keine zusage|cancelled|canceled|not confirmed|not booked|leider.*absagen)\b',caseSensitive:false);
  final offer=RegExp(r'\b(?:verfügbar|verfügbarkeit|interesse|hast du zeit|kannst du|können sie|könntest du|wir suchen|wir brauchen|wir benötigen|zu vergeben|offene? schicht|freier? einsatz|schichtangebot|einsatzangebot|einsatzanfrage|jobangebot|anbieten|angeboten|available|availability|are you free|can you work|would you be able|shift offer|open shift|we need|looking for)\b',caseSensitive:false);
  final general=RegExp(r'\b(?:bewerbungsgespräch|vorstellungsgespräch|telefoninterview|interview|eingangsbestätigung|bewerbung erhalten|bewerbung eingegangen|thank you for applying|application received|application deadline|bewerbungsfrist|bewerbungsschluss|kennenlerngespräch)\b',caseSensitive:false);
  final shiftDate=RegExp(r'\b(?:schicht|einsatz|dienst|shift|assignment|veranstaltung)(?:termin|datum|tag)?\s*(?:am|on|für|for|:)?\s*\d{1,2}[./]|\b(?:einsatzdatum|schichtdatum|shift date|einsatztermin|arbeitszeit|schichtzeit)\s*:',caseSensitive:false);
  final timeMarker=RegExp(r'\b\d{1,2}[:.]\d{2}\s*(?:uhr|–|-|bis|to)|\b\d{1,2}\s*uhr\b',caseSensitive:false);
  final tentative=RegExp(r'\b(?:voraussichtlich|unverbindlich|falls|tentative|pending|if confirmed)\b',caseSensitive:false);
  final noStaff=RegExp(r'\b(?:kein(?:en|e|er)?\s+(?:(?:weiter|zusätzlich|aktuell|akut|frei|derzeitig)(?:en|e|er|es)?\s+)*(?:personalbedarf|bedarf\s+an\s+(?:personal|aushilfen)|personal|aushilfen)|no (?:additional )?staff (?:needed|required))\b',caseSensitive:false);
  for(final m in sorted){
    if(m.isAutomatic)continue;
    final existing=threads[m.thread];
    final dates=mailDates(m);
    if(noStaff.hasMatch(m.current)){
      // A staffing refusal supersedes a tentative offer, never a confirmed booking.
      existing?.removeWhere((day,prior)=>prior.outcome==MailOutcome.possible &&
          (dates.isEmpty || dates.contains(day)));
      continue;
    }
    final cancelled=no.hasMatch(m.text);
    final confirmed=yes.hasMatch(m.text) && !cancelled && !tentative.hasMatch(m.text) && !general.hasMatch(m.text);
    final directRequest=RegExp(r'\b(?:bist du verfügbar|sind sie verfügbar|hast du zeit|kannst du|können sie|könntest du|würdest du|wir suchen|wir brauchen|wir benötigen|zu vergeben|offene? schicht|freier? einsatz|schichtangebot|einsatzangebot|wir bieten|wir haben (?:einen|eine|noch)|are you (?:free|available)|can you work|would you be able|shift offer|open shift|we need|we are looking for)\b',caseSensitive:false);
    final explicitShiftHours=RegExp(r'\b(?:arbeitszeit(?:en)?|schichtzeit(?:en)?|einsatzzeit(?:en)?|schichtbeginn|einsatzbeginn|shift hours|working hours|shift time)\s*[:–-]',caseSensitive:false);
    final rejected=RegExp(r'\b(?:leider keine (?:freien )?(?:einsätze|schichten|stellen|jobs)|keine (?:freien )?(?:einsätze|schichten)|derzeit kein bedarf|aktuell kein bedarf|keine kapazitäten|no shifts available|no vacancies|not hiring|we have no shifts)\b',caseSensitive:false);
    final reply=RegExp(r'^\s*(?:re|aw|fw|fwd|wg):',caseSensitive:false).hasMatch(m.subject);
    final actualOffer=work.hasMatch(m.text) &&
        (directRequest.hasMatch(m.current)||explicitShiftHours.hasMatch(m.current)&&shiftDate.hasMatch(m.text)||!reply&&offer.hasMatch(m.subject)&&explicitShiftHours.hasMatch(m.current)) &&
        !general.hasMatch(m.text)&&!rejected.hasMatch(m.current) &&
        timeMarker.hasMatch(m.current)&&dates.any((d)=>ShiftMail(m,d,MailOutcome.possible).hasConcreteHours);
    if(existing==null && (!work.hasMatch(m.text)||dates.isEmpty||(!confirmed&&!actualOffer)))continue;
    if(existing!=null && !cancelled && !confirmed && !actualOffer){
      for(final d in existing.keys.toList()){
        final prior=existing[d]!;
        existing[d]=ShiftMail(m,d,prior.outcome,offer:prior.offer);
      }
      continue;
    }
    final entries=threads.putIfAbsent(m.thread,()=>{});
    final relevant=dates.isNotEmpty?dates:entries.keys.toSet();
    for(final d in relevant){
      final previous=entries[d];
      if(cancelled && previous==null)continue;
      if(!cancelled&&!confirmed&&(!actualOffer||!ShiftMail(m,d,MailOutcome.possible).hasConcreteHours))continue;
      if(dates.isEmpty && previous==null)continue;
      final outcome=cancelled?MailOutcome.cancelled:confirmed?MailOutcome.confirmed:previous?.outcome==MailOutcome.confirmed?MailOutcome.confirmed:MailOutcome.possible;
      final source=(actualOffer&&ShiftMail(m,d,MailOutcome.possible).hasConcreteHours)||previous==null?m:previous.offer;
      entries[d]=ShiftMail(m,d,outcome,offer:source);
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

import 'package:flutter_test/flutter_test.dart';
import 'package:life/calendar_mail.dart';

void main(){
  const subject='Aushilfe für Veranstaltung am 19. Dezember';
  InboxMail mail(String body,{String title='AW: $subject',int hour=12,String account='a@example.org'})=>
    InboxMail(account,'hotel@example.org','Hotel',title,body,DateTime(2026,12,16,hour));
  const signature='Mit freundlichen Grüßen\r\nRestaurant\r\nÖffnungszeiten: Mittwoch - Samstag 17 – 23 Uhr\r\n\r\nKüchenzeiten: Mittwoch – Samstag 17:00 – 21:00 Uhr';
  final rejection=mail('Vielen Dank für Ihr Interesse an einer Mitarbeit.\r\nLeider haben wir aktuell keinen zusätzlichen Personalbedarf.\r\n\r\n$signature\r\nVon: Applicant\r\nWir suchen eine Aushilfe 17:00 – 23:00 Uhr.');
  const request='Wir suchen eine Aushilfe von 17:00 – 23:00 Uhr.';
  test('Hotel staffing rejection and kitchen hours are not an offer',(){
    expect(classifyMail([rejection]),isEmpty);
    expect(classifyMail([mail('Wir haben eine Veranstaltung, aber keinen zusätzlichen Personalbedarf. 17:00 – 23:00 Uhr')]),isEmpty);
    expect(classifyMail([mail('Wir haben eine Veranstaltung.\n\n$signature')]),isEmpty);
  });
  test('Rejection clears only the earlier tentative offer for the same mailbox',(){
    final prior=mail(request,title:subject,hour:9);
    final other=mail(request,title:subject,hour:10,account:'b@example.org');
    expect(classifyMail([prior]).single.outcome,MailOutcome.possible);
    expect(classifyMail([prior,rejection]),isEmpty);
    expect(classifyMail([prior,other,rejection]).single.mail,other);
    expect(classifyMail([mail('Du bist gebucht.',hour:8),rejection]).single.outcome,MailOutcome.confirmed);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:life/shift_tools.dart';

void main() {
  test('Results ignore cancelled and unrelated shifts, completed wins', () {
    final shifts = [
      {'date':'a','status':'Cancelled'},
      {'date':'b','status':'Planned'},
    ];
    expect(automatic('a',shifts),Outcome.empty);
    expect(automatic('b',shifts),Outcome.possible);
    shifts.add({'date':'b','status':'Completed'});
    expect(automatic('b',shifts),Outcome.sure);
    expect(Outcome.uni.color.toARGB32(),0xff000000);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/services/itinerary/departure_todo.dart';
import 'package:vault_trip/services/schema/day_body.dart';

const _line = '- [ ] 出門：甲 #出門 📅 2027-03-12 ⏰ 2027-03-12 14:30 JST';
final _day = DateTime(2027, 3, 12);

({int? index, bool unmatched}) _find(
  String todos, {
  String title = '甲',
  DateTime? date,
  bool noDate = false,
}) {
  final found = findDeparture(
    DayBody.parse(todos),
    title: title,
    date: noDate ? null : date ?? _day,
  );
  return (index: found.match?.index, unmatched: found.unmatched);
}

void main() {
  test('待辦文字', () => expect(departureTodoText('甲'), '出門：甲 #出門'));

  test('完全對得上', () {
    expect(_find('- [ ] 買票\n$_line'), (index: 1, unmatched: false));
    expect(
      _find(
        '- [ ] 出門：晚餐 [[景點#乙]] #出門 📅 2027-03-12 ⏰ 2027-03-12 18:00',
        title: '晚餐 [[景點#乙]]',
      ),
      (index: 0, unmatched: false),
    );
  });

  test('對不上就不動；那天有別的出門提醒時要提示', () {
    expect(_find(_line, title: '改過名'), (index: null, unmatched: true));
    expect(_find('$_line\n$_line'), (index: null, unmatched: true));
    expect(_find('- [ ] 出門：甲 #出門 📅 2027-03-12'), (
      index: null,
      unmatched: true,
    ));
  });

  test('已完成、別天的、沒有日期的都不算', () {
    expect(_find(_line.replaceFirst('[ ]', '[x]')), (
      index: null,
      unmatched: false,
    ));
    expect(_find(_line, date: DateTime(2027, 3, 13)), (
      index: null,
      unmatched: false,
    ));
    expect(_find(_line, noDate: true), (index: null, unmatched: false));
    expect(_find('- [ ] 買票 📅 2027-03-12'), (index: null, unmatched: false));
  });

  group('改日期', () {
    String move(String line, DateTime to) =>
        moveDeparture(DayBody.parse(line), 0, from: _day, to: to).toText();

    test('提前時間、時區、子項目不變', () {
      expect(
        move('$_line\n  - 帶傘', DateTime(2027, 3, 14)),
        '- [ ] 出門：甲 #出門 📅 2027-03-14 ⏰ 2027-03-14 14:30 JST\n  - 帶傘',
      );
    });

    test('前一晚的提醒、往前移、跨月', () {
      const night = '- [ ] 出門：甲 #出門 📅 2027-03-12 ⏰ 2027-03-11 23:30';
      expect(
        move(night, DateTime(2027, 3, 1)),
        '- [ ] 出門：甲 #出門 📅 2027-03-01 ⏰ 2027-02-28 23:30',
      );
    });
  });
}

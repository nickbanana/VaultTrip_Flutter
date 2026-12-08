import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/day_time.dart';
import 'package:vault_trip/services/schema/day_timeline.dart';

TimeRange _t(String start, [String? end]) {
  ClockTime c(String s) {
    final p = s.split(':');
    return ClockTime.hm(int.parse(p[0]), int.parse(p[1]));
  }

  return TimeRange(c(start), end == null ? null : c(end));
}

TimelineEvent _e(int index, String start, [String? end]) =>
    TimelineEvent(index, _t(start, end));

/// (index, column, columns)
List<(int, int, int)> _layout(List<TimelineEvent> events) => [
  for (final s in layoutTimeline(events)) (s.event.index, s.column, s.columns),
];

void main() {
  group('TimelineEvent', () {
    test('沒有結束時間或時長 0：畫 30 分鐘', () {
      expect(_e(0, '09:00').endMinutes, 9 * 60 + 30);
      expect(_e(0, '09:00', '09:00').endMinutes, 9 * 60 + 30);
      expect(_e(0, '09:00', '10:30').endMinutes, 10 * 60 + 30);
    });

    test('跨午夜畫到 24:00；最晚 24:00', () {
      expect(_e(0, '23:00', '01:00').endMinutes, 24 * 60);
      expect(_e(0, '23:50').endMinutes, 24 * 60);
      expect(_e(0, '22:00', '24:00').endMinutes, 24 * 60);
    });
  });

  group('layoutTimeline', () {
    test('沒有重疊：各自一欄', () {
      expect(_layout([_e(0, '09:00', '10:00'), _e(1, '11:00', '12:00')]), [
        (0, 0, 1),
        (1, 0, 1),
      ]);
    });

    test('頭尾相接不算重疊', () {
      expect(_layout([_e(0, '09:00', '10:00'), _e(1, '10:00', '11:00')]), [
        (0, 0, 1),
        (1, 0, 1),
      ]);
    });

    test('重疊並排：兩欄', () {
      expect(_layout([_e(0, '09:00', '10:30'), _e(1, '10:00', '11:00')]), [
        (0, 0, 2),
        (1, 1, 2),
      ]);
    });

    test('沒有結束時間的以 30 分鐘計算重疊', () {
      expect(_layout([_e(0, '09:00'), _e(1, '09:20')]), [(0, 0, 2), (1, 1, 2)]);
      expect(_layout([_e(0, '09:00'), _e(1, '09:30')]), [(0, 0, 1), (1, 0, 1)]);
    });

    test('三個同時：三欄', () {
      expect(
        _layout([
          _e(0, '09:00', '10:00'),
          _e(1, '09:00', '10:00'),
          _e(2, '09:30', '10:30'),
        ]),
        [(0, 0, 3), (1, 1, 3), (2, 2, 3)],
      );
    });

    test('連鎖重疊算同一群，空出來的欄位會重用', () {
      // A、B 重疊；B、C 重疊；A、C 不重疊：C 回到第一欄，整群共兩欄
      expect(
        _layout([
          _e(0, '09:00', '10:00'),
          _e(1, '09:30', '11:00'),
          _e(2, '10:00', '11:30'),
        ]),
        [(0, 0, 2), (1, 1, 2), (2, 0, 2)],
      );
    });

    test('不同群互不影響欄數；回傳依開始時間排序，與輸入順序無關', () {
      expect(
        _layout([
          _e(2, '13:00', '14:00'),
          _e(1, '09:30', '10:30'),
          _e(0, '09:00', '10:00'),
        ]),
        [(0, 0, 2), (1, 1, 2), (2, 0, 1)],
      );
    });

    test('包含：長的在第一欄，短的並排', () {
      expect(_layout([_e(0, '09:00', '12:00'), _e(1, '10:00', '11:00')]), [
        (0, 0, 2),
        (1, 1, 2),
      ]);
    });

    test('沒有項目', () {
      expect(layoutTimeline(const []), isEmpty);
    });
  });

  group('單日內容', () {
    final body = DayBody.parse(
      '- 10:00-11:00 [[list#淺草寺|淺草寺]]\n'
      '  - 子項目\n'
      '- 全日項目\n'
      '\n'
      '| 表 |\n|---|\n'
      '\n'
      '- 09:00 早餐\n'
      '- 另一個全日\n',
    );

    test('有行首時間的最上層項目', () {
      expect([for (final e in timelineEventsOf(body)) e.index], [0, 4]);
    });

    test('子項目的時間不上時間軸', () {
      final nested = DayBody.parse('- 父\n  - 09:00 子');
      expect(timelineEventsOf(nested), isEmpty);
    });

    test('全日內容：沒有時間的最上層單位，依原本順序；原文不是項目', () {
      final units = allDayUnitsOf(body);
      expect(
        [for (final u in units) (u.index, u.isItem)],
        [(2, true), (3, false), (5, true)],
      );
      expect(units[1].markdown, '| 表 |\n|---|');
    });

    test('全日項目連同子項目；全部都有時間就沒有', () {
      final units = allDayUnitsOf(DayBody.parse('- a\n- b\n  - b1'));
      expect([for (final u in units) u.markdown], ['- a', '- b\n  - b1']);
      expect(allDayUnitsOf(DayBody.parse('- 09:00 a')), isEmpty);
    });

    test('單位的 Markdown 包含子項目', () {
      expect(
        unitMarkdownOf(body, 0),
        '- 10:00-11:00 [[list#淺草寺|淺草寺]]\n  - 子項目',
      );
    });
  });

  group('plainEventTitle', () {
    test('wikilink 用別名，沒有別名取 # 或 / 之後', () {
      expect(plainEventTitle('[[list#淺草寺|淺草寺]]'), '淺草寺');
      expect(plainEventTitle('[[list#甲飯店]]'), '甲飯店');
      expect(plainEventTitle('[[住宿/甲飯店]]'), '甲飯店');
      expect(plainEventTitle('去 [[A]] 然後 [[B|乙]]'), '去 A 然後 乙');
    });

    test('Markdown 連結、粗體、行內程式碼；底線保留', () {
      expect(plainEventTitle('**午餐** [菜單](https://x.test) `a`'), '午餐 菜單 a');
      expect(plainEventTitle('my_file'), 'my_file');
    });

    test('空白收斂', () {
      expect(plainEventTitle('  吃   飯 '), '吃 飯');
      expect(plainEventTitle(''), '');
    });
  });

  group('minutesAtOffset', () {
    int at(double offset, {int startHour = 9}) =>
        minutesAtOffset(offset: offset, startHour: startHour, hourHeight: 56);

    test('從起始整點往下換算，向下取整到 15 分鐘', () {
      expect(at(0), 9 * 60);
      expect(at(14), 9 * 60 + 15);
      expect(at(13.9), 9 * 60);
      expect(at(56), 10 * 60);
      expect(at(56 * 1.5), 10 * 60 + 30);
    });

    test('起始整點之前（負的位置）與一天的邊界', () {
      expect(at(-20), 8 * 60 + 30);
      expect(at(-56 * 20), 0);
      expect(at(56 * 20, startHour: 9), 24 * 60 - 15);
    });
  });

  group('DayBody.lastUnitStart', () {
    test('最後一個最上層單位；在它之後新增的項目是最上層', () {
      final body = DayBody.parse('- a\n- b\n  - b1');
      expect(body.lastUnitStart, 1);
      final next = body.insertItemAfter(body.lastUnitStart, '新');
      expect(next.toText(), '- a\n- b\n  - b1\n- 新');
      expect(DayBody.parse('').lastUnitStart, isNull);
      expect(DayBody.parse('| 表 |\n|---|').lastUnitStart, 0);
    });
  });
  group('movedRange', () {
    test('平移並保持時長', () {
      expect(movedRange(_t('09:00', '10:30'), 11 * 60), _t('11:00', '12:30'));
    });
    test('沒有結束時間只換開始', () {
      expect(movedRange(_t('09:00'), 8 * 60 + 15), _t('08:15'));
    });
    test('限制在當天內：結束最晚 24:00，沒有結束的最晚 23:30', () {
      expect(
        movedRange(_t('09:00', '10:00'), 23 * 60 + 30),
        _t('23:00', '24:00'),
      );
      expect(movedRange(_t('09:00', '10:00'), -30), _t('00:00', '01:00'));
      expect(movedRange(_t('09:00'), 23 * 60 + 45), _t('23:30'));
    });
    test('跨午夜不能移動', () {
      expect(movedRange(_t('23:00', '01:00'), 600), isNull);
    });
  });
  group('resizedRange', () {
    test('改結束時間，開始不變', () {
      expect(resizedRange(_t('09:00', '10:00'), 11 * 60), _t('09:00', '11:00'));
    });
    test('沒有結束時間的項目會得到結束時間', () {
      expect(resizedRange(_t('09:00'), 10 * 60 + 30), _t('09:00', '10:30'));
    });
    test('至少 15 分鐘、最晚 24:00', () {
      expect(resizedRange(_t('09:00', '10:00'), 8 * 60), _t('09:00', '09:15'));
      expect(resizedRange(_t('23:00', '23:30'), 30 * 60), _t('23:00', '24:00'));
      expect(resizedRange(_t('23:55'), 0), _t('23:55', '24:00'));
    });
    test('跨午夜不能調整', () {
      expect(resizedRange(_t('23:00', '01:00'), 24 * 60), isNull);
    });
  });
}

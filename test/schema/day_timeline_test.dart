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

    test('全日內容：沒有時間的最上層單位，依原本順序，原文前後空一行', () {
      expect(allDayMarkdownOf(body), '- 全日項目\n\n| 表 |\n|---|\n\n- 另一個全日');
    });

    test('項目之間不空行；全部都有時間就是空字串', () {
      expect(
        allDayMarkdownOf(DayBody.parse('- a\n- b\n  - b1')),
        '- a\n- b\n  - b1',
      );
      expect(allDayMarkdownOf(DayBody.parse('- 09:00 a')), '');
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
}

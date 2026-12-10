import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/todo_list.dart';

DateTime t(int y, int m, int d, int h, int mi) => DateTime(y, m, d, h, mi);

Todo parse(String line) => todosOf(DayBody.parse(line)).single;

String set(String text, DateTime? reminder) =>
    setTodoReminder(DayBody.parse(text), 0, reminder).toText();

void main() {
  group('解析 ⏰', () {
    test('日期與時間；內容不含提醒記號', () {
      final todo = parse('- [ ] 買 Suica ⏰ 2025-10-16 08:30');
      expect(todo.reminder, t(2025, 10, 16, 8, 30));
      expect(todo.text, '買 Suica');
      expect(todo.hasDates, isFalse); // 提醒不是開始日或截止日
    });

    test('和開始日、截止日一起；順序不拘', () {
      final a = parse(
        '- [ ] 訂餐廳 🛫 2025-10-01 📅 2025-10-10 ⏰ 2025-10-09 21:00',
      );
      expect(a.start, DateTime(2025, 10, 1));
      expect(a.due, DateTime(2025, 10, 10));
      expect(a.reminder, t(2025, 10, 9, 21, 0));
      expect(a.text, '訂餐廳');
      final b = parse('- [ ] 訂餐廳 ⏰ 2025-10-09 21:00 📅 2025-10-10');
      expect(b.reminder, t(2025, 10, 9, 21, 0));
      expect(b.due, DateTime(2025, 10, 10));
      expect(b.text, '訂餐廳');
    });

    test('寬鬆：不補零、全形冒號、符號後有變體符號', () {
      expect(parse('- [ ] 甲 ⏰ 2025-1-5 9:05').reminder, t(2025, 1, 5, 9, 5));
      expect(
        parse('- [ ] 甲 ⏰ 2025-10-16 08：30').reminder,
        t(2025, 10, 16, 8, 30),
      );
      expect(
        parse('- [ ] 甲 ⏰️ 2025-10-16 08:30').reminder,
        t(2025, 10, 16, 8, 30),
      );
    });

    test('只寫日期：預設 09:00', () {
      final todo = parse('- [ ] 甲 ⏰ 2025-10-16');
      expect(todo.reminder, t(2025, 10, 16, 9, 0));
      expect(todo.text, '甲');
    });

    test('不合法的日期或時間：沒有提醒，但記號仍不算在內容裡', () {
      for (final bad in [
        '⏰ 2025-02-30 08:00',
        '⏰ 2025-10-16 25:00',
        '⏰ 2025-10-16 08:60',
      ]) {
        final todo = parse('- [ ] 甲 $bad');
        expect(todo.reminder, isNull, reason: bad);
        expect(todo.text, '甲', reason: bad);
      }
    });

    test('沒有 ⏰：沒有提醒', () {
      expect(parse('- [ ] 甲 📅 2025-10-16').reminder, isNull);
    });
  });

  group('setTodoReminder', () {
    test('沒有提醒：加在行尾', () {
      expect(
        set('- [ ] 買 Suica', t(2025, 10, 16, 8, 30)),
        '- [ ] 買 Suica ⏰ 2025-10-16 08:30',
      );
      expect(
        set('- [ ] 訂餐廳 📅 2025-10-10', t(2025, 10, 9, 21, 0)),
        '- [ ] 訂餐廳 📅 2025-10-10 ⏰ 2025-10-09 21:00',
      );
    });

    test('已有提醒：只換日期與時間，前後文字原樣', () {
      expect(
        set('- [ ] 甲 ⏰ 2025-10-16 08:30 📅 2025-10-18', t(2025, 10, 17, 7, 0)),
        '- [ ] 甲 ⏰ 2025-10-17 07:00 📅 2025-10-18',
      );
      // 符號後的變體符號保留
      expect(
        set('- [ ] 甲 ⏰️ 2025-10-16 08:30', t(2025, 10, 17, 7, 0)),
        '- [ ] 甲 ⏰️ 2025-10-17 07:00',
      );
    });

    test('清除：連同前面的空白一起拿掉，其餘不動', () {
      expect(
        set('- [ ] 甲 📅 2025-10-18 ⏰ 2025-10-16 08:30', null),
        '- [ ] 甲 📅 2025-10-18',
      );
      expect(set('- [ ] 甲', null), '- [ ] 甲');
    });

    test('值和現有相同：不改（原本只寫日期的記號不會被改寫）', () {
      const text = '- [ ] 甲 ⏰ 2025-10-16';
      expect(set(text, t(2025, 10, 16, 9, 0)), text);
      const full = '- [ ] 甲 ⏰ 2025-10-16 8:30';
      expect(set(full, t(2025, 10, 16, 8, 30)), full);
    });

    test('秒與毫秒被忽略', () {
      expect(
        set('- [ ] 甲', DateTime(2025, 10, 16, 8, 30, 45, 123)),
        '- [ ] 甲 ⏰ 2025-10-16 08:30',
      );
    });

    test('完成狀態、子項目、其他行原樣', () {
      final result = setTodoReminder(
        DayBody.parse('- [x] 甲\n  - 子項目\n- [ ] 乙\n'),
        0,
        t(2025, 10, 16, 8, 30),
      ).toText();
      expect(result, '- [x] 甲 ⏰ 2025-10-16 08:30\n  - 子項目\n- [ ] 乙\n');
    });
  });

  group('和日期、內容一起改', () {
    test('之後才加日期：開始日、截止日放在提醒之前', () {
      var body = DayBody.parse('- [ ] 甲 ⏰ 2025-10-16 08:30');
      body = setTodoDates(
        body,
        0,
        start: DateTime(2025, 10, 1),
        due: DateTime(2025, 10, 18),
      );
      expect(
        body.toText(),
        '- [ ] 甲 🛫 2025-10-01 📅 2025-10-18 ⏰ 2025-10-16 08:30',
      );
    });

    test('改內容：提醒記號保留', () {
      final body = setTodoText(
        DayBody.parse('- [ ] 甲 📅 2025-10-18 ⏰ 2025-10-16 08:30'),
        0,
        '乙',
      );
      expect(body.toText(), '- [ ] 乙 📅 2025-10-18 ⏰ 2025-10-16 08:30');
    });

    test('新增待辦時帶提醒', () {
      final r = addTodo(
        DayBody.parse(''),
        '買票',
        due: DateTime(2025, 10, 18),
        reminder: t(2025, 10, 17, 9, 0),
      );
      expect(r.body.toText(), '- [ ] 買票 📅 2025-10-18 ⏰ 2025-10-17 09:00');
    });

    test('勾選：只動方括號', () {
      final body = setTodoDone(
        DayBody.parse('- [ ] 甲 ⏰ 2025-10-16 08:30'),
        0,
        true,
      );
      expect(body.toText(), '- [x] 甲 ⏰ 2025-10-16 08:30');
    });
  });
}

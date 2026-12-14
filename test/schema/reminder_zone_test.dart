import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/services/itinerary/note_todos.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/services/reminders/reminder_payload.dart';
import 'package:vault_trip/services/reminders/reminder_plan.dart';
import 'package:vault_trip/services/reminders/reminder_time.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/todo_list.dart';
import 'package:vault_trip/widgets/itinerary/todo_section.dart';

Todo parse(String line) => todosOf(DayBody.parse(line)).single;

void main() {
  group('解析時區', () {
    test('JST 與「日本時間」都認得，內容不含時區字樣', () {
      for (final z in ['JST', 'jst', '日本時間']) {
        final t = parse('- [ ] 訂票 ⏰ 2027-01-25 10:00 $z');
        expect(t.reminder, DateTime(2027, 1, 25, 10));
        expect(t.reminderZone, 'Asia/Tokyo', reason: z);
        expect(t.text, '訂票', reason: z);
      }
    });

    test('沒標時區是 null；時區後面接別的字不算', () {
      expect(parse('- [ ] 甲 ⏰ 2027-01-25 10:00').reminderZone, isNull);
      final t = parse('- [ ] 甲 ⏰ 2027-01-25 10:00 JSTX');
      expect(t.reminderZone, isNull);
    });
  });

  group('改寫時區', () {
    String set(String text, DateTime? r, {String? zone}) =>
        setTodoReminder(DayBody.parse(text), 0, r, zone: zone).toText();

    test('新增與換成日本時間', () {
      final r = DateTime(2027, 1, 25, 10);
      expect(
        set('- [ ] 甲', r, zone: 'Asia/Tokyo'),
        '- [ ] 甲 ⏰ 2027-01-25 10:00 JST',
      );
      expect(
        set('- [ ] 甲 ⏰ 2027-01-25 10:00', r, zone: 'Asia/Tokyo'),
        '- [ ] 甲 ⏰ 2027-01-25 10:00 JST',
      );
    });

    test('改回手機時區會拿掉標記；相同就原文不動', () {
      final r = DateTime(2027, 1, 25, 10);
      expect(
        set('- [ ] 甲 ⏰ 2027-01-25 10:00 JST', r),
        '- [ ] 甲 ⏰ 2027-01-25 10:00',
      );
      const same = '- [ ] 甲 ⏰ 2027-01-25 10:00 日本時間';
      expect(set(same, r, zone: 'Asia/Tokyo'), same);
    });

    test('清除提醒連時區一起清掉', () {
      expect(set('- [ ] 甲 ⏰ 2027-01-25 10:00 JST', null), '- [ ] 甲');
    });
  });

  group('排程', () {
    NoteTodo nt(String text, DateTime at, String? zone) => NoteTodo(
      ItineraryNote(filePath: 'a.md', title: 'A', data: {}),
      Todo(
        index: 0,
        line: '- [ ] $text',
        done: false,
        text: text,
        start: null,
        due: null,
        reminder: at,
        reminderZone: zone,
      ),
    );

    test('用該時區判斷是否已過：日本 10:00 = UTC 01:00', () {
      final now = DateTime.utc(2027, 1, 25, 0, 30);
      final plan = planReminders([
        nt('日本', DateTime(2027, 1, 25, 10), 'Asia/Tokyo'),
      ], now);
      expect(plan.single.zone, 'Asia/Tokyo');
      expect(
        planReminders([
          nt('日本', DateTime(2027, 1, 25, 10), 'Asia/Tokyo'),
        ], DateTime.utc(2027, 1, 25, 1, 30)),
        isEmpty,
      );
    });

    test('依真正的時間點排序', () {
      final plan = planReminders([
        nt('台灣 09:30', DateTime(2027, 1, 25, 9, 30), 'Asia/Taipei'),
        nt('日本 10:00', DateTime(2027, 1, 25, 10), 'Asia/Tokyo'),
      ], DateTime.utc(2027, 1, 1));
      expect(plan.map((p) => p.title), ['日本 10:00', '台灣 09:30']);
    });

    test('時區不同就是不同的提醒；payload 帶得回時區', () {
      final at = DateTime(2027, 1, 25, 10);
      final p = decodeReminderPayload(
        encodeReminderPayload('a.md', at, zone: 'Asia/Tokyo'),
      )!;
      expect(p.zone, 'Asia/Tokyo');
      expect(
        decodeReminderPayload(encodeReminderPayload('a.md', at))!.zone,
        isNull,
      );
      PlannedReminder r(String? z) => PlannedReminder(
        id: 1,
        at: at,
        zone: z,
        title: 't',
        body: 'b',
        payload: 'a.md',
      );
      expect(r('Asia/Tokyo') == r(null), isFalse);
    });
  });

  group('顯示', () {
    test('日本時間附上台灣時間；跨日時連日期一起', () {
      expect(
        reminderText(DateTime(2027, 1, 25, 10), zone: 'Asia/Tokyo'),
        '1/25 10:00 JST（台灣 09:00）',
      );
      expect(
        reminderText(DateTime(2027, 1, 25, 0, 30), zone: 'Asia/Tokyo'),
        '1/25 00:30 JST（台灣 1/24 23:30）',
      );
      expect(reminderText(DateTime(2027, 1, 25, 10)), '1/25 10:00');
    });

    test('換算', () {
      expect(
        toHomeWallTime(DateTime(2027, 1, 25, 10), 'Asia/Tokyo'),
        DateTime(2027, 1, 25, 9),
      );
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/services/itinerary/note_todos.dart';
import 'package:vault_trip/services/reminders/reminder_plan.dart';
import 'package:vault_trip/services/schema/todo_list.dart';

class FakeScheduler implements ReminderScheduler {
  final Map<int, PlannedReminder> store = {};
  final List<String> log = [];

  @override
  Future<List<PlannedReminder>> pending() async => store.values.toList();

  @override
  Future<void> schedule(PlannedReminder r) async {
    log.add('schedule ${r.id}');
    store[r.id] = r;
  }

  @override
  Future<void> cancel(int id) async {
    log.add('cancel $id');
    store.remove(id);
  }
}

ItineraryNote note(String path, String title) =>
    ItineraryNote(filePath: path, title: title, data: const {});

NoteTodo todo(
  ItineraryNote n,
  String text, {
  DateTime? reminder,
  bool done = false,
}) => NoteTodo(
  n,
  Todo(
    index: 0,
    line: '- [ ] $text',
    done: done,
    text: text,
    start: null,
    due: null,
    reminder: reminder,
  ),
);

void main() {
  final now = DateTime(2025, 10, 15, 12, 0);
  final a = note('a.md', '東京');
  final b = note('b.md', '大阪');

  group('planReminders', () {
    test('只留未完成、有提醒、時間在現在之後的，依時間排序', () {
      final plan = planReminders([
        todo(a, '晚', reminder: DateTime(2025, 10, 20, 9)),
        todo(a, '早', reminder: DateTime(2025, 10, 16, 8, 30)),
        todo(a, '已過', reminder: DateTime(2025, 10, 14, 9)),
        todo(a, '剛好現在', reminder: now),
        todo(a, '已完成', reminder: DateTime(2025, 10, 17, 9), done: true),
        todo(a, '沒提醒'),
      ], now);
      expect(plan.map((r) => r.title), ['早', '晚']);
      expect(plan.first.body, '東京');
      expect(plan.first.payload, 'a.md');
      expect(plan.first.at, DateTime(2025, 10, 16, 8, 30));
    });

    test('編號穩定、為正的 31 位元；內容或時間不同則不同', () {
      final t = [todo(a, '買票', reminder: DateTime(2025, 10, 16, 9))];
      final p1 = planReminders(t, now).single;
      final p2 = planReminders(t, now).single;
      expect(p1.id, p2.id);
      expect(p1.id, inInclusiveRange(0, 0x7FFFFFFF));
      final other = planReminders([
        todo(a, '買票', reminder: DateTime(2025, 10, 16, 10)),
        todo(b, '買票', reminder: DateTime(2025, 10, 16, 9)),
        todo(a, '買車票', reminder: DateTime(2025, 10, 16, 9)),
      ], now);
      expect({p1.id, ...other.map((r) => r.id)}.length, 4);
    });

    test('同一份行程裡完全相同的待辦：編號不同', () {
      final plan = planReminders([
        todo(a, '買票', reminder: DateTime(2025, 10, 16, 9)),
        todo(a, '買票', reminder: DateTime(2025, 10, 16, 9)),
      ], now);
      expect(plan.length, 2);
      expect(plan[0].id, isNot(plan[1].id));
    });

    test('已完成或已過的同樣待辦，不影響其他相同待辦的編號', () {
      final at = DateTime(2025, 10, 16, 9);
      final one = planReminders([todo(a, '買票', reminder: at)], now).single;
      final two = planReminders([
        todo(a, '買票', reminder: at),
        todo(a, '買票', reminder: at),
      ], now);
      expect(two.first.id, one.id);
    });

    test('數量上限：取時間最近的', () {
      final plan = planReminders(
        [
          for (var i = 0; i < 5; i++)
            todo(a, '事$i', reminder: DateTime(2025, 10, 16 + 4 - i, 9)),
        ],
        now,
        limit: 3,
      );
      expect(plan.map((r) => r.title), ['事4', '事3', '事2']);
    });

    test('沒有內容的待辦用預設標題', () {
      final plan = planReminders([
        todo(a, '', reminder: DateTime(2025, 10, 16, 9)),
      ], now);
      expect(plan.single.title, '待辦提醒');
    });
  });

  group('reconcileReminders', () {
    final r1 = PlannedReminder(
      id: 1,
      at: DateTime(2025, 10, 16, 9),
      title: '甲',
      body: '東京',
      payload: 'a.md',
    );
    final r2 = PlannedReminder(
      id: 2,
      at: DateTime(2025, 10, 17, 9),
      title: '乙',
      body: '東京',
      payload: 'a.md',
    );

    test('空的排程器：全部排上', () async {
      final s = FakeScheduler();
      final diff = await reconcileReminders(s, [r1, r2]);
      expect(diff.schedule, [r1, r2]);
      expect(diff.cancel, isEmpty);
      expect(s.store.keys, unorderedEquals([1, 2]));
    });

    test('已經一致：什麼都不做', () async {
      final s = FakeScheduler()..store.addAll({1: r1, 2: r2});
      final diff = await reconcileReminders(s, [r1, r2]);
      expect(diff.isEmpty, isTrue);
      expect(s.log, isEmpty);
    });

    test('不再需要的取消、新的補上、內容變了的重排', () async {
      final changed = PlannedReminder(
        id: 1,
        at: DateTime(2025, 10, 16, 10),
        title: '甲',
        body: '東京',
        payload: 'a.md',
      );
      final r3 = PlannedReminder(
        id: 3,
        at: DateTime(2025, 10, 18, 9),
        title: '丙',
        body: '大阪',
        payload: 'b.md',
      );
      final s = FakeScheduler()..store.addAll({1: r1, 2: r2});
      final diff = await reconcileReminders(s, [changed, r3]);
      expect(diff.cancel, [2]);
      expect(diff.schedule, [changed, r3]);
      expect(s.store.values, unorderedEquals([changed, r3]));
    });

    test('desired 為空：全部取消；再對帳一次沒有動作', () async {
      final s = FakeScheduler()..store.addAll({1: r1, 2: r2});
      await reconcileReminders(s, const []);
      expect(s.store, isEmpty);
      expect((await reconcileReminders(s, const [])).isEmpty, isTrue);
    });
  });
}

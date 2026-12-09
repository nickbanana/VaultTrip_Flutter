import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/todo_list.dart';

DateTime d(int y, int m, int day) => DateTime(y, m, day);

void main() {
  _loaderTests();
  group('解析', () {
    test('核取方塊、內容、🛫 開始日、📅 截止日', () {
      final todos = todosOf(
        DayBody.parse(
          '- [ ] 訂晚餐 📅 2025-10-18\n'
          '- [x] 買 Suica 🛫 2025-10-15 📅 2025-10-18\n'
          '- [X] 辦網卡\n'
          '- [ ] 🛫 2025-10-01 先寫在前面\n'
          '- 一般項目\n'
          '  - [ ] 子待辦不算\n'
          '[ ] 沒有 bullet\n',
        ),
      );
      expect(todos.map((t) => t.index), [0, 1, 2, 3]);
      expect(todos[0].text, '訂晚餐');
      expect(todos[0].done, isFalse);
      expect(todos[0].due, d(2025, 10, 18));
      expect(todos[0].start, isNull);
      expect(todos[1].done, isTrue);
      expect(todos[1].start, d(2025, 10, 15));
      expect(todos[1].text, '買 Suica');
      expect(todos[2].done, isTrue);
      expect(todos[2].hasDates, isFalse);
      expect(todos[3].text, '先寫在前面');
      expect(todos[3].start, d(2025, 10, 1));
    });

    test('寬鬆：日期不補零、📅 後有變體符號、不合法的日期當沒有', () {
      final todos = todosOf(
        DayBody.parse('- [ ] a 📅️ 2025-1-5\n- [ ] b 📅 2025-02-30\n'),
      );
      expect(todos[0].due, d(2025, 1, 5));
      expect(todos[0].text, 'a');
      expect(todos[1].due, isNull);
    });
  });

  group('涵蓋日期與分組', () {
    Todo todo(String line) => todosOf(DayBody.parse(line)).single;

    test('只有截止日或只有開始日是單日；兩個是含頭尾的範圍', () {
      final due = todo('- [ ] a 📅 2025-10-18');
      expect(due.coversDay(d(2025, 10, 18)), isTrue);
      expect(due.coversDay(d(2025, 10, 17)), isFalse);
      final range = todo('- [ ] a 🛫 2025-10-15 📅 2025-10-18');
      expect(range.coversDay(d(2025, 10, 15)), isTrue);
      expect(range.coversDay(d(2025, 10, 17)), isTrue);
      expect(range.coversDay(d(2025, 10, 19)), isFalse);
      expect(todo('- [ ] a').coversDay(d(2025, 10, 18)), isFalse);
    });

    test('分組：進行中／逾期／還沒到／沒有日期／已完成', () {
      final today = d(2025, 10, 17);
      expect(
        todo('- [ ] a 🛫 2025-10-15 📅 2025-10-18').bucketOf(today),
        TodoBucket.current,
      );
      expect(todo('- [ ] a 📅 2025-10-10').bucketOf(today), TodoBucket.current);
      expect(todo('- [ ] a 📅 2025-10-10').isOverdue(today), isTrue);
      expect(
        todo('- [ ] a 📅 2025-10-20').bucketOf(today),
        TodoBucket.upcoming,
      );
      expect(todo('- [ ] a 🛫 2025-10-01').bucketOf(today), TodoBucket.current);
      expect(
        todo('- [ ] a 🛫 2025-10-30').bucketOf(today),
        TodoBucket.upcoming,
      );
      expect(todo('- [ ] a').bucketOf(today), TodoBucket.undated);
      expect(todo('- [x] a 📅 2025-10-10').bucketOf(today), TodoBucket.done);
      expect(todo('- [x] a 📅 2025-10-10').isOverdue(today), isFalse);
    });
  });

  group('保真改寫', () {
    String edit(String text, DayBody Function(DayBody) f) =>
        f(DayBody.parse(text)).toText();

    test('勾選只動方括號裡的字元', () {
      const t = '- [ ] 訂晚餐 📅 2025-10-18\n\n- [ ] 其他\n';
      expect(
        edit(t, (b) => setTodoDone(b, 0, true)),
        '- [x] 訂晚餐 📅 2025-10-18\n\n- [ ] 其他\n',
      );
      expect(edit('- [X] a\n', (b) => setTodoDone(b, 0, true)), '- [X] a\n');
      expect(edit('- [x] a\n', (b) => setTodoDone(b, 0, false)), '- [ ] a\n');
    });

    test('改內容：日期與核取方塊原樣', () {
      expect(
        edit(
          '* [ ] 舊 🛫 2025-10-15 📅 2025-10-18\n',
          (b) => setTodoText(b, 0, '新內容'),
        ),
        '* [ ] 新內容 🛫 2025-10-15 📅 2025-10-18\n',
      );
      expect(
        edit('- [ ] 🛫 2025-10-15 舊\n', (b) => setTodoText(b, 0, '新')),
        '- [ ] 🛫 2025-10-15 新\n',
      );
      expect(edit('- [ ] \n', (b) => setTodoText(b, 0, '新')), '- [ ] 新\n');
      expect(edit('- [ ] 舊\n', (b) => setTodoText(b, 0, '舊')), '- [ ] 舊\n');
    });

    test('改日期：原有的只換日期，沒有的加在行尾，開始日在截止日之前', () {
      expect(
        edit(
          '- [ ] a 📅 2025-10-18\n',
          (b) => setTodoDates(b, 0, start: null, due: d(2025, 10, 20)),
        ),
        '- [ ] a 📅 2025-10-20\n',
      );
      expect(
        edit(
          '- [ ] a 📅 2025-10-18\n',
          (b) =>
              setTodoDates(b, 0, start: d(2025, 10, 15), due: d(2025, 10, 18)),
        ),
        '- [ ] a 🛫 2025-10-15 📅 2025-10-18\n',
      );
      expect(
        edit(
          '- [ ] a\n',
          (b) =>
              setTodoDates(b, 0, start: d(2025, 10, 15), due: d(2025, 10, 18)),
        ),
        '- [ ] a 🛫 2025-10-15 📅 2025-10-18\n',
      );
      expect(
        edit(
          '- [ ] a 🛫 2025-10-15 📅 2025-10-18\n',
          (b) => setTodoDates(b, 0, start: null, due: null),
        ),
        '- [ ] a\n',
      );
      // 寫法不同（沒補零）但日期相同：不動
      expect(
        edit(
          '- [ ] a 📅 2025-1-5\n',
          (b) => setTodoDates(b, 0, start: null, due: d(2025, 1, 5)),
        ),
        '- [ ] a 📅 2025-1-5\n',
      );
    });

    test('新增：接在最後、一定是最上層，並帶日期', () {
      final r = addTodo(
        DayBody.parse('- [ ] a\n  - 子\n'),
        '買票',
        due: d(2025, 10, 18),
      );
      expect(r.body.toText(), '- [ ] a\n  - 子\n- [ ] 買票 📅 2025-10-18\n');
      expect(r.index, 2);
      expect(addTodo(DayBody.parse(''), 'x').body.toText(), '- [ ] x');
    });

    test('刪除含子項目', () {
      expect(
        edit('- [ ] a\n  - 子\n- [ ] b\n', (b) => b.deleteUnit(0)),
        '- [ ] b\n',
      );
    });

    test('onTodo：那一行被改過就丟例外', () {
      final f = onTodo(0, '- [ ] 舊', (b, i) => setTodoDone(b, i, true));
      expect(
        () => f(DayBody.parse('- [ ] 新\n')),
        throwsA(isA<TodoChangedException>()),
      );
      expect(f(DayBody.parse('- [ ] 舊\n')).toText(), '- [x] 舊\n');
    });
  });

  group('updateTodoSection', () {
    final schema = SchemaLoader().parse(
      File('assets/schemas/trip_schema_v1.yml').readAsStringSync(),
    );
    const note =
        '# 行程\n\n## 📋 行程概要\n\n### 📆 2025/10/18（六）\n- 早餐\n\n'
        '## ✅ 待辦事項\n\n- [ ] 訂晚餐 📅 2025-10-18\n\n## 📎 備註\n\n手寫\n';

    test('只改待辦區塊，其餘逐字不變', () {
      final out = updateTodoSection(
        content: note,
        schema: schema,
        change: onTodo(
          0,
          '- [ ] 訂晚餐 📅 2025-10-18',
          (b, i) => setTodoDone(b, i, true),
        ),
      );
      expect(out, note.replaceFirst('- [ ] 訂晚餐', '- [x] 訂晚餐'));
    });

    test('新增進既有區塊；沒有區塊時 create 才會建立在檔案最後', () {
      final added = updateTodoSection(
        content: note,
        schema: schema,
        change: (b) => addTodo(b, '買票').body,
      );
      expect(
        added,
        note.replaceFirst('2025-10-18\n', '2025-10-18\n- [ ] 買票\n'),
      );

      const bare = '# 行程\n\n## 📋 行程概要\n\n### 📆 2025/10/18（六）\n- 早餐\n';
      expect(
        () => updateTodoSection(
          content: bare,
          schema: schema,
          change: (b) => addTodo(b, '買票').body,
        ),
        throwsA(isA<TodoSectionMissingException>()),
      );
      expect(
        updateTodoSection(
          content: bare,
          schema: schema,
          change: (b) => addTodo(b, '買票').body,
          create: true,
        ),
        '$bare\n## ✅ 待辦事項\n\n- [ ] 買票\n',
      );
    });

    test('schema 沒有待辦區塊：丟例外', () {
      final custom = SchemaLoader().parse(
        File(
          'assets/schemas/trip_schema_v1.yml',
        ).readAsStringSync().replaceFirst('        todos: true\n', ''),
      );
      expect(custom.itinerary.todoHeading, isNull);
      expect(
        () =>
            updateTodoSection(content: note, schema: custom, change: (b) => b),
        throwsA(isA<TodoSectionMissingException>()),
      );
    });
  });
}

/// schema 的待辦區塊（`todos: true`）
void _loaderTests() {
  String yml(String sections) =>
      '''
schema_version: 1
notes:
  itinerary:
    sections:
$sections
  place_list:
    sections:
      - heading: "景點"
        items: place_item
items:
  day_item:
    header: "### {年}/{月}/{日}"
    fields: []
  place_item:
    header: "### {景點名稱}"
    roles: { name: 景點名稱 }
    fields: []
''';
  const day = '      - heading: "行程"\n        items: day_item\n';

  group('schema 的待辦區塊', () {
    test('內建 schema 有待辦區塊', () {
      final schema = SchemaLoader().parse(
        File('assets/schemas/trip_schema_v1.yml').readAsStringSync(),
      );
      expect(schema.itinerary.todoHeading, '✅ 待辦事項');
      expect(schema.placeList.todoHeading, isNull);
    });

    test('不寫 todos 就沒有待辦區塊', () {
      expect(SchemaLoader().parse(yml(day)).itinerary.todoHeading, isNull);
    });

    test('不合法：不是布林、同時有 items、重複、景點清單', () {
      expect(
        () => SchemaLoader().parse(
          yml('$day      - heading: "待辦"\n        todos: yes please\n'),
        ),
        throwsFormatException,
      );
      expect(
        () => SchemaLoader().parse(
          yml(
            '      - heading: "行程"\n        items: day_item\n        todos: true\n',
          ),
        ),
        throwsFormatException,
      );
      expect(
        () => SchemaLoader().parse(
          yml(
            '$day      - heading: "待辦"\n        todos: true\n      - heading: "待辦2"\n        todos: true\n',
          ),
        ),
        throwsFormatException,
      );
    });
  });
}

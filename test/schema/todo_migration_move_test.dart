import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';
import 'package:vault_trip/services/schema/todo_list.dart';
import 'package:vault_trip/services/schema/todo_migration.dart';

final _schema = SchemaLoader().parse(
  File('assets/schemas/trip_schema_v1.yml').readAsStringSync(),
);

const _note =
    '# 行程\n\n## 📋 行程概要\n\n### 📆 2025/10/18（六）\n- [ ] 日行程裡的核取\n\n'
    '## ✅ 待辦事項\n\n- [ ] 原有的待辦 📅 2025-10-20\n\n'
    '## 🛍️ 購物/代購事項\n\n- [ ] 買藥妝\n  - 要買 A\n- [x] 買伴手禮 📅 2025-10-19\n- 一般項目\n\n'
    '## 📎 備註\n\n- [ ] 帶護照\n\n手寫\n';

Map<String, dynamic> _data(String content) =>
    (SchemaParser(_schema).parse(filePath: 'trip.md', content: content)
                as dynamic)
            .data
        as Map<String, dynamic>;

void main() {
  group('findMigratableTodos', () {
    test('待辦區塊以外的文字區塊裡最上層的核取項目；單日裡的不算', () {
      final found = findMigratableTodos(_data(_note), _schema);
      expect(found.map((c) => '${c.heading}:${c.todo.text}'), [
        '🛍️ 購物/代購事項:買藥妝',
        '🛍️ 購物/代購事項:買伴手禮',
        '📎 備註:帶護照',
      ]);
      expect(found.first.todo.children, 1);
    });

    test('schema 沒有待辦區塊：沒有候選', () {
      final custom = SchemaLoader().parse(
        File(
          'assets/schemas/trip_schema_v1.yml',
        ).readAsStringSync().replaceFirst('        todos: true\n', ''),
      );
      expect(findMigratableTodos(_data(_note), custom), isEmpty);
    });
  });

  group('moveTodosIntoTodoSection', () {
    final all = findMigratableTodos(_data(_note), _schema);

    test('搬走選到的項目（連子項目）到待辦區塊最後，其餘逐字不變', () {
      final out = moveTodosIntoTodoSection(
        content: _note,
        schema: _schema,
        moves: [all[0], all[2]], // 買藥妝、帶護照
      );
      expect(
        out,
        '# 行程\n\n## 📋 行程概要\n\n### 📆 2025/10/18（六）\n- [ ] 日行程裡的核取\n\n'
        '## ✅ 待辦事項\n\n- [ ] 原有的待辦 📅 2025-10-20\n- [ ] 買藥妝\n  - 要買 A\n- [ ] 帶護照\n\n'
        '## 🛍️ 購物/代購事項\n\n- [x] 買伴手禮 📅 2025-10-19\n- 一般項目\n\n'
        '## 📎 備註\n\n手寫\n',
      );
    });

    test('保留勾選狀態與日期；只替沒有日期的加上截止日', () {
      final out = moveTodosIntoTodoSection(
        content: _note,
        schema: _schema,
        moves: [all[0], all[1]],
        due: DateTime(2025, 10, 25),
      );
      expect(out, contains('- [ ] 買藥妝 📅 2025-10-25\n  - 要買 A\n'));
      expect(out, contains('- [x] 買伴手禮 📅 2025-10-19\n'));
      expect(out, isNot(contains('📅 2025-10-19 📅')));
    });

    test('冪等：搬完再用同樣的候選會丟例外（原位置已經不是那一行），沒有候選則不變', () {
      final once = moveTodosIntoTodoSection(
        content: _note,
        schema: _schema,
        moves: [all[1]],
      );
      expect(
        () => moveTodosIntoTodoSection(
          content: once,
          schema: _schema,
          moves: [all[1]],
        ),
        throwsA(isA<TodoChangedException>()),
      );
      expect(
        moveTodosIntoTodoSection(content: once, schema: _schema, moves: []),
        once,
      );
      // 重新找候選：剩下的少了一個
      expect(findMigratableTodos(_data(once), _schema), hasLength(2));
    });

    test('原位置那一行被改過：丟例外，不改', () {
      final changed = _note.replaceFirst('買藥妝', '買別的');
      expect(
        () => moveTodosIntoTodoSection(
          content: changed,
          schema: _schema,
          moves: [all[0]],
        ),
        throwsA(isA<TodoChangedException>()),
      );
    });

    test('檔案裡沒有待辦區塊：依 schema 順序建立；CRLF 換行保留', () {
      final bare = _note
          .replaceFirst('## ✅ 待辦事項\n\n- [ ] 原有的待辦 📅 2025-10-20\n\n', '')
          .replaceAll('\n', '\r\n');
      final out = moveTodosIntoTodoSection(
        content: bare,
        schema: _schema,
        moves: [all[2]],
      );
      expect(out.replaceAll('\r\n', '').contains('\n'), isFalse);
      final i = out.indexOf('## ✅ 待辦事項');
      expect(i, greaterThan(out.indexOf('## 📋 行程概要')));
      expect(i, lessThan(out.indexOf('## 🛍️ 購物/代購事項')));
      expect(out, contains('- [ ] 帶護照'));
    });

    test('整個區塊的項目都搬走：區塊只留標題行', () {
      final onlyOne =
          '## 📋 行程概要\n\n### 📆 2025/10/18（六）\n- 早餐\n\n## 📎 備註\n\n- [ ] 帶護照\n';
      final c = findMigratableTodos(_data(onlyOne), _schema);
      final out = moveTodosIntoTodoSection(
        content: onlyOne,
        schema: _schema,
        moves: c,
      );
      expect(out, contains('## 📎 備註'));
      expect(out, contains('## ✅ 待辦事項\n\n- [ ] 帶護照'));
      expect(out.contains('備註\n\n- [ ]'), isFalse);
    });
  });
}

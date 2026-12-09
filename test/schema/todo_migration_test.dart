import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_text_patcher.dart';
import 'package:vault_trip/services/schema/todo_list.dart';
import 'package:vault_trip/services/storage/io_vault_storage.dart';
import 'package:vault_trip/services/storage/migration_backup.dart';

final _builtIn = File('assets/schemas/trip_schema_v1.yml').readAsStringSync();

/// 內建 schema 去掉待辦區塊，當成「舊的 schema.yml」
final _old = _builtIn.replaceFirst(
  RegExp(r'      # 待辦事項.*?        todos: true\n', dotAll: true),
  '',
);

void main() {
  group('enableTodoSectionInSchemaText', () {
    test('舊 schema 沒有待辦區塊；加入後放在單日區塊之後，其餘逐字不變', () {
      expect(SchemaLoader().parse(_old).itinerary.todoHeading, isNull);
      final out = enableTodoSectionInSchemaText(_old);
      final schema = SchemaLoader().parse(out);
      expect(schema.itinerary.todoHeading, '✅ 待辦事項');
      expect(schema.itinerary.sections.map((s) => s.heading).take(3), [
        '📋 行程概要',
        '✅ 待辦事項',
        '✈️ 航班資訊',
      ]);
      // 只多了兩行
      expect(out.split('\n').length, _old.split('\n').length + 2);
      expect(
        out.replaceFirst(
          '      - heading: "✅ 待辦事項"\n        todos: true\n',
          '',
        ),
        _old,
      );
    });

    test('保留 CRLF 換行與註解', () {
      final crlf = _old.replaceAll('\n', '\r\n');
      final out = enableTodoSectionInSchemaText(crlf);
      expect(out.contains('\r\n'), isTrue);
      expect(out.replaceAll('\r\n', '').contains('\n'), isFalse);
      expect(out, contains('# 對應舊版的四份 md 模板'));
    });

    test('已有同標題的區塊（沒寫 todos）：只補一行', () {
      final withPlain = _old.replaceFirst(
        '      - heading: "✈️ 航班資訊"\n',
        '      - heading: "✅ 待辦事項"\n      - heading: "✈️ 航班資訊"\n',
      );
      final out = enableTodoSectionInSchemaText(withPlain);
      expect(out.split('\n').length, withPlain.split('\n').length + 1);
      expect(SchemaLoader().parse(out).itinerary.todoHeading, '✅ 待辦事項');
    });

    test('已經有待辦區塊、或版面看不懂：丟例外，不改', () {
      expect(
        () => enableTodoSectionInSchemaText(_builtIn),
        throwsA(isA<SchemaPatchException>()),
      );
      expect(
        () =>
            enableTodoSectionInSchemaText('notes: {itinerary: {sections: []}}'),
        throwsA(isA<SchemaPatchException>()),
      );
    });
  });

  group('待辦區塊依 schema 順序建立', () {
    final schema = SchemaLoader().parse(_builtIn);
    DayBody Function(DayBody) add = (b) => addTodo(b, '買票').body;

    test('插在排在它後面的第一個區塊之前', () {
      const note =
          '# 行程\n\n## 📋 行程概要\n\n### 📆 2025/10/18（六）\n- 早餐\n\n'
          '## ✈️ 航班資訊\n\nA\n\n## 📎 備註\n\n手寫\n';
      expect(
        updateTodoSection(
          content: note,
          schema: schema,
          change: add,
          create: true,
        ),
        note.replaceFirst('## ✈️ 航班資訊', '## ✅ 待辦事項\n\n- [ ] 買票\n\n## ✈️ 航班資訊'),
      );
    });

    test('後面的區塊緊接在內容後（沒有空行）也補空行', () {
      const note = '## 📋 行程概要\n### 📆 2025/10/18（六）\n- 早餐\n## 📎 備註\n手寫\n';
      final out = updateTodoSection(
        content: note,
        schema: schema,
        change: add,
        create: true,
      );
      expect(out, contains('- 早餐\n\n## ✅ 待辦事項\n\n- [ ] 買票\n\n## 📎 備註'));
    });
  });

  group('backupFiles', () {
    late Directory vault;
    late IoVaultStorage storage;

    setUp(() async {
      vault = await Directory.systemTemp.createTemp('vault_trip_backup');
      addTearDown(() => vault.delete(recursive: true));
      storage = IoVaultStorage(vault.path);
      File('${vault.path}/schema.yml').writeAsStringSync('原檔');
    });

    test('複製到隱藏資料夾，不存在的檔案略過，不覆蓋既有備份', () async {
      final now = DateTime(2026, 12, 9, 10, 15, 30);
      final a = await backupFiles(storage, ['schema.yml', '沒有.md'], now: now);
      expect(a, '.vault_trip/backups/20261209-101530');
      expect(File('${vault.path}/$a/schema.yml').readAsStringSync(), '原檔');
      expect(File('${vault.path}/$a/沒有.md').existsSync(), isFalse);

      File('${vault.path}/schema.yml').writeAsStringSync('改過');
      final b = await backupFiles(storage, ['schema.yml'], now: now);
      expect(b, '.vault_trip/backups/20261209-101530-2');
      expect(File('${vault.path}/$a/schema.yml').readAsStringSync(), '原檔');
      expect(File('${vault.path}/$b/schema.yml').readAsStringSync(), '改過');
    });

    test('備份資料夾是隱藏的，掃描筆記不會看到', () async {
      await backupFiles(storage, ['schema.yml']);
      final files = await storage.listFilesRecursive('', false);
      expect(files.map((e) => e.path), ['schema.yml']);
    });
  });
}

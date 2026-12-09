import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/time_tidy.dart';

void main() {
  final builtIn = File('assets/schemas/trip_schema_v1.yml').readAsStringSync();
  final schema = SchemaLoader().parse(builtIn);
  final tilde = SchemaLoader().parse(
    builtIn.replaceFirst('separator: "-"', 'separator: " ~ "'),
  );

  String note(String dayBody) =>
      '# 行程\n\n## 📋 行程概要\n\n### 📆 2025/10/18（六）\n$dayBody\n## 📎 備註\n\n手寫\n';

  List<String> afters(String content, [dynamic s]) => [
    for (final c in findTimeTidies(content, s ?? schema)) c.after,
  ];

  group('findTimeTidies', () {
    test('舊寫法：不補零、全形冒號、不同分隔符號、空白', () {
      final content = note(
        '\n- 9:00 早餐\n- 09：30–10：00 逛街\n- 10:30 ~ 11:45 午餐\n'
        '- 13:00—14:00 咖啡\n- 15:00 - 16:00 散步\n',
      );
      final changes = findTimeTidies(content, schema);
      expect(
        [for (final c in changes) c.before],
        [
          '9:00',
          '09：30–10：00',
          '10:30 ~ 11:45',
          '13:00—14:00',
          '15:00 - 16:00',
        ],
      );
      expect(
        [for (final c in changes) c.after],
        ['09:00', '09:30-10:00', '10:30-11:45', '13:00-14:00', '15:00-16:00'],
      );
      expect(changes.first.rest, '早餐');
      expect(changes.first.dayTitle, '### 📆 2025/10/18（六）');
    });

    test('標準分隔符號跟著 schema：換成 " ~ " 之後 "-" 的行也要整理', () {
      final content = note('\n- 09:00-10:30 早餐\n- 11:00 ~ 12:00 午餐\n');
      // 預設 "-"：只有 " ~ " 那行要整理
      expect(afters(content), ['11:00-12:00']);
      // 改成 " ~ "：只有 "-" 那行要整理
      expect(afters(content, tilde), ['09:00 ~ 10:30']);
    });

    test('解析器不認得的符號（全形連字號）：不是時間，不整理', () {
      expect(findTimeTidies(note('\n- 09:30－10:00 逛街\n'), schema), isEmpty);
    });

    test('已經是標準寫法：什麼都不列（冪等的前提）', () {
      expect(
        findTimeTidies(note('\n- 09:00-10:30 早餐\n- 12:00 午餐\n- 淺草寺\n'), schema),
        isEmpty,
      );
    });

    test('不動的地方：句子中間的時間、子項目、解析不出來的、其他區塊', () {
      final content = note(
        '\n- 晚餐（8:00-9:00）\n  - 9:00 子項目\n- 9:00am 看起來像時間\n- 25:00 不是時間\n',
      ).replaceFirst('手寫', '- 9:00 備註裡的');
      expect(findTimeTidies(content, schema), isEmpty);
    });

    test('24:00 當結束時間：標準寫法', () {
      expect(afters(note('\n- 22:00~24:00 夜遊\n')), ['22:00-24:00']);
    });
  });

  group('applyTimeTidies', () {
    test('只改行首時間那一段，其餘字元不動', () {
      final content = note(
        '\n- 9:00 早餐 9:00 的店\n  - 備註 8:00\n- 10：30～11：00 逛街  \n\n手寫\n',
      );
      final result = applyTimeTidies(
        content: content,
        schema: schema,
        changes: findTimeTidies(content, schema),
      );
      expect(
        result,
        content
            .replaceFirst('- 9:00 早餐', '- 09:00 早餐')
            .replaceFirst('- 10：30～11：00 逛街', '- 10:30-11:00 逛街'),
      );
    });

    test('冪等：整理完再找是空的，再套用不變', () {
      final content = note('\n- 9:00 早餐\n- 10:30 ~ 11:45 午餐\n');
      final once = applyTimeTidies(
        content: content,
        schema: schema,
        changes: findTimeTidies(content, schema),
      );
      expect(findTimeTidies(once, schema), isEmpty);
      expect(
        applyTimeTidies(
          content: once,
          schema: schema,
          changes: findTimeTidies(once, schema),
        ),
        once,
      );
    });

    test('只套用選到的幾行', () {
      final content = note('\n- 9:00 早餐\n- 10:30 ~ 11:45 午餐\n');
      final changes = findTimeTidies(content, schema);
      final result = applyTimeTidies(
        content: content,
        schema: schema,
        changes: [changes.last],
      );
      expect(result, content.replaceFirst('10:30 ~ 11:45', '10:30-11:45'));
    });

    test('多個單日、同一天寫了兩次（內容相同）：各自正確', () {
      const day = '### 📆 2025/10/18（六）\n- 9:00 早餐\n';
      final content =
          '# 行程\n\n## 📋 行程概要\n\n$day\n$day\n### 📆 2025/10/19（日）\n- 8:30 出發\n\n## 📎 備註\n';
      final result = applyTimeTidies(
        content: content,
        schema: schema,
        changes: findTimeTidies(content, schema),
      );
      expect(
        result,
        content
            .replaceAll('- 9:00 早餐', '- 09:00 早餐')
            .replaceFirst('- 8:30', '- 08:30'),
      );
    });

    test('CRLF 保留', () {
      final content = note('\n- 9:00 早餐\n').replaceAll('\n', '\r\n');
      final result = applyTimeTidies(
        content: content,
        schema: schema,
        changes: findTimeTidies(content, schema),
      );
      expect(result, content.replaceFirst('- 9:00', '- 09:00'));
    });

    test('原位置那一行被改過：丟 TimeTidyChangedException，不改', () {
      final content = note('\n- 9:00 早餐\n');
      final changes = findTimeTidies(content, schema);
      expect(
        () => applyTimeTidies(
          content: content.replaceFirst('早餐', '早午餐'),
          schema: schema,
          changes: changes,
        ),
        throwsA(isA<TimeTidyChangedException>()),
      );
    });

    test('沒有要改的：回傳原字串', () {
      final content = note('\n- 09:00 早餐\n');
      expect(
        applyTimeTidies(content: content, schema: schema, changes: const []),
        content,
      );
    });
  });
}

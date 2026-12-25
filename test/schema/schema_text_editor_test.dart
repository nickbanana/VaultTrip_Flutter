import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_text_editor.dart';
import 'package:vault_trip/services/schema/schema_text_patcher.dart';

import '../support/fakes.dart';

void main() {
  String sep(String text) =>
      SchemaLoader().parse(text).dayItem.entryTime.separator;

  group('setEntryTimeSeparator', () {
    test('已有 separator：只換那一行的值，其餘一個字元都不動', () {
      final result = setEntryTimeSeparator(builtInSchemaSource, ' ~ ');
      expect(sep(result), ' ~ ');
      expect(
        result,
        builtInSchemaSource.replaceFirst('separator: "-"', 'separator: " ~ "'),
      );
    });

    test('行尾註解保留', () {
      final text = builtInSchemaSource.replaceFirst(
        'separator: "-"',
        'separator: "-"   # 時間範圍',
      );
      final result = setEntryTimeSeparator(text, '–');
      expect(result, contains('separator: "–"   # 時間範圍'));
      expect(sep(result), '–');
    });

    test('單引號、沒引號的舊值也能換', () {
      final single = builtInSchemaSource.replaceFirst(
        'separator: "-"',
        "separator: '-'",
      );
      expect(sep(setEntryTimeSeparator(single, '~')), '~');
      final bare = builtInSchemaSource.replaceFirst(
        'separator: "-"',
        'separator: -',
      );
      expect(sep(setEntryTimeSeparator(bare, '~')), '~');
    });

    test('同一個值：文字完全不變（冪等）', () {
      expect(
        setEntryTimeSeparator(builtInSchemaSource, '-'),
        builtInSchemaSource,
      );
    });

    test('有 entry_time 但沒有 separator：加在 entry_time 底下', () {
      final text = builtInSchemaSource.replaceFirst(
        '      separator: "-"\n',
        '',
      );
      final result = setEntryTimeSeparator(text, '~');
      expect(sep(result), '~');
      expect(
        result,
        text.replaceFirst(
          '      format: "HH:mm"\n',
          '      format: "HH:mm"\n      separator: "~"\n',
        ),
      );
    });

    test('連 entry_time 都沒有：加在 day_item 區塊最後，註解與空行保留', () {
      final text = builtInSchemaSource.replaceFirst(
        RegExp(
          r'    # 項目行首時間.*?rate: 0\.21\n(?: *categories:[^\n]*\n)?',
          dotAll: true,
        ),
        '',
      );
      expect(text, isNot(contains('entry_time')));
      final result = setEntryTimeSeparator(text, ' - ');
      expect(sep(result), ' - ');
      expect(
        result,
        contains('    fields: []\n    entry_time:\n      separator: " - "\n'),
      );
      // 其他地方（註解、place_item）原樣
      expect(result, contains('# 景點項目：標題 + 固定順序的欄位行'));
      expect(result, contains('  place_item:'));
    });

    test('CRLF 保留', () {
      final crlf = builtInSchemaSource.replaceAll('\n', '\r\n');
      final result = setEntryTimeSeparator(crlf, '~');
      expect(result, crlf.replaceFirst('separator: "-"', 'separator: "~"'));
    });

    test('不合規則的分隔符號：丟 SchemaPatchException，不改', () {
      for (final bad in ['', '  ', '9', '：', 'a:b', 'a\nb']) {
        expect(
          () => setEntryTimeSeparator(builtInSchemaSource, bad),
          throwsA(isA<SchemaPatchException>()),
          reason: '「$bad」',
        );
      }
    });

    test('流程式 YAML（看不懂的版面）：丟 SchemaPatchException', () {
      const flow = '''
schema_version: 1
notes: {itinerary: {sections: [{heading: "a", items: day_item}]}, place_list: {sections: [{heading: "b", items: place_item}]}}
items:
  day_item:
    header: "### {年}/{月}/{日}"
    entry_time: {separator: "-"}
  place_item:
    header: "### {名稱}"
    roles: {name: 名稱}
''';
      expect(
        () => setEntryTimeSeparator(flow, '~'),
        throwsA(isA<SchemaPatchException>()),
      );
    });

    test('分隔符號含引號與反斜線：跳脫後能正確讀回', () {
      final result = setEntryTimeSeparator(builtInSchemaSource, r'"\"');
      expect(sep(result), r'"\"');
    });
  });

  group('setSchemaScalar', () {
    test('路徑上的 key 缺一路補齊，縮排跟著同層', () {
      const text = 'a:\n  b: 1\nc: 2\n';
      expect(
        setSchemaScalar(text, ['a', 'x', 'y'], '"v"'),
        'a:\n  b: 1\n  x:\n    y: "v"\nc: 2\n',
      );
    });

    test('根層缺 key：加在最後', () {
      expect(setSchemaScalar('a: 1\n', ['b'], '2'), 'a: 1\nb: 2\n');
    });

    test('多行純量（|）不處理', () {
      expect(
        () => setSchemaScalar('a: |\n  x\n', ['a'], '1'),
        throwsA(isA<SchemaPatchException>()),
      );
    });
  });
}

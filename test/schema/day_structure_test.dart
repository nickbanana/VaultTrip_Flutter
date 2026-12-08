import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/services/schema/day_patcher.dart';
import 'package:vault_trip/services/schema/day_structure.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';

final _schema = SchemaLoader().parse(
  File('assets/schemas/trip_schema_v1.yml').readAsStringSync(),
);
const _section = '📋 行程概要';

// 18、19 日之間空一行；最後一天後面緊接 H2（沒有空行）
const _base =
    '# 行程\n\n## 📋 行程概要\n\n### 📆 2025/10/18（六）\n- 早餐\n\n### 📆 2025/10/20（一）\n- 午餐\n## ✈️ 航班資訊\n\n手寫\n';

List<Map<String, dynamic>> _days(String content) =>
    ((SchemaParser(_schema).parse(filePath: 'a.md', content: content)
                    as ItineraryNote)
                .data[_section]
            as List)
        .cast<Map<String, dynamic>>();

String _insert(String content, DateTime date) =>
    insertDay(content: content, schema: _schema, date: date);

DayRef _ref(String content, int index) => locateDay(
  content: content,
  schema: _schema,
  section: _section,
  data: _days(content)[index],
)!;

String _delete(String content, int index) =>
    deleteDay(content: content, schema: _schema, ref: _ref(content, index));

List<String> _dates(String content) => [
  for (final d in _days(content)) '${d['年']}/${d['月']}/${d['日']}',
];

void main() {
  group('insertDay', () {
    test('插在中間：只多出新單日，其他字元不動', () {
      final result = _insert(_base, DateTime(2025, 10, 19));
      expect(
        result,
        _base.replaceFirst('- 早餐\n', '- 早餐\n\n### 📆 2025/10/19（日）\n'),
      );
      expect(_dates(result), ['2025/10/18', '2025/10/19', '2025/10/20']);
    });

    test('插在最後：後面緊接 H2 的寫法維持原樣', () {
      final result = _insert(_base, DateTime(2025, 10, 21));
      expect(
        result,
        _base.replaceFirst('- 午餐\n', '- 午餐\n\n### 📆 2025/10/21（二）\n'),
      );
      expect(_dates(result).last, '2025/10/21');
    });

    test('比所有單日都早：插在第一天之前', () {
      final result = _insert(_base, DateTime(2025, 10, 17));
      expect(
        result,
        _base.replaceFirst(
          '### 📆 2025/10/18',
          '### 📆 2025/10/17（五）\n\n### 📆 2025/10/18',
        ),
      );
    });

    test('區塊沒有任何單日：接在區塊最後，後面的區塊不動', () {
      const empty = '## 📋 行程概要\n\n## ✈️ 航班資訊\n\n手寫\n';
      final result = _insert(empty, DateTime(2025, 10, 18));
      expect(
        result,
        '## 📋 行程概要\n\n### 📆 2025/10/18（六）\n\n## ✈️ 航班資訊\n\n手寫\n',
      );
      expect(_dates(result), ['2025/10/18']);
    });

    test('找不到單日區塊：丟例外', () {
      expect(
        () => _insert('## ✈️ 航班資訊\n', DateTime(2025, 10, 18)),
        throwsA(isA<DaySectionNotFoundException>()),
      );
    });

    test('同一天已存在：丟例外、不改檔案', () {
      expect(
        () => _insert(_base, DateTime(2025, 10, 18)),
        throwsA(isA<DayExistsException>()),
      );
    });

    test('CRLF 沿用原檔換行；檔尾沒有換行也保持', () {
      final crlf = _base.replaceAll('\n', '\r\n');
      final result = _insert(crlf, DateTime(2025, 10, 19));
      expect(
        result,
        crlf.replaceFirst('- 早餐\r\n', '- 早餐\r\n\r\n### 📆 2025/10/19（日）\r\n'),
      );
      const tail = '## 📋 行程概要\n\n### 📆 2025/10/18（六）\n舊';
      expect(
        _insert(tail, DateTime(2025, 10, 19)),
        '$tail\n\n### 📆 2025/10/19（日）',
      );
    });

    test('月日的寫法沿用既有：不補零、補零、看不出來時補零', () {
      const plain = '## 📋 行程概要\n\n### 📆 2025/3/1（六）\n甲\n';
      expect(_insert(plain, DateTime(2025, 3, 2)), contains('2025/3/2（日）'));
      const padded = '## 📋 行程概要\n\n### 📆 2025/03/01（六）\n甲\n';
      expect(_insert(padded, DateTime(2025, 3, 2)), contains('2025/03/02（日）'));
      expect(_insert(_base, DateTime(2025, 10, 19)), contains('2025/10/19'));
      expect(
        _insert('## 📋 行程概要\n', DateTime(2025, 3, 2)),
        contains('2025/03/02（日）'),
      );
    });

    test('單日之間空兩行：新單日也空兩行', () {
      const two =
          '## 📋 行程概要\n\n### 📆 2025/10/18（六）\n甲\n\n\n### 📆 2025/10/20（一）\n乙\n';
      expect(
        _insert(two, DateTime(2025, 10, 19)),
        two.replaceFirst('甲\n', '甲\n\n\n### 📆 2025/10/19（日）\n'),
      );
    });

    test('日期讀不出來的單日不參與排序', () {
      const odd =
          '## 📋 行程概要\n\n### 📆 ?/?/?（?）\n甲\n\n### 📆 2025/10/20（一）\n乙\n';
      final result = _insert(odd, DateTime(2025, 10, 21));
      expect(result.endsWith('乙\n\n### 📆 2025/10/21（二）\n'), isTrue);
    });

    test('標題含不支援的欄位：丟例外', () {
      final yaml = File(
        'assets/schemas/trip_schema_v1.yml',
      ).readAsStringSync().replaceFirst('{星期幾}', '{天氣}');
      final schema = SchemaLoader().parse(yaml);
      expect(
        () => insertDay(
          content: _base,
          schema: schema,
          date: DateTime(2025, 10, 19),
        ),
        throwsA(isA<DayHeaderUnsupportedException>()),
      );
    });

    test('新增後可以用日期找回，且內容是空的', () {
      final result = _insert(_base, DateTime(2025, 10, 19));
      final ref = dayRefForDate(
        content: result,
        schema: _schema,
        date: DateTime(2025, 10, 19),
      )!;
      final block = resolveDay(result, _schema, ref)!;
      expect(dayBodyOf(block), '');
      expect(
        dayRefForDate(
          content: _base,
          schema: _schema,
          date: DateTime(2025, 1, 1),
        ),
        isNull,
      );
    });
  });

  group('deleteDay', () {
    test('刪中間：連內容與其後空行，前面的空行留著', () {
      const text =
          '## 📋 行程概要\n\n### 📆 2025/10/18（六）\n甲\n\n### 📆 2025/10/19（日）\n乙\n  - 巢狀\n\n| 表 |\n\n### 📆 2025/10/20（一）\n丙\n';
      final result = _delete(text, 1);
      expect(
        result,
        '## 📋 行程概要\n\n### 📆 2025/10/18（六）\n甲\n\n### 📆 2025/10/20（一）\n丙\n',
      );
    });

    test('刪第一天', () {
      final result = _delete(_base, 0);
      expect(
        result,
        '# 行程\n\n## 📋 行程概要\n\n### 📆 2025/10/20（一）\n- 午餐\n## ✈️ 航班資訊\n\n手寫\n',
      );
    });

    test('刪最後一天且後面緊接 H2：H2 仍緊接前一天', () {
      final result = _delete(_base, 1);
      expect(
        result,
        '# 行程\n\n## 📋 行程概要\n\n### 📆 2025/10/18（六）\n- 早餐\n## ✈️ 航班資訊\n\n手寫\n',
      );
    });

    test('刪最後一天且後面有空行：不留連續空行', () {
      const text =
          '## 📋 行程概要\n\n### 📆 2025/10/18（六）\n甲\n\n### 📆 2025/10/19（日）\n乙\n\n## ✈️ 航班資訊\n';
      expect(
        _delete(text, 1),
        '## 📋 行程概要\n\n### 📆 2025/10/18（六）\n甲\n\n## ✈️ 航班資訊\n',
      );
    });

    test('刪到檔尾：保留結尾有沒有換行', () {
      const withNl =
          '## 📋 行程概要\n\n### 📆 2025/10/18（六）\n甲\n\n### 📆 2025/10/19（日）\n乙\n';
      expect(_delete(withNl, 1), '## 📋 行程概要\n\n### 📆 2025/10/18（六）\n甲\n');
      const withoutNl =
          '## 📋 行程概要\n\n### 📆 2025/10/18（六）\n甲\n\n### 📆 2025/10/19（日）\n乙';
      expect(_delete(withoutNl, 1), '## 📋 行程概要\n\n### 📆 2025/10/18（六）\n甲');
    });

    test('刪唯一一天與空白單日', () {
      const one = '## 📋 行程概要\n\n### 📆 2025/10/18（六）\n甲\n\n## ✈️ 航班資訊\n';
      expect(_delete(one, 0), '## 📋 行程概要\n\n## ✈️ 航班資訊\n');
      const blank =
          '## 📋 行程概要\n\n### 📆 2025/10/18（六）\n\n### 📆 2025/10/19（日）\n乙\n';
      expect(_delete(blank, 0), '## 📋 行程概要\n\n### 📆 2025/10/19（日）\n乙\n');
    });

    test('CRLF', () {
      final crlf = _base.replaceAll('\n', '\r\n');
      expect(
        _delete(crlf, 0),
        '# 行程\n\n## 📋 行程概要\n\n### 📆 2025/10/20（一）\n- 午餐\n## ✈️ 航班資訊\n\n手寫\n'
            .replaceAll('\n', '\r\n'),
      );
    });

    test('完全相同的兩天：刪第幾個就是第幾個', () {
      const twin =
          '## 📋 行程概要\n\n### 📆 2025/10/18（六）\n甲\n\n### 📆 2025/10/18（六）\n甲\n\n### 📆 2025/10/19（日）\n乙\n';
      final ref = locateDay(
        content: twin,
        schema: _schema,
        section: _section,
        data: _days(twin)[1],
        occurrence: 1,
      )!;
      expect(
        deleteDay(content: twin, schema: _schema, ref: ref),
        '## 📋 行程概要\n\n### 📆 2025/10/18（六）\n甲\n\n### 📆 2025/10/19（日）\n乙\n',
      );
    });

    test('內容已經不同：丟例外', () {
      final ref = _ref(_base, 0);
      expect(
        () => deleteDay(
          content: _base.replaceFirst('早餐', '改過'),
          schema: _schema,
          ref: ref,
        ),
        throwsA(isA<DayNotFoundException>()),
      );
    });

    test('新增再刪除，回到原檔', () {
      for (final date in [
        DateTime(2025, 10, 17),
        DateTime(2025, 10, 19),
        DateTime(2025, 10, 21),
      ]) {
        final added = _insert(_base, date);
        final ref = dayRefForDate(content: added, schema: _schema, date: date)!;
        expect(deleteDay(content: added, schema: _schema, ref: ref), _base);
      }
    });
  });

  group('nextDayDate', () {
    test('最晚日期的下一天；沒有日期就是今天', () {
      expect(
        nextDayDate(_days(_base), DateTime(2030, 1, 1), _schema.dayItem),
        DateTime(2025, 10, 21),
      );
      expect(
        nextDayDate(const [], DateTime(2030, 1, 1, 15), _schema.dayItem),
        DateTime(2030, 1, 1),
      );
      expect(
        nextDayDate(
          _days('## 📋 行程概要\n\n### 📆 2025/12/31（三）\n'),
          DateTime(2030),
          _schema.dayItem,
        ),
        DateTime(2026, 1, 1),
      );
    });

    test('不存在的日期讀不出來', () {
      expect(
        dayDateOf({'年': '2025', '月': '2', '日': '30'}, _schema.dayItem),
        isNull,
      );
      expect(
        dayDateOf({'年': '2025', '月': '?', '日': '1'}, _schema.dayItem),
        isNull,
      );
    });
  });
}

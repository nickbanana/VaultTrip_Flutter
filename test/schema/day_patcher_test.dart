import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/services/schema/day_patcher.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';

final _schema = SchemaLoader().parse(
  File('assets/schemas/trip_schema_v1.yml').readAsStringSync(),
);

const _section = '📋 行程概要';
const _two =
    '# 行程\n\n## 📋 行程概要\n\n\n### 📆 2025/10/18（六）\n- 早餐\n  - 子項\n\n- 午餐\n\n### 📆 2025/10/19（日）\n\n\n## ✈️ 航班資訊\n\n手寫\n';

List<Map<String, dynamic>> _days(String content) =>
    ((SchemaParser(_schema).parse(filePath: 'a.md', content: content)
                    as ItineraryNote)
                .data[_section]
            as List)
        .cast<Map<String, dynamic>>();

DayRef _ref(String content, int index) => locateDay(
  content: content,
  schema: _schema,
  section: _section,
  data: _days(content)[index],
)!;

void main() {
  test('段落到下一個單日或 H2 之前，不含結尾空行', () {
    final blocks = findDayBlocks(_two, _schema);
    expect(blocks.map((b) => b.raw), [
      '### 📆 2025/10/18（六）\n- 早餐\n  - 子項\n\n- 午餐',
      '### 📆 2025/10/19（日）',
    ]);
    expect(_two.substring(blocks[0].start, blocks[0].end), blocks[0].raw);
  });

  test('每一段的 data 與整份解析結果相同；航班資訊不算單日', () {
    expect(findDayBlocks(_two, _schema).map((b) => b.data).toList(), _days(_two));
  });

  test('編輯框初始文字是標題行之後的內容', () {
    final blocks = findDayBlocks(_two, _schema);
    expect(dayBodyOf(blocks[0]), '- 早餐\n  - 子項\n\n- 午餐');
    expect(dayBodyOf(blocks[1]), '');
  });

  test('只換內容，其他字元一個不動', () {
    final updated = updateDayBody(
      content: _two,
      schema: _schema,
      ref: _ref(_two, 0),
      body: '- 新的\n- [[清單#景點|景點]]\n\n\n',
    );
    expect(
      updated,
      _two.replaceFirst(
        '- 早餐\n  - 子項\n\n- 午餐',
        '- 新的\n- [[清單#景點|景點]]',
      ),
    );
    expect(_days(updated)[0]['內容'], '- 新的\n- [[清單#景點|景點]]');
  });

  test('原文當作新內容送回，檔案完全不變', () {
    for (var i = 0; i < 2; i++) {
      final block = findDayBlocks(_two, _schema)[i];
      expect(
        updateDayBody(
          content: _two,
          schema: _schema,
          ref: _ref(_two, i),
          body: dayBodyOf(block),
        ),
        _two,
      );
    }
  });

  test('清空只留標題行；原本空的一天可以補內容', () {
    final cleared = updateDayBody(
      content: _two,
      schema: _schema,
      ref: _ref(_two, 0),
      body: '  \n',
    );
    expect(cleared, _two.replaceFirst('\n- 早餐\n  - 子項\n\n- 午餐', ''));
    expect(_days(cleared)[0].containsKey('內容'), isFalse);

    final filled = updateDayBody(
      content: _two,
      schema: _schema,
      ref: _ref(_two, 1),
      body: '- 新增',
    );
    expect(filled, _two.replaceFirst('（日）\n', '（日）\n- 新增\n'));
  });

  test('CRLF 沿用原檔換行；檔尾沒有換行也能改', () {
    final crlf = _two.replaceAll('\n', '\r\n');
    final updated = updateDayBody(
      content: crlf,
      schema: _schema,
      ref: _ref(crlf, 0),
      body: 'a\nb\r\nc',
    );
    expect(
      updated,
      crlf.replaceFirst('- 早餐\r\n  - 子項\r\n\r\n- 午餐', 'a\r\nb\r\nc'),
    );
    expect(dayBodyOf(findDayBlocks(crlf, _schema)[0]), '- 早餐\n  - 子項\n\n- 午餐');

    const tail = '## 📋 行程概要\n### 📆 2025/10/18（六）\n舊';
    expect(
      updateDayBody(
        content: tail,
        schema: _schema,
        ref: _ref(tail, 0),
        body: '新',
      ),
      tail.replaceFirst('舊', '新'),
    );
  });

  test('完全相同的兩天：改第幾個就是第幾個', () {
    const twin =
        '## 📋 行程概要\n### 📆 2025/10/18（六）\n甲\n\n### 📆 2025/10/18（六）\n甲\n';
    final ref = locateDay(
      content: twin,
      schema: _schema,
      section: _section,
      data: _days(twin)[1],
      occurrence: 1,
    )!;
    expect(ref.occurrence, 1);
    expect(
      updateDayBody(content: twin, schema: _schema, ref: ref, body: '乙'),
      '## 📋 行程概要\n### 📆 2025/10/18（六）\n甲\n\n### 📆 2025/10/18（六）\n乙\n',
    );
  });

  test('內容在讀取後被改過：找不到就丟例外，不亂改', () {
    final ref = _ref(_two, 0);
    expect(
      () => updateDayBody(
        content: _two.replaceFirst('早餐', '早午餐'),
        schema: _schema,
        ref: ref,
        body: 'x',
      ),
      throwsA(isA<DayNotFoundException>()),
    );
    expect(
      locateDay(
        content: _two,
        schema: _schema,
        section: _section,
        data: {'年': '1999'},
      ),
      isNull,
    );
  });
}

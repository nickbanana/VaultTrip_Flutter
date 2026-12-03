import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/services/schema/place_locator.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';

final _schema = SchemaLoader().parse(
  File('assets/schemas/trip_schema_v1.yml').readAsStringSync(),
);

const _two =
    '## 🏨 住宿\n\n\n### 甲\n- 備註：a\n手寫\n\n---\n\n### 乙\n- 備註：\n\n\n## 📝 備註\n### 不是景點\n';

List<Map<String, dynamic>> _parsed(String content, String section) =>
    ((SchemaParser(_schema).parse(filePath: 'a.md', content: content)
                    as LocationNote)
                .data[section]
            as List)
        .cast<Map<String, dynamic>>();

void main() {
  test('段落到下一個景點或 H2 之前，不含結尾空行', () {
    final blocks = findPlaceBlocks(_two, _schema);
    expect(blocks.map((b) => b.raw), [
      '### 甲\n- 備註：a\n手寫\n\n---',
      '### 乙\n- 備註：',
    ]);
    expect(blocks.map((b) => b.section), ['🏨 住宿', '🏨 住宿']);
    expect(_two.substring(blocks[1].start, blocks[1].end), blocks[1].raw);
  });

  for (final (name, content) in [
    ('LF', _two),
    ('CRLF', _two.replaceAll('\n', '\r\n')),
  ]) {
    test('$name：每一段的 data 與整份解析結果相同', () {
      expect(
        findPlaceBlocks(content, _schema).map((b) => b.data).toList(),
        _parsed(content, '🏨 住宿'),
      );
    });
  }

  test('完全相同的兩段：occurrence 指到第二段', () {
    const content = '## 🏨 住宿\n\n\n### 甲\n\n### 甲\n';
    final data = _parsed(content, '🏨 住宿')[1];
    final ref = locatePlace(
      content: content,
      schema: _schema,
      section: '🏨 住宿',
      data: data,
      occurrence: 1,
    )!;
    expect(ref.occurrence, 1);
    expect(
      resolvePlace(content, _schema, ref)!.start,
      content.lastIndexOf('### 甲'),
    );
  });

  test('合併顯示的景點找不到', () {
    const content =
        '## 🏨 住宿\n### 甲\n- 地圖ID：x\n- 地址：a\n## 🏨 住宿\n### 甲\n- 地圖ID：x\n- 備註：b\n';
    final merged = _parsed(content, '🏨 住宿').single;
    expect(
      locatePlace(
        content: content,
        schema: _schema,
        section: '🏨 住宿',
        data: merged,
      ),
      isNull,
    );
  });

  test('原文被改過：resolvePlace 回傳 null', () {
    final ref = locatePlace(
      content: _two,
      schema: _schema,
      section: '🏨 住宿',
      data: _parsed(_two, '🏨 住宿')[0],
    )!;
    expect(resolvePlace(_two.replaceFirst('手寫', '改了'), _schema, ref), isNull);
  });
}

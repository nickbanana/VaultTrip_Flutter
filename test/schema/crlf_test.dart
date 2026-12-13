import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/models/item_views.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/day_patcher.dart';
import 'package:vault_trip/services/schema/day_timeline.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';
import 'package:vault_trip/services/schema/todo_list.dart';

// Windows 上的編輯器或 git 簽出會讓筆記是 CRLF；讀出來要和 LF 一樣，寫回仍是 CRLF
void main() {
  final schema = SchemaLoader().parse(
    File('assets/schemas/trip_schema_v1.yml').readAsStringSync(),
  );
  const section = '📋 行程概要';
  const lf =
      '# 行程\n\n## 📋 行程概要\n\n### 📆 2027/03/12（五）\n\n'
      '- 09:00-10:00 早餐\n  - 和食\n- 11:00 午餐\n- 14:00-15:00 咖啡\n\n'
      '## ✅ 待辦事項\n\n- [ ] 訂機票 📅 2026-11-30\n- [ ] 買伴手禮\n\n'
      '## 📎 備註\n\n第一行\n第二行\n';
  final crlf = lf.replaceAll('\n', '\r\n');

  ItineraryNote parse(String content) =>
      SchemaParser(schema).parse(filePath: 'trip.md', content: content)
          as ItineraryNote;

  test('CRLF 和 LF 解析結果相同', () {
    final a = parse(lf).data;
    final b = parse(crlf).data;
    expect(b.keys, a.keys);
    for (final key in a.keys) {
      expect(b[key].toString(), a[key].toString(), reason: key);
    }
  });

  test('CRLF 的單日內容：每個有時間的項目都上時間軸，待辦都讀得到', () {
    final data = parse(crlf).data;
    final day = DayItemView(
      schema.dayItem,
      (data[section] as List).first as Map<String, dynamic>,
    );
    expect(timelineEventsOf(DayBody.parse(day.content!)).length, 3);
    expect(todosOfSection(data['✅ 待辦事項'] as String).length, 2);
  });

  test('CRLF 的檔案：依解析結果定位單日，寫回仍是 CRLF', () {
    final items = (parse(crlf).data[section] as List)
        .cast<Map<String, dynamic>>();
    final ref = locateDay(
      content: crlf,
      schema: schema,
      section: section,
      data: items.first,
    );
    expect(ref, isNotNull);
    final block = resolveDay(crlf, schema, ref!)!;
    expect(mapEquals(block.data, items.first), isTrue);
    final updated = updateDayBody(
      content: crlf,
      schema: schema,
      ref: ref,
      body: dayBodyOf(block).replaceFirst('午餐', '拉麵'),
    );
    expect(updated, crlf.replaceFirst('午餐', '拉麵'));
  });
}

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/section_patcher.dart';

final _schema = SchemaLoader().parse(
  File('assets/schemas/trip_schema_v1.yml').readAsStringSync(),
);

// 備註標題後沒有空行；交通有表格與 H3；行程概要放單日（不算文字區塊）
const _doc =
    '# 行程\n\n## 📋 行程概要\n\n### 📆 2025/10/18（六）\n- 早餐\n\n## ✈️ 航班資訊\n\n- 無\n\n## 🚇 交通安排\n\n| 表 |\n|---|\n\n### 子標題\n- 甲\n  - 乙\n\n## 📎 備註\n- 擁擠\n- 下雨\n';

SectionRef _ref(String content, String heading) =>
    locateSection(content: content, schema: _schema, heading: heading)!;

String _update(String content, String heading, String body) =>
    updateSectionBody(
      content: content,
      schema: _schema,
      ref: _ref(content, heading),
      body: body,
    );

void main() {
  test('文字區塊：不含放單日的區塊，範圍到下一個 H2 之前、不含結尾空行', () {
    final sections = findTextSections(_doc, _schema);
    expect(sections.map((s) => s.heading), ['✈️ 航班資訊', '🚇 交通安排', '📎 備註']);
    expect(sections[0].raw, '## ✈️ 航班資訊\n\n- 無');
    for (final s in sections) {
      expect(_doc.substring(s.start, s.end), s.raw);
    }
  });

  test('編輯框初始文字是標題行之後的內容', () {
    final sections = findTextSections(_doc, _schema);
    expect(sectionBodyOf(sections[0]), '\n- 無');
    expect(sectionBodyOf(sections[2]), '- 擁擠\n- 下雨');
  });

  test('原文當作新內容送回，檔案完全不變（含 CRLF、檔尾沒有換行）', () {
    final variants = [
      _doc,
      _doc.replaceAll('\n', '\r\n'),
      _doc.substring(0, _doc.length - 1),
    ];
    for (final content in variants) {
      for (final section in findTextSections(content, _schema)) {
        expect(
          _update(content, section.heading, sectionBodyOf(section)),
          content,
          reason: section.heading,
        );
      }
    }
  });

  test('只換該區塊的內容；備註標題後沒有空行的寫法維持原樣', () {
    expect(
      _update(_doc, '📎 備註', '- 擁擠\n- 下雨\n- 帶傘\n\n\n'),
      _doc.replaceFirst('- 下雨\n', '- 下雨\n- 帶傘\n'),
    );
    // 緊接下一個 H2 與空一行的版面，間隔都不變
    const mixed = '## 📎 甲\n- x\n## 📎 乙\n- y\n\n## 📎 丙\n';
    expect(_update(mixed, '📎 甲', '- x2'), mixed.replaceFirst('- x', '- x2'));
    expect(_update(mixed, '📎 乙', '- y2'), mixed.replaceFirst('- y', '- y2'));
  });

  test('表格與 H3 在改其他部分後原樣保留', () {
    final section = findTextSections(_doc, _schema)[1];
    final body = sectionBodyOf(section).replaceFirst('- 甲', '- 甲改');
    expect(
      _update(_doc, '🚇 交通安排', body),
      _doc.replaceFirst('- 甲\n', '- 甲改\n'),
    );
  });

  test('空區塊補內容：標題後補一個空行；清空只留標題行', () {
    const empty = '## ✈️ 航班資訊\n\n## 🚇 交通安排\n- 甲\n';
    expect(
      _update(empty, '✈️ 航班資訊', '- 新'),
      '## ✈️ 航班資訊\n\n- 新\n\n## 🚇 交通安排\n- 甲\n',
    );
    expect(
      _update(_doc, '📎 備註', '  \n'),
      _doc.replaceFirst('\n- 擁擠\n- 下雨', ''),
    );
  });

  test('同名區塊：數得出來，無法單獨編輯的判斷交給呼叫端', () {
    const twin = '## 📎 備註\n- 甲\n\n## 📎 備註\n- 乙\n';
    expect(countSections(twin, _schema, '📎 備註'), 2);
    expect(countSections(_doc, _schema, '📎 備註'), 1);
    expect(countSections(_doc, _schema, '📋 行程概要'), 0);
  });

  test('內容被改過：找不到就丟例外，不亂改', () {
    final ref = _ref(_doc, '📎 備註');
    expect(
      () => updateSectionBody(
        content: _doc.replaceFirst('擁擠', '改過'),
        schema: _schema,
        ref: ref,
        body: 'x',
      ),
      throwsA(isA<SectionNotFoundException>()),
    );
    expect(
      locateSection(content: _doc, schema: _schema, heading: '沒有'),
      isNull,
    );
  });
}

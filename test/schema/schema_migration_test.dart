import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/services/schema/schema_change.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_migration.dart';
import 'package:vault_trip/services/schema/schema_text_editor.dart';
import 'package:vault_trip/services/schema/schema_text_patcher.dart';

import '../support/fakes.dart';

void main() {
  VaultSchema load(String text) => SchemaLoader().parse(text);
  final base = load(builtInSchemaSource);

  group('renameSectionHeading / renamePlaceFieldLabel（改 schema.yml）', () {
    test('改行程區塊標題：只換那一行，行尾註解保留', () {
      final text = builtInSchemaSource.replaceFirst(
        'heading: "📎 備註"',
        'heading: "📎 備註"   # 最後一個',
      );
      final result = renameSectionHeading(
        text,
        note: 'itinerary',
        index: 6,
        heading: '📎 其他',
      );
      expect(
        result,
        text.replaceFirst(
          'heading: "📎 備註"   # 最後一個',
          'heading: "📎 其他"   # 最後一個',
        ),
      );
      expect(load(result).itinerary.sections[6].heading, '📎 其他');
    });

    test('景點清單的同名標題（📝 備註）不會改到行程那一個', () {
      final result = renameSectionHeading(
        builtInSchemaSource,
        note: 'place_list',
        index: 6,
        heading: '📝 筆記',
      );
      final schema = load(result);
      expect(schema.placeList.sections.last.heading, '📝 筆記');
      expect(schema.itinerary.sections.last.heading, '📎 備註');
    });

    test('標題空白、重複：丟 SchemaPatchException，不改', () {
      expect(
        () => renameSectionHeading(
          builtInSchemaSource,
          note: 'itinerary',
          index: 0,
          heading: '  ',
        ),
        throwsA(isA<SchemaPatchException>()),
      );
      expect(
        () => renameSectionHeading(
          builtInSchemaSource,
          note: 'itinerary',
          index: 0,
          heading: '🛏️ 住宿',
        ),
        throwsA(isA<SchemaPatchException>()),
      );
    });

    test('改欄位標籤：只換 label，key 與型別不動', () {
      final result = renamePlaceFieldLabel(
        builtInSchemaSource,
        index: 1,
        label: '住址',
      );
      expect(
        result,
        builtInSchemaSource.replaceFirst('label: 地址', 'label: "住址"'),
      );
      final field = load(result).placeItem.fields[1];
      expect(field.label, '住址');
      expect(field.keys, ['地址']);
    });

    test('欄位標籤不合規則', () {
      for (final bad in ['', 'a：b', 'a:b', 'a{b}', '網址']) {
        expect(
          () =>
              renamePlaceFieldLabel(builtInSchemaSource, index: 1, label: bad),
          throwsA(isA<SchemaPatchException>()),
          reason: '「$bad」',
        );
      }
    });

    test('CRLF 保留', () {
      final crlf = builtInSchemaSource.replaceAll('\n', '\r\n');
      final result = renameSectionHeading(
        crlf,
        note: 'itinerary',
        index: 3,
        heading: '🚆 交通',
      );
      expect(result, crlf.replaceFirst('🚇 交通安排', '🚆 交通'));
    });
  });

  group('diffSchemas', () {
    test('完全一樣、只改分隔符號：沒有影響', () {
      expect(diffSchemas(base, base).isEmpty, isTrue);
      final sep = load(setEntryTimeSeparator(builtInSchemaSource, ' ~ '));
      expect(diffSchemas(base, sep).isEmpty, isTrue);
    });

    test('區塊改名、欄位改名：列為可遷移的改名', () {
      var text = renameSectionHeading(
        builtInSchemaSource,
        note: 'place_list',
        index: 3,
        heading: '🍣 美食',
      );
      text = renamePlaceFieldLabel(text, index: 1, label: '住址');
      final impact = diffSchemas(base, load(text));
      expect(impact.warnings, isEmpty);
      expect(impact.renames, hasLength(2));
      final section = impact.renames.whereType<SectionRenamed>().single;
      expect(section.note, SchemaNoteKind.placeList);
      expect((section.from, section.to), ('🍜 美食推薦', '🍣 美食'));
      final field = impact.renames.whereType<FieldRenamed>().single;
      expect((field.from, field.to), ('地址', '住址'));
    });

    test('只新增區塊、欄位：不影響既有筆記', () {
      final text = builtInSchemaSource.replaceFirst(
        '      - heading: "📎 備註"\n',
        '      - heading: "📎 備註"\n      - heading: "🎫 票券"\n',
      );
      expect(diffSchemas(base, load(text)).isEmpty, isTrue);
    });

    test('刪除區塊、刪除欄位、改型別、改標題行：只提醒，不列為改名', () {
      var text = builtInSchemaSource.replaceFirst(
        '      - heading: "🧳 行李寄放"\n        items: place_item\n',
        '',
      );
      text = text
          .replaceFirst(
            '      - label: 地址\n        key: 地址\n        type: text\n',
            '',
          )
          .replaceFirst('      address: 地址\n', '');
      text = text
          .replaceFirst(
            'label: 已預約\n        key: 已預約\n        type: checkbox',
            'label: 已預約\n        key: 已預約\n        type: text',
          )
          .replaceFirst('      reserved: 已預約\n', '');
      text = text.replaceFirst('header: "### {景點名稱}"', 'header: "#### {景點名稱}"');
      final impact = diffSchemas(base, load(text));
      expect(impact.renames, isEmpty);
      expect(impact.warnings, hasLength(4));
      expect(impact.warnings.join('\n'), contains('🧳 行李寄放'));
      expect(impact.warnings.join('\n'), contains('地址'));
      expect(impact.warnings.join('\n'), contains('已預約'));
      expect(impact.warnings.join('\n'), contains('標題行'));
    });

    test('改順序、對調標題：不會被誤判成改名', () {
      final swapped = builtInSchemaSource
          .replaceFirst('"🏨 住宿"', '"@@"')
          .replaceFirst('"🗺️ 周邊地點"', '"🏨 住宿"')
          .replaceFirst('"@@"', '"🗺️ 周邊地點"');
      final impact = diffSchemas(base, load(swapped));
      expect(impact.renames, isEmpty);
      expect(impact.warnings, isEmpty);
    });
  });

  group('migrateNoteText', () {
    const placeList =
        '# 東京景點\n\n## 🏨 住宿\n\n### 旅館\n- 網址：https://x\n- 地址：新宿 1-1\n'
        '- 已預約\n- [x] 已預約\n\n## 🍜 美食推薦\n\n### 拉麵\n- 地址：渋谷\n  - 地址：縮排的也要改\n'
        '地址：沒有破折號的不動\n\n## 📝 備註\n\n- 地址：備註裡的不動\n';
    const itinerary =
        '# 行程\n\n## 📋 行程概要\n\n### 📆 2025/10/18（六）\n\n- 地址：行程裡的不動\n\n'
        '## 🍜 美食推薦\n\n行程裡的同名標題不動\n';

    List<SchemaRename> renames() => [
      const SectionRenamed(
        note: SchemaNoteKind.placeList,
        from: '🍜 美食推薦',
        to: '🍣 美食',
      ),
      const FieldRenamed(type: FieldType.text, from: '地址', to: '住址'),
      const FieldRenamed(type: FieldType.checkbox, from: '已預約', to: '訂好了'),
    ];

    test('景點清單：改區塊標題與景點區塊裡的欄位標籤，其餘逐字不變', () {
      final r = migrateNoteText(placeList, oldSchema: base, renames: renames());
      expect(r.count, (sections: 1, fields: 4));
      expect(
        r.text,
        placeList
            .replaceFirst('## 🍜 美食推薦', '## 🍣 美食')
            .replaceFirst('- 地址：新宿', '- 住址：新宿')
            .replaceFirst('- 地址：渋谷', '- 住址：渋谷')
            .replaceFirst('  - 地址：縮排', '  - 住址：縮排') // 解析欄位行時不看縮排
            .replaceFirst('- [x] 已預約', '- [x] 訂好了'),
      );
    });

    test('行程筆記不受景點清單的改名影響，行程自己的區塊改名才會改', () {
      final r = migrateNoteText(itinerary, oldSchema: base, renames: renames());
      expect(r.text, itinerary);
      final r2 = migrateNoteText(
        itinerary,
        oldSchema: base,
        renames: const [
          SectionRenamed(
            note: SchemaNoteKind.itinerary,
            from: '🍜 美食推薦',
            to: '🍣 美食',
          ),
        ],
      );
      expect(r2.text, itinerary.replaceFirst('## 🍜 美食推薦', '## 🍣 美食'));
      expect(r2.count, (sections: 1, fields: 0));
    });

    test('CRLF、標題行尾空白保留；一般筆記不動', () {
      const text = '## 🏨 住宿\r\n\r\n### 旅館\r\n- 地址：A\r\n## 🍜 美食推薦  \r\n';
      final r = migrateNoteText(text, oldSchema: base, renames: renames());
      expect(r.text, '## 🏨 住宿\r\n\r\n### 旅館\r\n- 住址：A\r\n## 🍣 美食  \r\n');
      const generic = '# 隨手記\n\n## 🍜 美食推薦\n- 地址：x\n';
      // 沒有景點區塊以外的特徵：這裡 🍜 美食推薦 是景點區塊，所以是景點清單；
      // 真正的一般筆記沒有任何景點區塊標題
      expect(
        migrateNoteText(
          '# 隨手記\n\n## 隨便\n- 地址：x\n',
          oldSchema: base,
          renames: renames(),
        ).text,
        '# 隨手記\n\n## 隨便\n- 地址：x\n',
      );
      expect(
        migrateNoteText(generic, oldSchema: base, renames: renames()).count,
        (sections: 1, fields: 1),
      );
    });

    test('沒有要改的：回傳同一份文字（冪等）', () {
      final once = migrateNoteText(
        placeList,
        oldSchema: base,
        renames: renames(),
      );
      // 新 schema 下再跑一次（舊 schema 換成改名後的），不會再有變化
      var text = renameSectionHeading(
        builtInSchemaSource,
        note: 'place_list',
        index: 3,
        heading: '🍣 美食',
      );
      text = renamePlaceFieldLabel(text, index: 1, label: '住址');
      text = renamePlaceFieldLabel(text, index: 5, label: '訂好了');
      final again = migrateNoteText(
        once.text,
        oldSchema: load(text),
        renames: renames(),
      );
      expect(again.text, once.text);
    });
  });
}

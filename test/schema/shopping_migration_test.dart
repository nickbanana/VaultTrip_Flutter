import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/services/itinerary/note_shopping.dart';
import 'package:vault_trip/services/itinerary/shopping_migration.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';
import 'package:vault_trip/services/schema/shopping_list.dart';

import '../support/fakes.dart';

const _trip =
    '# 行程\n\n## 📋 行程概要\n\n### 📆 2025/10/18（六）\n- 早餐\n\n'
    '## 🛍️ 購物/代購事項\n\n'
    '- [ ] 退熱貼\n'
    '  - 委託：小明\n'
    '- [x] 香蕉\n'
    '- [[代購事項/示範代購]]\n'
    '- 淺草和菓子\n'
    '  - 官網\n\n'
    '## 📎 備註\n\n手寫\n';

void main() {
  final schema = builtInSchema;
  final trip =
      SchemaParser(schema).parse(filePath: 'trip.md', content: _trip)
          as ItineraryNote;
  final all = collectShopping([trip], schema);
  final candidates = findMovableShopping(all);

  test('候選：行程筆記裡代購區塊的所有最上層項目', () {
    expect(candidates.map((c) => c.item.name), [
      '退熱貼',
      '香蕉',
      '代購事項/示範代購',
      '淺草和菓子',
    ]);
  });

  test('取出：連同子行搬走，其餘原樣；回傳原文行', () {
    final pick = [candidates[0].item, candidates[3].item];
    final r = takeShoppingItems(content: _trip, schema: schema, items: pick);
    expect(r.lines, ['- [ ] 退熱貼', '  - 委託：小明', '- 淺草和菓子', '  - 官網']);
    expect(
      r.content,
      '# 行程\n\n## 📋 行程概要\n\n### 📆 2025/10/18（六）\n- 早餐\n\n'
      '## 🛍️ 購物/代購事項\n\n'
      '- [x] 香蕉\n'
      '- [[代購事項/示範代購]]\n\n'
      '## 📎 備註\n\n手寫\n',
    );
  });

  test('搬移時圖片行跟著走', () {
    const line = '  - 圖片：![[附件/代購/a.jpg]]';
    final content = _trip.replaceFirst('  - 委託：小明', '  - 委託：小明\n$line');
    final note =
        SchemaParser(schema).parse(filePath: 'trip.md', content: content)
            as ItineraryNote;
    final move = findMovableShopping(collectShopping([note], schema)).first;
    expect(move.item.images, ['附件/代購/a.jpg']);
    final plan = planShoppingMigration(
      schema: schema,
      moves: [move],
      sourceContents: {'trip.md': content},
      targetContent: newShoppingNoteContent(schema),
    );
    expect(plan.sources['trip.md'], isNot(contains('a.jpg')));
    expect(plan.target, contains(line));
  });

  test('原位置的那一行被改過就丟例外，什麼都不改', () {
    expect(
      () => takeShoppingItems(
        content: _trip.replaceFirst('退熱貼', '退熱貼 2 盒'),
        schema: schema,
        items: [candidates[0].item],
      ),
      throwsA(isA<ShoppingChangedException>()),
    );
  });

  test('試算：搬進既有的獨立筆記（加在最後）或新建的筆記', () {
    final target = '# 代購清單\n\n## 🛍️ 購物/代購事項\n\n- [ ] 護手霜\n';
    final plan = planShoppingMigration(
      schema: schema,
      moves: [candidates[0], candidates[1]],
      sourceContents: {'trip.md': _trip},
      targetContent: target,
    );
    expect(
      plan.target,
      '# 代購清單\n\n## 🛍️ 購物/代購事項\n\n- [ ] 護手霜\n'
      '- [ ] 退熱貼\n  - 委託：小明\n- [x] 香蕉\n',
    );
    expect(plan.sources['trip.md'], isNot(contains('退熱貼')));
    final fresh = planShoppingMigration(
      schema: schema,
      moves: [candidates[1]],
      sourceContents: {'trip.md': _trip},
      targetContent: newShoppingNoteContent(schema),
    );
    expect(fresh.target, '# 代購清單\n\n## 🛍️ 購物/代購事項\n\n- [x] 香蕉\n');
  });

  test('搬過去之後兩邊合併的項目不變（沒有重複、沒有遺失）', () {
    final pick = candidates.where((c) => c.item.hasCheckbox).toList();
    final plan = planShoppingMigration(
      schema: schema,
      moves: pick,
      sourceContents: {'trip.md': _trip},
      targetContent: newShoppingNoteContent(schema),
    );
    final moved = SchemaParser(
      schema,
    ).parse(filePath: '代購清單.md', content: plan.target);
    final rest = SchemaParser(
      schema,
    ).parse(filePath: 'trip.md', content: plan.sources['trip.md']!);
    final names = [
      for (final s in collectShopping([rest, moved], schema)) s.item.name,
    ];
    expect(names.toSet(), {'退熱貼', '香蕉', '代購事項/示範代購', '淺草和菓子'});
    expect(names, hasLength(4));
  });

  group('舊欄位名稱改名', () {
    const note =
        '# 行程\n\n## 🛍️ 購物/代購事項\n\n'
        '- [ ] 茶\n  - 數量：2\n  - 預算：¥500\n  - 實付：¥480\n\n'
        '## 📎 備註\n\n- 預算：9999\n';

    test('只改代購區塊，其他區塊的「預算：」不動', () {
      final r = renameShoppingFieldsInNote(note, schema);
      expect(r.count, 2);
      expect(
        r.content,
        note
            .replaceFirst('  - 預算：¥500', '  - 單項預算：¥500')
            .replaceFirst('  - 實付：¥480', '  - 單項實付：¥480'),
      );
      expect(renameShoppingFieldsInNote(r.content, schema).count, 0);
    });

    test('沒有代購區塊的筆記（景點清單）完全不動', () {
      const places = '# 景點\n\n## 東京\n\n- 預算：36000\n';
      final r = renameShoppingFieldsInNote(places, schema);
      expect(r.count, 0);
      expect(r.content, places);
    });

    test('CRLF 換行保留', () {
      final crlf = note.replaceAll('\n', '\r\n');
      final r = renameShoppingFieldsInNote(crlf, schema);
      expect(r.count, 2);
      expect(r.content, contains('單項預算：¥500\r\n'));
      expect(r.content.replaceAll('\r\n', ''), isNot(contains('\n')));
    });
  });
}

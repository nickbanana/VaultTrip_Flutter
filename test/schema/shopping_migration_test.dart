import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/services/itinerary/note_shopping.dart';
import 'package:vault_trip/services/itinerary/shopping_migration.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';
import 'package:vault_trip/services/schema/shopping_list.dart';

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
  final schema = SchemaLoader().parse(
    File('assets/schemas/trip_schema_v1.yml').readAsStringSync(),
  );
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
    expect(plan.count, 2);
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
}

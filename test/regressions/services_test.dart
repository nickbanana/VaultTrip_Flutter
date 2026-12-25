import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/models/budget.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/services/diagnostics/diagnostics_log.dart';
import 'package:vault_trip/services/export/day_text_export.dart';
import 'package:vault_trip/services/export/export_options.dart';
import 'package:vault_trip/services/itinerary/day_sections.dart';
import 'package:vault_trip/services/itinerary/expenses.dart';
import 'package:vault_trip/services/itinerary/note_shopping.dart';
import 'package:vault_trip/services/itinerary/wishlist.dart';
import 'package:vault_trip/services/maps_url.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/day_patcher.dart';
import 'package:vault_trip/services/schema/day_structure.dart';
import 'package:vault_trip/services/schema/day_timeline.dart';
import 'package:vault_trip/services/schema/schema_change.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_migration.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';
import 'package:vault_trip/services/schema/schema_text_editor.dart';
import 'package:vault_trip/services/schema/schema_text_patcher.dart';
import 'package:vault_trip/services/schema/shopping_list.dart';
import 'package:vault_trip/services/schema/todo_list.dart';
import 'package:vault_trip/services/widget/next_item_plan.dart';
import 'package:vault_trip/widgets/itinerary/itinerary_calendar.dart'
    show collectCalendarDays;

import '../support/fakes.dart';

/// 2026-12-25 全面檢查找到的問題，每個都先重現才修
void main() {
  final schema = builtInSchema;
  final parser = SchemaParser(schema);
  const trip = '# 行程\n\n## 📋 行程概要\n\n### 📆 2027/03/12（五）\n- 08:00 早餐\n';

  group('代購項目', () {
    String edit(String text, {bool? received}) {
      final body = DayBody.parse(text);
      final item = shoppingItemsOf(body).first;
      final draft = ShoppingDraft.fromItem(item);
      return setShoppingItem(
        body,
        item.index,
        received == null ? draft : draft.withReceived(received),
      ).toText();
    }

    test('勾已收款時，看不懂的網址行與空的備註標題都留著', () {
      const text = '- [ ] 茶\n  - 網址：店員會傳\n  - 備註：\n    - 冷藏\n  - 委託：小明\n';
      expect(edit(text), text);
      expect(edit(text, received: true), contains('  - 網址：店員會傳\n'));
      expect(edit(text, received: true), contains('  - 備註：\n    - 冷藏\n'));
    });

    test('看不懂的「已收款：部分」不會被刪掉；明確的「否」照舊拿掉', () {
      expect(edit('- [ ] 茶\n  - 已收款：部分\n'), contains('已收款：部分'));
      expect(edit('- [ ] 茶\n  - 已收款：否\n'), isNot(contains('已收款')));
    });

    test('沒打 https:// 的網址存檔時補上，之後再編輯也不會消失', () {
      final added = addShoppingItem(
        DayBody.parse(''),
        const ShoppingDraft(name: '茶', urls: ['example.com/tea']),
      ).body.toText();
      expect(added, contains('網址：https://example.com/tea'));
      expect(
        edit(added, received: true),
        contains('網址：https://example.com/tea'),
      );
    });

    test('兩行備註內容不同時，編輯不會丟掉其中一行', () {
      final next = edit('- [ ] 茶\n  - 備註：A\n  - 備註：B\n', received: true);
      expect(next, contains('備註：A'));
      expect(next, contains('備註：B'));
    });

    test('地點名稱裡的空白不會變成頓號', () {
      expect(placePlainTextOf('Don Quijote 新宿店'), 'Don Quijote 新宿店');
      expect(placePlainTextOf('[[景點#甲]]、 Don Quijote，乙店'), 'Don Quijote、乙店');
    });
  });

  group('待辦', () {
    for (final (name, change) in [
      ('提醒', (DayBody b) => setTodoReminder(b, 0, DateTime(2025, 10, 1, 9))),
      (
        '截止日',
        (DayBody b) => setTodoDates(
          b,
          0,
          start: DateTime(2025, 10, 1),
          due: DateTime(2025, 10, 5),
        ),
      ),
    ]) {
      test('日期寫在前面的待辦加上$name後，內容還在，改內容也不會重複', () {
        final next = change(DayBody.parse('- [ ] 🛫 2025-10-01 買票\n'));
        expect(todosOf(next).single.text, '買票');
        final renamed = setTodoText(next, 0, '訂票');
        expect(todosOf(renamed).single.text, '訂票');
        expect(renamed.toText(), isNot(contains('買票')));
      });
    }
  });

  group('當天的其他區塊', () {
    final days = [
      DateTime(2027, 2, 19),
      DateTime(2027, 6),
      DateTime(2027, 1, 2),
    ];

    test('地址的丁目番地號與「3 晚」不是日期區間', () {
      for (final text in ['浅草2-3-1', '東京都台東區 1-2-3', '3/12 - 3 晚']) {
        expect(
          [for (final d in days) rangeCovers(text, d)],
          everyElement(isFalse),
          reason: text,
        );
      }
    });

    test('真正的區間照舊認得', () {
      expect(rangeCovers('3/12-15', DateTime(2027, 3, 14)), isTrue);
      expect(rangeCovers('12/30–1/2', DateTime(2027, 1, 1)), isTrue);
      expect(rangeCovers('2027-03-12-15', DateTime(2027, 3, 14)), isTrue);
    });
  });

  group('待選行程的點', () {
    const files = ['景點-東京.md', '待選行程/x.md'];
    final places = parser.parse(
      filePath: files[0],
      content: '# 東京\n\n## 🏨 住宿\n\n### 上野公園\n- 備註：\n',
    );
    List<WishlistPoint> points(String text) => collectWishlist(
      notes: [
        places,
        parser.parse(filePath: files[1], content: text),
      ],
      schema: schema,
      index: VaultLinkIndex(filePaths: files),
      folder: '待選行程',
    ).single.points;

    test('粗體裡的景點連結只算一個點', () {
      expect(points('- **[[景點-東京#上野公園]]**：賞花').map((p) => p.name), ['上野公園']);
    });

    test('先寫粗體、後面才連到同一個景點：合成一個有連結的點', () {
      final found = points('- **上野公園**：櫻花\n- 詳見 [[景點-東京#上野公園]]');
      expect(found.map((p) => p.name), ['上野公園']);
      expect(found.single.wikilink, isNotNull);
    });
  });

  group('匯出與花費', () {
    test('只有標題、沒有內容的一天可以匯出', () {
      final content = insertDay(
        content: trip,
        schema: schema,
        date: DateTime(2027, 3, 13),
      );
      final note =
          parser.parse(filePath: 'a.md', content: content) as ItineraryNote;
      final empty = collectCalendarDays([note], schema).last;
      expect(empty.view.content ?? '', isEmpty);
      expect(
        exportDayText(
          day: empty.view,
          body: DayBody.parse(empty.view.content ?? ''),
          options: const DayExportOptions(),
          expenseSchema: schema.dayItem.expenses,
        ),
        contains('2027/03/13'),
      );
    });

    test('小數加總後是整數，不留下小數點', () {
      expect(formatAmount(3.2 + 4.9 + 3.9), '12');
      expect(formatAmount(1234.999), '1,235');
      expect(formatAmount(12.5), '12.5');
    });

    test('金額為 0 的分類不列出', () {
      final note =
          parser.parse(
                filePath: 'a.md',
                content: '$trip- 花費：0 門票 #門票\n- 花費：500 午餐 #餐飲\n',
              )
              as ItineraryNote;
      final spec = schema.dayItem.expenses;
      final totals = categoryTotals(
        tripExpenses([note], schema).map((d) => d.expenses),
        spec,
      );
      expect(totals.map((t) => t.name), ['餐飲']);
    });
  });

  test('地圖連結的逗號後面可以有空白', () {
    for (final gap in ['+', '%20']) {
      final p = parseMapsUrlCoordinates(
        'https://maps.google.com/?q=35.0,${gap}139.0',
      );
      expect(p?.longitude, 139.0);
    }
  });

  test('網址含括號的 Markdown 連結，時間軸標題不留下括號', () {
    const link = '[富士山](https://en.wikipedia.org/wiki/Fuji_(mountain))';
    expect(plainEventTitle(link), '富士山');
    expect(plainItemTitle(link), '富士山');
  });

  test('小工具標題拿掉斜體記號與連結的資料夾', () {
    expect(plainItemTitle('*早餐* [[住宿/甲飯店]]'), '早餐 甲飯店');
  });

  test('小工具畫面太多時，最後一個仍是「行程已過期」', () {
    final b = StringBuffer('## 📋 行程概要\n\n');
    for (var d = 0; d < 5; d++) {
      b.write('### 📆 2027/03/${12 + d}（${'五六日一二'[d]}）\n\n');
      for (var i = 0; i < 8; i++) {
        final h = '${8 + i}'.padLeft(2, '0');
        b.write('- $h:00-$h:30 行程$d-$i\n');
      }
    }
    final note = parser.parse(filePath: 't.md', content: '$b') as ItineraryNote;
    final frames = planWidgetFrames(
      collectWidgetEntries(collectCalendarDays([note], schema)),
      DateTime(2027, 3, 12, 7),
    );
    expect(frames, hasLength(maxWidgetFrames));
    expect(frames.last.header, '行程已過期');
    expect(frames.last.from.isAfter(frames[maxWidgetFrames - 2].from), isTrue);
  });

  test('紀錄檔以位元組計算上限：每次寫完都不超過', () async {
    final dir = await Directory.systemTemp.createTemp('vault_trip_diag');
    addTearDown(() => dir.delete(recursive: true));
    final file = File('${dir.path}/d.log');
    final log = DiagnosticsLog(
      fileProvider: () async => file,
      maxBytes: 2000,
      logEnabled: true,
    );
    for (var i = 0; i < 40; i++) {
      log.log('重新解析筆記，取得清單與讀檔');
      await log.read();
      expect(await file.length(), lessThanOrEqualTo(2000));
    }
  });

  group('筆記解析', () {
    test('單日標題前面有縮排，整份檔案仍可編輯', () {
      const content = '$trip\n  ### 📆 2027/03/13（六）\n- 09:00 b\n';
      expect(findDayBlocks(content, schema), hasLength(2));
    });

    test('H1 前面有 frontmatter 或文字時仍用 H1 當標題', () {
      String title(String c) => SchemaParser.parseTitle(c, 'x');
      expect(title('---\ntags: a\n---\n# 日本\n'), '日本');
      expect(title('前言\n\n# 日本\n'), '日本');
      expect(title('---\n# 註解\n---\n內文\n'), 'x');
      expect(title('```\n# 註解\n```\n內文\n'), 'x');
    });

    test('同一個景點出現兩次、內容相同（多段）時不重複', () {
      const place = '## 🏨 住宿\n### 甲\n- 地圖ID：p1\n一\n\n二\n';
      final note =
          parser.parse(filePath: 'x.md', content: '$place\n$place')
              as LocationNote;
      final item = (note.data['🏨 住宿'] as List).single as Map;
      expect(item[SchemaParser.itemContentKey], '一\n\n二');
    });
  });

  group('schema 修改', () {
    test('上層 key 後面有註解也能改匯率與分隔符號', () {
      final expenses = builtInSchemaSource.replaceFirst(
        '    expenses:\n',
        '    expenses:  # 花費設定\n',
      );
      expect(expenses, isNot(builtInSchemaSource));
      final next = setExpenseRate(expenses, 0.22);
      expect(SchemaLoader().parse(next).dayItem.expenses.rate, 0.22);
      expect(next, contains('expenses:  # 花費設定'));

      final entry = builtInSchemaSource.replaceFirst(
        '    entry_time:\n',
        '    entry_time:   # 時間\n',
      );
      expect(entry, isNot(builtInSchemaSource));
      expect(setEntryTimeSeparator(entry, '~'), contains('# 時間'));
    });

    test('待辦標題有引號又有註解時可以啟用待辦', () {
      final text = builtInSchemaSource.replaceFirst(
        '      - heading: "✅ 待辦事項"\n        todos: true\n',
        '      - heading: "✅ 待辦事項"  # 我的\n',
      );
      expect(text, isNot(builtInSchemaSource));
      final next = enableTodoSectionInSchemaText(text);
      expect(SchemaLoader().parse(next).itinerary.todoHeading, '✅ 待辦事項');
    });

    test('代購區塊改名，獨立的代購清單筆記也跟著改', () {
      final old = schema.itinerary.shoppingHeading!;
      final after = SchemaLoader().parse(
        renameSectionHeading(
          builtInSchemaSource,
          note: 'itinerary',
          index: schema.itinerary.sections.indexWhere((s) => s.heading == old),
          heading: '🛍️ 代購',
        ),
      );
      final result = migrateNoteText(
        '# 代購清單\n\n## $old\n\n- [ ] 藥妝\n\n## 其他\n',
        oldSchema: schema,
        renames: diffSchemas(schema, after).renames,
      );
      expect(result.count.sections, 1);
      final note = SchemaParser(
        after,
      ).parse(filePath: '代購清單.md', content: result.text);
      expect(collectShopping([note], after).single.item.name, '藥妝');
    });

    test('核取方塊標籤改名，不會改到開頭相同的另一個標籤', () {
      const first =
          '      - label: 已預約\n        key: 已預約\n        type: checkbox\n';
      final two = builtInSchemaSource.replaceFirst(
        first,
        '$first${first.replaceAll('已預約', '已預')}',
      );
      expect(two, isNot(builtInSchemaSource));
      final result = migrateNoteText(
        '## 🏨 住宿\n### 甲\n- [x] 已預約\n- [ ] 已預\n',
        oldSchema: SchemaLoader().parse(two),
        renames: const [
          FieldRenamed(type: FieldType.checkbox, from: '已預', to: '已付'),
        ],
      );
      expect(result.text, contains('- [x] 已預約\n- [ ] 已付'));
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/services/itinerary/day_list.dart';
import 'package:vault_trip/services/itinerary/day_sections.dart';
import 'package:vault_trip/services/itinerary/note_shopping.dart';
import 'package:vault_trip/services/itinerary/note_stays.dart';
import 'package:vault_trip/services/itinerary/note_todos.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';

import 'support/fakes.dart';

void main() {
  final schema = builtInSchema;
  ItineraryNote note(String path, List<int> days, [String extra = '']) =>
      SchemaParser(schema).parse(
            filePath: path,
            content:
                '## 📋 行程概要\n\n'
                '${[for (final d in days) '### 📆 2027/02/$d（日）\n\n- 早餐\n'].join('\n')}'
                '\n$extra',
          )
          as ItineraryNote;

  group('buildDayList', () {
    test('依日期排列；同一份相鄰的放一組，中間夾著別份就分開', () {
      final list = buildDayList([
        note('b.md', [20, 21, 23]),
        note('a.md', [22]),
        note('c.md', [19]),
      ], schema);
      expect(
        [
          for (final g in list.groups)
            '${g.note.filePath} ${g.noteDayCount} '
                '${g.days.map((d) => d.date.day).join(',')}',
        ],
        ['c.md 1 19', 'b.md 3 20,21', 'a.md 1 22', 'b.md 3 23'],
      );
      expect(list.undated, isEmpty);
    });

    test('兩份寫同一天：兩列都在', () {
      final list = buildDayList([
        note('b.md', [20]),
        note('a.md', [20]),
      ], schema);
      expect(list.groups.map((g) => g.note.filePath), ['a.md', 'b.md']);
    });

    test('日期不合法的筆記另外列；部分認得的仍算在總天數', () {
      final list = buildDayList([
        note('壞的.md', [31]),
        note('一半.md', [20, 30]),
      ], schema);
      expect(list.undated.map((n) => n.filePath), ['壞的.md']);
      expect(list.groups.single.days, hasLength(1));
      expect(list.groups.single.noteDayCount, 2);
    });
  });

  group('dayTitles', () {
    List<String> titles(String content) =>
        dayTitles(content, schema.dayItem.expenses);

    test('有時間的依時間先列，最多三個；連結顯示名稱', () {
      expect(
        titles(
          '- 住宿：飯店\n- 14:00 逛街\n- 09:00 [[東京#淺草寺]]\n  - 說明\n- 18:00 **晚餐**',
        ),
        ['淺草寺', '逛街', '晚餐'],
      );
    });

    test('花費行不算；空的一天沒有摘要', () {
      expect(titles('- 花費：300 票\n- 散步\n  - 花費：100 水'), ['散步']);
      expect(titles(''), isEmpty);
    });

    test('方案：沒採用只看共用，採用了就加上它的內容', () {
      const plans =
          '- 09:00 早餐\n- Plan A：海邊\n  - 10:00 看海\n- Plan B：山上\n  - 10:00 爬山';
      expect(titles(plans), ['早餐']);
      expect(titles(plans.replaceFirst('Plan B', '[x] Plan B')), ['早餐', '爬山']);
    });
  });

  group('住宿跨檔案', () {
    String stay(String fields, {String name = '箱根飯店'}) =>
        '## 🛏️ 住宿\n\n- $name\n  - 入住：2027-02-21 15:00\n  - 退房：2027-02-23\n$fields';
    final date = DateTime(2027, 2, 22);

    List<NoteStay> on(List<ItineraryNote> notes) =>
        uniqueStays(staysOnNight(collectStays(notes, schema), date));

    test('重複寫的合成一筆，欄位取有寫的', () {
      final found = on([
        note('a.md', [21], stay('  - 櫃檯 24 小時\n')),
        note('b.md', [22], stay('  - 訂房代碼：ABC\n  - 櫃檯 24 小時\n')),
      ]);
      expect(found.single.stay.confirmation, 'ABC');
      expect(found.single.stay.notes, ['櫃檯 24 小時']);
      expect(found.single.note.filePath, 'a.md');
    });

    test('代碼不同、名稱不同：都留著', () {
      expect(
        on([
          note('a.md', [21], stay('  - 訂房代碼：ABC\n')),
          note('b.md', [22], stay('  - 訂房代碼：XYZ\n')),
          note('c.md', [23], stay('', name: '別間')),
        ]),
        hasLength(3),
      );
    });

    test('匯出：加上別份的住宿；已經寫過的不重複，沒住的不加', () {
      final a = note('a.md', [21], stay('  - 訂房代碼：ABC\n'));
      final b = note('b.md', [22]);
      List<DaySection> export(
        List<ItineraryNote> notes,
        DateTime date, {
        bool mentionedOnly = false,
      }) => withOtherStays(
        daySections(notes.first, schema, date),
        notes,
        schema,
        date,
        mentionedOnly: mentionedOnly,
      );
      expect(export([b, a], date).single.matched, contains('訂房代碼：ABC'));
      // 整份匯出：只在入住與退房當天列
      expect(export([b, a], date, mentionedOnly: true), isEmpty);
      expect(
        export([b, a], DateTime(2027, 2, 23), mentionedOnly: true),
        hasLength(1),
      );
      expect(export([b, a], DateTime(2027, 2, 25)), isEmpty);

      final same = note('c.md', [22], stay(''));
      expect(export([same, a], date).single.text, isNot(contains('ABC')));
    });
  });

  test('待辦：每份都寫的同一筆只留第一筆，完成狀態不同的都留', () {
    String todo(String line) => '## ✅ 待辦事項\n\n$line\n';
    final notes = [
      note('a.md', [21], todo('- [ ] 買票 📅 2027-02-21')),
      note('b.md', [22], todo('- [ ] 買票 📅 2027-02-21')),
      note('c.md', [23], todo('- [x] 買票 📅 2027-02-21')),
    ];
    expect(
      uniqueTodos(collectTodos(notes, schema)).map((t) => t.note.filePath),
      ['a.md', 'c.md'],
    );
  });

  test('代購連到整份清單：經過任何一個景點都提醒，名稱是清單', () {
    final list = SchemaParser(schema).parse(
      filePath: '代購清單.md',
      content:
          '## 🛍️ 購物/代購事項\n\n'
          '- [ ] 馬克杯\n  - 地點：[[景點-箱根]]\n'
          '- [ ] 御守\n  - 地點：[[景點-箱根#箱根神社]]、[[景點-箱根|箱根]]\n'
          '- [x] 買好了\n  - 地點：[[景點-箱根]]\n'
          '- [ ] 純文字\n  - 地點：景點-箱根\n'
          '- [ ] 東京的\n  - 地點：[[景點-東京]]\n',
    );
    final found = shoppingOnRoute(
      collectShopping([list], schema),
      places: [
        (filePath: 'x/景點-箱根.md', name: '箱根神社'),
        (filePath: 'x/景點-箱根.md', name: '蘆之湖'),
      ],
      index: VaultLinkIndex(filePaths: ['x/景點-箱根.md', 'x/景點-東京.md']),
    );
    expect(
      [for (final f in found) '${f.shopping.item.name}：${f.placeName}'],
      ['馬克杯：景點-箱根', '御守：箱根神社、景點-箱根'],
    );
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/day_time.dart';
import 'package:vault_trip/services/schema/item_draft.dart';

void main() {
  group('splitTitleAndPlace', () {
    test('整行只有景點連結：沒有標題', () {
      final r = splitTitleAndPlace('[[list#淺草寺|淺草寺]]');
      expect(r.title, '');
      expect(r.place, 'list#淺草寺|淺草寺');
    });

    test('標題加結尾的景點連結', () {
      final r = splitTitleAndPlace('晚餐 [[list#某間拉麵店|某間拉麵店]]');
      expect(r.title, '晚餐');
      expect(r.place, 'list#某間拉麵店|某間拉麵店');
    });

    test('連結在句子中間或有 Markdown 連結：不拆，整句是標題', () {
      expect(splitTitleAndPlace('去 [[淺草寺]] 吃午餐').place, isNull);
      expect(splitTitleAndPlace('去 [[淺草寺]] 吃午餐').title, '去 [[淺草寺]] 吃午餐');
      expect(splitTitleAndPlace('看 [地圖](https://x.y)').place, isNull);
      expect(splitTitleAndPlace('[[A]] 與 [[B]]').place, isNull);
    });
  });

  group('normalizeDetails', () {
    test('單個空白也是下一層；沒有空白回到最外層', () {
      final lines = normalizeDetails('仲見世通買人形燒\n 人形燒要排隊\n下一行');
      expect(lines.map((l) => l.level), [0, 1, 0]);
      expect(lines.map((l) => l.text), ['仲見世通買人形燒', '人形燒要排隊', '下一行']);
    });

    test('一次最多深一層，不會留空的中間層', () {
      final lines = normalizeDetails('a\n        b\n  c');
      expect(lines.map((l) => l.level), [0, 1, 1]);
    });

    test('空白與 Tab 混用、行首 bullet 去掉、空行與行尾空白略過', () {
      final lines = normalizeDetails('- a  \n\n\t- b\n  \n* c');
      expect(lines.map((l) => l.level), [0, 1, 0]);
      expect(lines.map((l) => l.text), ['a', 'b', 'c']);
    });

    test('第一行就有縮排：當作最外層', () {
      final lines = normalizeDetails('  a\nb\n    c');
      expect(lines.map((l) => l.level), [0, 0, 1]);
    });
  });

  group('draftFromItem / applyItemDraft', () {
    const text =
        '- 10:00-11:00 [[list#淺草寺|淺草寺]]\n'
        '  - 雷門拍照\n'
        '  - 仲見世通買人形燒\n'
        '    - 人形燒要排隊\n'
        '- 18:00 晚餐\n';

    test('讀出景點、時間與說明（每深一層兩個空白）', () {
      final body = DayBody.parse(text);
      final d = draftFromItem(body, 0);
      expect(d.place, 'list#淺草寺|淺草寺');
      expect(d.title, '');
      expect(d.time, TimeRange(ClockTime.hm(10, 0), ClockTime.hm(11, 0)));
      expect(d.details, '雷門拍照\n仲見世通買人形燒\n  人形燒要排隊');
      expect(draftFromItem(body, 4).title, '晚餐');
    });

    test('沒有改任何東西：原文逐字不變', () {
      final body = DayBody.parse(text);
      final d = draftFromItem(body, 0);
      final out = applyItemDraft(body, 0, d, original: d);
      expect(out.toText(), text);
    });

    test('只改標題：子項目的原本寫法不動', () {
      const odd = '- 09:00 早餐\n   - 一個空白怪縮排\n- 10:00 出發\n';
      final body = DayBody.parse(odd);
      final d = draftFromItem(body, 0);
      final out = applyItemDraft(
        body,
        0,
        ItemDraft(title: '吃早餐', time: d.time, details: d.details),
        original: d,
      );
      expect(out.toText(), '- 09:00 吃早餐\n   - 一個空白怪縮排\n- 10:00 出發\n');
    });

    test('改說明：存檔時正規化成一致的縮排，後面的項目不變', () {
      final body = DayBody.parse(text);
      final d = draftFromItem(body, 0);
      final out = applyItemDraft(
        body,
        0,
        ItemDraft(
          place: d.place,
          title: d.title,
          time: d.time,
          details: '買伴手禮\n 排隊\n再一行',
        ),
        original: d,
      );
      expect(
        out.toText(),
        '- 10:00-11:00 [[list#淺草寺|淺草寺]]\n'
        '  - 買伴手禮\n'
        '    - 排隊\n'
        '  - 再一行\n'
        '- 18:00 晚餐\n',
      );
    });

    test('清空說明：子項目全部刪除', () {
      final body = DayBody.parse(text);
      final d = draftFromItem(body, 0);
      final out = applyItemDraft(
        body,
        0,
        ItemDraft(place: d.place, title: d.title, time: d.time),
        original: d,
      );
      expect(out.toText(), '- 10:00-11:00 [[list#淺草寺|淺草寺]]\n- 18:00 晚餐\n');
    });

    test('景點與標題都填：寫成「標題 [[景點]]」；改時間只動行首時間', () {
      final body = DayBody.parse(text);
      final d = draftFromItem(body, 4);
      final out = applyItemDraft(
        body,
        4,
        ItemDraft(
          title: d.title,
          details: d.details,
          place: 'list#某間拉麵店|某間拉麵店',
          time: TimeRange(ClockTime.hm(19, 0)),
        ),
        original: d,
      );
      expect(out.toText(), endsWith('- 19:00 晚餐 [[list#某間拉麵店|某間拉麵店]]\n'));
    });

    test('改成全日：行首時間拿掉', () {
      final body = DayBody.parse(text);
      final d = draftFromItem(body, 4);
      final out = applyItemDraft(
        body,
        4,
        ItemDraft(title: d.title, details: d.details),
        original: d,
      );
      expect(out.toText(), endsWith('- 晚餐\n'));
    });

    test('單位後面的空行保留', () {
      final body = DayBody.parse('- 09:00 a\n  - x\n\n- 10:00 b\n');
      final d = draftFromItem(body, 0);
      final out = applyItemDraft(
        body,
        0,
        ItemDraft(title: d.title, time: d.time, details: 'y\nz'),
        original: d,
      );
      expect(out.toText(), '- 09:00 a\n  - y\n  - z\n\n- 10:00 b\n');
    });

    test('新增項目：接在最後面，最外層', () {
      final body = DayBody.parse(text);
      final last = body.lastUnitStart;
      final at = body.insertedIndex(last);
      final added = body.insertItemAfter(last, '');
      final out = applyItemDraft(
        added,
        at,
        ItemDraft(
          title: '搭電車',
          time: TimeRange(ClockTime.hm(14, 30)),
          details: '記得買票',
        ),
      );
      expect(out.toText(), '$text- 14:30 搭電車\n  - 記得買票\n');
    });
  });

  test('ItemDraft.isEmpty：標題與景點都沒有', () {
    expect(const ItemDraft().isEmpty, isTrue);
    expect(const ItemDraft(title: '  ').isEmpty, isTrue);
    expect(const ItemDraft(title: 'a').isEmpty, isFalse);
    expect(const ItemDraft(place: 'x').isEmpty, isFalse);
    expect(const ItemDraft(place: 'x', title: 'a').bodyText, 'a [[x]]');
    expect(const ItemDraft(place: 'x').bodyText, '[[x]]');
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/shopping_list.dart';

const _sample =
    '- [ ] 小林製藥 退熱貼\n'
    '  - 委託：小明\n'
    '  - 數量：2\n'
    '  - 預算：¥1,000\n'
    '  - 地點：[[景點-東京#松本清]]\n'
    '  - 網址：https://example.com/item\n'
    '  - 備註：藍色包裝\n'
    '- [x] 東京香蕉\n'
    '  - 委託：媽媽\n'
    '  - 數量：3\n'
    '  - 實付：1380円\n'
    '  - 已收款：是\n'
    '- 淺草傳統和菓子\n'
    '  - [官網](https://example.com/)\n';

void main() {
  group('圖片', () {
    const text =
        '- [ ] 退熱貼\n'
        '  - 委託：小明\n'
        '  - 圖片：![[附件/代購/a.jpg]]\n'
        '  - 圖片：[[b.PNG|300]] ![[c.webp]]\n'
        '  - 圖片：小明會傳\n'
        '  - 圖片：https://example.com/d.jpg\n';
    final body = DayBody.parse(text);
    final item = shoppingItemsOf(body).single;
    final draft = ShoppingDraft.fromItem(item);

    test('讀取：嵌入與連結都認得，尺寸略過；沒有圖片連結的行當成說明', () {
      expect(item.images, ['附件/代購/a.jpg', 'b.PNG', 'c.webp']);
      expect(item.notes, ['圖片：小明會傳', '圖片：https://example.com/d.jpg']);
    });

    test('連到一般筆記的不算圖片', () {
      final other = shoppingItemsOfSection('- [ ] 茶\n  - 圖片：[[別的筆記]]\n').single;
      expect(other.images, isEmpty);
      expect(other.notes, ['圖片：[[別的筆記]]']);
    });

    test('標記已收款：圖片行不變', () {
      expect(
        setShoppingItem(body, 0, draft.withReceived(true)).toText(),
        text.replaceFirst('![[c.webp]]\n', '![[c.webp]]\n  - 已收款：是\n'),
      );
    });

    test('沒改任何欄位：一個字都不變', () {
      expect(setShoppingItem(body, 0, draft).toText(), text);
    });

    test('移除一張：只有那一行改寫', () {
      final next = draft.withImages(['附件/代購/a.jpg', 'b.PNG']);
      expect(
        setShoppingItem(body, 0, next).toText(),
        text.replaceFirst('[[b.PNG|300]] ![[c.webp]]', '![[b.PNG]]'),
      );
    });

    test('移除全部：說明與網址那兩行還在', () {
      expect(
        setShoppingItem(body, 0, draft.withImages(const [])).toText(),
        '- [ ] 退熱貼\n'
        '  - 委託：小明\n'
        '  - 圖片：小明會傳\n'
        '  - 圖片：https://example.com/d.jpg\n',
      );
    });

    test('新增：一張一行，排在網址後面', () {
      final r = addShoppingItem(
        DayBody.parse(''),
        const ShoppingDraft(
          name: '茶',
          urls: ['https://a.b/c'],
          images: ['附件/代購/x.jpg', '附件/代購/y.jpg'],
          remark: '綠茶',
        ),
      );
      expect(
        r.body.toText().trim(),
        '- [ ] 茶\n'
        '  - 網址：https://a.b/c\n'
        '  - 圖片：![[附件/代購/x.jpg]]\n'
        '  - 圖片：![[附件/代購/y.jpg]]\n'
        '  - 備註：綠茶',
      );
    });
  });

  group('單項預算與實付總額', () {
    const text =
        '- [x] 茶\n'
        '  - 數量：3\n'
        '  - 單項預算：¥500\n'
        '  - 單項實付：¥480\n'
        '- [x] 餅乾\n'
        '  - 數量：3\n'
        '  - 單項實付：¥480\n'
        '  - 實付總額：¥1,400\n'
        '- [x] 糖\n'
        '  - 數量：3\n'
        '  - 實付總額：¥1,000\n';
    final items = shoppingItemsOfSection(text);

    test('新寫法與舊寫法都讀成單價', () {
      expect(items[0].budget, 500);
      expect(items[0].budgetTotal, 1500);
      expect(items[0].paid, 480);
      expect(items[0].paidTotal, 1440);
      final legacy = shoppingItemsOfSection(
        '- [ ] 茶\n  - 數量：2\n  - 預算：¥500\n  - 實付：¥480\n',
      ).single;
      expect(legacy.budgetTotal, 1000);
      expect(legacy.paidTotal, 960);
    });

    test('實付總額優先於單價 × 數量', () {
      expect(items[1].paidTotal, 1400);
      expect(items[1].paid, 480);
      expect(items[2].paid, isNull);
      expect(items[2].paidTotal, 1000);
      expect(items[2].paidEach, closeTo(333.33, 0.01));
    });

    test('新寫入用新名稱，沒變的舊寫法不被改寫', () {
      final body = DayBody.parse(
        '- [ ] 茶\n  - 數量：2\n  - 預算：¥500\n  - 實付：¥480\n',
      );
      final item = shoppingItemsOf(body).single;
      // 金額沒變：原樣
      var d = ShoppingDraft.fromItem(item);
      expect(setShoppingItem(body, 0, d).toText(), body.toText());
      // 預算改了：那一行換新名稱，實付沒變仍是舊寫法
      d = ShoppingDraft(
        name: '茶',
        quantity: 2,
        budget: 600,
        paid: 480,
        paidSum: 950,
      );
      expect(
        setShoppingItem(body, 0, d).toText(),
        '- [ ] 茶\n  - 數量：2\n  - 單項預算：600\n  - 實付：¥480\n  - 實付總額：950\n',
      );
    });

    test('舊欄位改名：只改欄位名稱，其餘原樣，可重跑', () {
      const old =
          '- [ ] 茶\n  - 數量：2\n  - 預算：¥500\n  - 實付: 480\n'
          '  - 預算：看情況\n- [ ] 餅\n  - 單項預算：¥1\n';
      final r = renameLegacyShoppingFields(DayBody.parse(old));
      expect(r.count, 2);
      expect(
        r.body.toText(),
        '- [ ] 茶\n  - 數量：2\n  - 單項預算：¥500\n  - 單項實付: 480\n'
        '  - 預算：看情況\n- [ ] 餅\n  - 單項預算：¥1\n',
      );
      expect(renameLegacyShoppingFields(r.body).count, 0);
    });
  });

  group('解析', () {
    final items = shoppingItemsOfSection(_sample);

    test('欄位', () {
      expect(items, hasLength(3));
      final a = items[0];
      expect(a.name, '小林製藥 退熱貼');
      expect(a.done, isFalse);
      expect(a.client, '小明');
      expect(a.quantity, 2);
      expect(a.budget, 1000);
      expect(a.budgetTotal, 2000);
      expect(a.placeName, '松本清');
      expect(a.urls, ['https://example.com/item']);
      expect(a.remark, '藍色包裝');
      final b = items[1];
      expect(b.done, isTrue);
      expect(b.paid, 1380);
      expect(b.paidTotal, 4140);
      expect(b.received, isTrue);
    });

    test('舊寫法：沒有核取方塊，子行原樣放進說明', () {
      final c = items[2];
      expect(c.hasCheckbox, isFalse);
      expect(c.name, '淺草傳統和菓子');
      expect(c.quantity, 1);
      expect(c.notes, ['[官網](https://example.com/)']);
    });

    test('全形冒號與 × 數量', () {
      final i = shoppingItemsOfSection('- [ ] 茶\n  - 數量：×3\n  - 委託：小華')[0];
      expect(i.quantity, 3);
      expect(i.client, '小華');
    });

    test('沒有區塊', () => expect(shoppingItemsOfSection(null), isEmpty));
  });

  group('寫回', () {
    DayBody parse() => DayBody.parse(_sample);

    test('打勾只改方括號', () {
      final out = setShoppingDone(parse(), 0, true).toText();
      expect(out, _sample.replaceFirst('- [ ] 小林', '- [x] 小林'));
    });

    test('舊寫法打勾會補核取方塊', () {
      final body = parse();
      final idx = shoppingItemsOf(body)[2].index;
      final out = setShoppingDone(body, idx, true).toText();
      expect(out, contains('- [x] 淺草傳統和菓子\n  - [官網]'));
    });

    test('沒變動的草稿原文不變', () {
      final body = parse();
      for (final item in shoppingItemsOf(body)) {
        expect(
          setShoppingItem(
            body,
            item.index,
            ShoppingDraft.fromItem(item),
          ).toText(),
          _sample,
        );
      }
    });

    test('只改有變動的欄位，其餘子行保留', () {
      final body = parse();
      final item = shoppingItemsOf(body)[0];
      final d = ShoppingDraft(
        name: item.name,
        client: '小華',
        quantity: 2,
        budget: 1000,
        place: item.place,
        urls: item.urls,
        remark: item.remark,
      );
      expect(
        setShoppingItem(body, item.index, d).toText(),
        _sample.replaceFirst('委託：小明', '委託：小華'),
      );
    });

    test('新增欄位加在最後一個欄位之後，移除欄位', () {
      final body = DayBody.parse('- [ ] 茶\n  - 委託：小明\n  - 其他說明\n');
      final item = shoppingItemsOf(body).single;
      final out = setShoppingItem(
        body,
        item.index,
        const ShoppingDraft(name: '茶', client: '小明', quantity: 2, paid: 500),
      ).toText();
      expect(out, '- [ ] 茶\n  - 委託：小明\n  - 數量：2\n  - 單項實付：500\n  - 其他說明\n');
      final removed = setShoppingItem(
        DayBody.parse(out),
        0,
        const ShoppingDraft(name: '茶'),
      ).toText();
      expect(removed, '- [ ] 茶\n  - 其他說明\n');
    });

    test('改品名保留核取方塊', () {
      final out = setShoppingItem(
        DayBody.parse('- [x] 茶\n'),
        0,
        const ShoppingDraft(name: '抹茶'),
      ).toText();
      expect(out, '- [x] 抹茶\n');
    });

    test('新增到最後', () {
      final r = addShoppingItem(
        parse(),
        const ShoppingDraft(name: '藥膏', client: '小明', urls: ['https://a.b/c']),
      );
      expect(shoppingItemsOf(r.body).last.name, '藥膏');
      expect(
        r.body.toText(),
        endsWith('- [ ] 藥膏\n  - 委託：小明\n  - 網址：https://a.b/c\n'),
      );
    });

    test('新增到空區塊', () {
      final r = addShoppingItem(
        DayBody.parse(''),
        const ShoppingDraft(name: '茶'),
      );
      expect(r.body.toText().trim(), '- [ ] 茶');
    });

    test('刪除連同子行', () {
      final out = parse().deleteUnit(0).toText();
      expect(out.startsWith('- [x] 東京香蕉'), isTrue);
    });

    test('畫面上的那一行變了就丟例外', () {
      final edit = onShoppingItem(0, '- [ ] 別的', (b, i) => b);
      expect(() => edit(parse()), throwsA(isA<ShoppingChangedException>()));
      final ok = onShoppingItem(0, '- [ ] 小林製藥 退熱貼', (b, i) => b);
      expect(ok(parse()).toText(), _sample);
    });
  });

  group('預計購買日', () {
    test('解析、寫入、清除；沒變時原文不變', () {
      final body = DayBody.parse('- [ ] 茶\n  - 日期：2027/3/12\n');
      final item = shoppingItemsOf(body).single;
      expect(item.date, DateTime(2027, 3, 12));
      expect(
        setShoppingItem(body, 0, ShoppingDraft.fromItem(item)).toText(),
        '- [ ] 茶\n  - 日期：2027/3/12\n',
      );
      final changed = setShoppingItem(
        body,
        0,
        ShoppingDraft(name: '茶', date: DateTime(2027, 3, 14)),
      ).toText();
      expect(changed, '- [ ] 茶\n  - 日期：2027-03-14\n');
      expect(
        setShoppingItem(
          DayBody.parse(changed),
          0,
          const ShoppingDraft(name: '茶'),
        ).toText(),
        '- [ ] 茶\n',
      );
    });

    test('不是有效日期的寫法原樣當成說明保留', () {
      final body = DayBody.parse('- [ ] 茶\n  - 日期：下週\n');
      final item = shoppingItemsOf(body).single;
      expect(item.date, isNull);
      expect(
        setShoppingItem(body, 0, ShoppingDraft.fromItem(item)).toText(),
        '- [ ] 茶\n  - 日期：下週\n',
      );
    });
  });

  group('存進委託人名單', () {
    test('檔案不存在：建立；已有：加在最後；已在名單：不動', () {
      expect(rosterWithClient(null, '小明'), '# 委託人\n\n- 小明\n');
      expect(
        rosterWithClient('# 委託人\n\n- 小明\n', '媽媽'),
        '# 委託人\n\n- 小明\n- 媽媽\n',
      );
      expect(rosterWithClient('- 小明：同事\n', '小明'), '- 小明：同事\n');
      expect(rosterWithClient('- 小明\r\n', '媽媽'), '- 小明\r\n- 媽媽\r\n');
    });
  });

  group('委託人名單', () {
    test('解析', () {
      expect(
        parseClientRoster(
          '---\ntags: x\n---\n# 委託人\n\n一般說明文字不算名字。\n\n- 小明：LINE 小明\n- 媽媽\n- 小明\n',
        ),
        ['小明', '媽媽'],
      );
    });

    test('選項：名單在前、去重', () {
      final items = shoppingItemsOfSection(_sample);
      expect(clientChoices(['媽媽', '阿姨'], items), ['媽媽', '阿姨', '小明']);
    });
  });
}

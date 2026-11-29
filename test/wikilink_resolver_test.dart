import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/services/wikilink/wikilink_resolver.dart';

/// 參考 vault 的檔案清單
const vaultFiles = [
  '00_總覽.md',
  '01_行程/D01_2025-10-17_抵達東京.md',
  '01_行程/D02-D03_2025-10-18_川越祭.md',
  '01_行程/D04_2025-10-20_上野與臥鋪前準備.md',
  '01_行程/D05-D07_2025-10-21_出雲.md',
  '01_行程/D08_2025-10-24_返回東京_茨城一日遊.md',
  '01_行程/D09_2025-10-25_東京灣劇場日.md',
  '01_行程/D10_2025-10-26_中野探索.md',
  '01_行程/D11_2025-10-27_返台.md',
  '02_預定資訊/住宿.md',
  '02_預定資訊/劇團四季.md',
  '02_預定資訊/機票.md',
  '03_代購事項/川越代購.md',
  '03_代購事項/東京代購.md',
  '03_代購事項/松江出雲代購.md',
  '04_景點筆記/上野.md',
  '04_景點筆記/世田谷區.md',
  '04_景點筆記/中野.md',
  '04_景點筆記/其他.md',
  '04_景點筆記/墨田.md',
  '04_景點筆記/島根.md',
  '04_景點筆記/川越.md',
  '04_景點筆記/新宿.md',
  '04_景點筆記/池袋.md',
  '04_景點筆記/渋谷.md',
  '04_景點筆記/港區.md',
  '04_景點筆記/目黑區.md',
  '04_景點筆記/秋葉原_千代田.md',
  '04_景點筆記/茨城.md',
  '04_景點筆記/銀座.md',
  '04_景點筆記/鳥取.md',
  '05_候選地點與彈性安排/國營常陸海濱公園.md',
  '98_模板/景點清單模板.md',
  '98_模板/景點項目模板.md',
  '98_模板/行程單日模板.md',
  '98_模板/行程模板.md',
  '99_附錄/行李安排與寄放.md',
  '99_附錄/購物與代購注意.md',
  '99_附錄/預約須知與注意事項.md',
];

/// 參考 vault 內全部 31 種連結 → 預期的目標（null 為未解析）
const vaultLinks = <String, String?>{
  '01_行程/D11_2025-10-27_返台': '01_行程/D11_2025-10-27_返台.md',
  '02_預定資訊/住宿': '02_預定資訊/住宿.md',
  '02_預定資訊/劇團四季': '02_預定資訊/劇團四季.md',
  '02_預定資訊/機票': '02_預定資訊/機票.md',
  '03_代購事項/川越代購': '03_代購事項/川越代購.md',
  '03_代購事項/東京代購': '03_代購事項/東京代購.md',
  '03_代購事項/松江出雲代購': '03_代購事項/松江出雲代購.md',
  '99_附錄/行李安排與寄放': '99_附錄/行李安排與寄放.md',
  '99_附錄/購物與代購注意': '99_附錄/購物與代購注意.md',
  '99_附錄/預約須知與注意事項': '99_附錄/預約須知與注意事項.md',
  'D01_2025-10-17_抵達東京': '01_行程/D01_2025-10-17_抵達東京.md',
  'D02-D03_2025-10-18_川越祭': '01_行程/D02-D03_2025-10-18_川越祭.md',
  'D04_2025-10-20_上野與臥鋪前準備': '01_行程/D04_2025-10-20_上野與臥鋪前準備.md',
  'D05-D07_2025-10-21_出雲': '01_行程/D05-D07_2025-10-21_出雲.md',
  'D08_2025-10-24_返回東京_茨城一日遊': '01_行程/D08_2025-10-24_返回東京_茨城一日遊.md',
  'D09_2025-10-25_東京灣劇場日': '01_行程/D09_2025-10-25_東京灣劇場日.md',
  'D10_2025-10-26_中野探索': '01_行程/D10_2025-10-26_中野探索.md',
  '上野': '04_景點筆記/上野.md',
  '川越': '04_景點筆記/川越.md',
  '劇團四季': '02_預定資訊/劇團四季.md',
  '代購事項/川越代購': '03_代購事項/川越代購.md',
  '代購事項/東京代購': '03_代購事項/東京代購.md',
  '代購事項/松江出雲代購': '03_代購事項/松江出雲代購.md',
  '預定資訊/住宿': '02_預定資訊/住宿.md',
  '預定資訊/劇團四季': '02_預定資訊/劇團四季.md',
  '附錄/預約須知與注意事項#🚆 Sunrise 出雲 臥鋪列車｜備案整理': '99_附錄/預約須知與注意事項.md',
  '松江': null,
  '出雲': null,
  '東京灣區': null,
  '新宿中野吉祥寺': null,
  '東京市區_池袋等等': null,
};

void main() {
  group('parseLinktext', () {
    test('路徑、標題與 alias', () {
      final target = parseLinktext(' 附錄/須知#🚆 備案 | 看這裡 ');
      expect(target.path, '附錄/須知');
      expect(target.subpath, '#🚆 備案');
      expect(target.alias, '看這裡');
      expect(target.displayText, '看這裡');
    });

    test('全形｜不是 alias 分隔', () {
      final target = parseLinktext('須知#臥鋪列車｜備案整理');
      expect(target.alias, isNull);
      expect(target.subpath, '#臥鋪列車｜備案整理');
      expect(target.displayText, '須知 > 臥鋪列車｜備案整理');
    });

    test(r'表格內的 \| 不會把反斜線留在路徑', () {
      final target = parseLinktext(r'川越\|小江戶');
      expect(target.path, '川越');
      expect(target.alias, '小江戶');
    });

    test('沒有 alias 的顯示文字', () {
      expect(parseLinktext('預定資訊/住宿').displayText, '預定資訊/住宿');
      expect(parseLinktext('A#B#C').displayText, 'A > B > C');
      expect(parseLinktext('#本頁標題').displayText, '本頁標題');
      expect(parseLinktext('住宿|').displayText, '住宿');
    });
  });

  group('參考 vault 的所有連結', () {
    final index = WikiLinkIndex(vaultFiles);
    vaultLinks.forEach((link, expected) {
      test('[[$link]] → ${expected ?? '未解析'}', () {
        final path = parseLinktext(link).path;
        for (final source in ['00_總覽.md', '01_行程/D11_2025-10-27_返台.md']) {
          expect(index.resolve(path, sourcePath: source), expected);
        }
      });
    });
  });

  group('WikiLinkIndex.resolve', () {
    test('空路徑指向來源筆記本身', () {
      final index = WikiLinkIndex(['a/x.md']);
      expect(index.resolve('', sourcePath: 'a/x.md'), 'a/x.md');
      expect(index.resolve(''), isNull);
    });

    test('不分大小寫、可含副檔名、檔名可含點', () {
      final index = WikiLinkIndex(['Dir/Note.md', 'img/Map.PNG', 'v1.2 筆記.md']);
      expect(index.resolve('dir/NOTE'), 'Dir/Note.md');
      expect(index.resolve('note.md'), 'Dir/Note.md');
      expect(index.resolve('map.png'), 'img/Map.PNG');
      expect(index.resolve('map'), isNull);
      expect(index.resolve('v1.2 筆記'), 'v1.2 筆記.md');
    });

    test('檔名必須完整相符，不做檔名的部分比對', () {
      final index = WikiLinkIndex(['03_代購/東京代購.md']);
      expect(index.resolve('代購'), isNull);
    });

    test('資料夾不符時不解析', () {
      final index = WikiLinkIndex(['02_預定資訊/住宿.md']);
      expect(index.resolve('其他資料夾/住宿'), isNull);
    });

    test('同名檔案：根目錄完全相符 > 同資料夾 > 路徑較短', () {
      final withRoot = WikiLinkIndex(['b/a.md', 'a.md']);
      expect(withRoot.resolve('a', sourcePath: 'b/x.md'), 'a.md');

      final nested = WikiLinkIndex(['deep/folder/a.md', 'b/a.md', 'cc/a.md']);
      expect(nested.resolve('a', sourcePath: 'cc/x.md'), 'cc/a.md');
      expect(
        nested.resolve('a', sourcePath: 'deep/folder/x.md'),
        'deep/folder/a.md',
      );
      expect(nested.resolve('a', sourcePath: 'zzz/x.md'), 'b/a.md');
    });

    test('相對路徑', () {
      final index = WikiLinkIndex(['a/n.md', 'a/b/n.md', 'n.md']);
      expect(index.resolve('./n', sourcePath: 'a/b/x.md'), 'a/b/n.md');
      expect(index.resolve('../n', sourcePath: 'a/b/x.md'), 'a/n.md');
      expect(index.resolve('../../n', sourcePath: 'a/b/x.md'), 'n.md');
      expect(index.resolve('./../n', sourcePath: 'a/b/x.md'), 'a/n.md');
      expect(index.resolve('./n', sourcePath: 'x.md'), 'n.md');
    });

    test('/ 開頭必須完全相符', () {
      final index = WikiLinkIndex(['02_預定資訊/住宿.md']);
      expect(index.resolve('/02_預定資訊/住宿'), '02_預定資訊/住宿.md');
      expect(index.resolve('/預定資訊/住宿'), isNull);
    });
  });

  group('findHeadingIndex', () {
    const headings = [
      (level: 2, text: '🚆 Sunrise 出雲 臥鋪列車｜備案整理'),
      (level: 3, text: '✅ 原計畫（首選方案）'),
      (level: 2, text: '其他'),
      (level: 3, text: '備案: A/B'),
    ];

    test('emoji 與全形符號', () {
      expect(findHeadingIndex(headings, '#🚆 Sunrise 出雲 臥鋪列車｜備案整理'), 0);
      expect(findHeadingIndex(headings, '#✅ 原計畫（首選方案）'), 1);
    });

    test('忽略標點、空白與大小寫', () {
      expect(findHeadingIndex(headings, '#備案 a b'), 3);
    });

    test('巢狀標題依序比對', () {
      expect(findHeadingIndex(headings, '#其他#備案 A B'), 3);
      expect(findHeadingIndex(headings, '#備案 A B#其他'), isNull);
    });

    test('找不到或區塊連結', () {
      expect(findHeadingIndex(headings, '#不存在'), isNull);
      expect(findHeadingIndex(headings, '#^abc'), isNull);
      expect(findHeadingIndex(headings, ''), isNull);
    });
  });
}

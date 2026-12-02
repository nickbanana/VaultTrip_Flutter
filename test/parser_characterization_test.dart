import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/services/markdown_parser_service.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_template_adapter.dart';

/// 解析器的「現況行為」測試：以內建 schema 解析各種寫法，逐項固定解析結果。
///
/// 目的是在把 parser 改成直接讀 schema 之前，先把行為釘住；重構後這份測試
/// 必須維持全綠。只有 [parse] 這個入口會跟著實作改變，期望值不該動。
/// 其中標示「現況」的是目前行為，不一定是理想行為；若重構時刻意改變，
/// 請連同期望值一起改並在 commit 說明。
final _schema = SchemaLoader().parse(
  File('assets/schemas/trip_schema_v1.yml').readAsStringSync(),
);

ParsedNote parse(String content, {String path = 'trip/note.md'}) {
  final service = MarkdownParserService();
  final t = const SchemaTemplateAdapter().toTemplates(_schema);
  final blueprints = service.analyzeTemplates(
    itineraryTplContent: t.itinerary,
    itineraryDayTplContent: t.itineraryDay,
    locationListTplContent: t.locationList,
    locationItemTplContent: t.locationItem,
    locationItemIdentityKey: _schema.placeItem.roles[ItemRole.placeId]?.single,
  );
  return service.parseContent(
    filePath: path,
    content: content,
    allBlueprints: blueprints,
  );
}

Map<String, dynamic> itineraryData(String content) =>
    (parse(content) as ItineraryNote).data;

Map<String, dynamic> locationData(String content) =>
    (parse(content) as LocationNote).data;

void main() {
  group('筆記種類判斷', () {
    test('有單日標題 → 行程筆記', () {
      expect(parse('## 📋 行程概要\n### 📆 2025/03/01（六）\n'), isA<ItineraryNote>());
    });

    test('H2 以景點清單的 emoji 開頭 → 景點清單筆記', () {
      expect(parse('## 🏨 住宿\n### 飯店\n'), isA<LocationNote>());
    });

    test('都不符合 → 一般筆記，保留原文', () {
      final note = parse('# 一般\n## 標題\n內容\n') as GenericNote;
      expect(note.rawContent, '# 一般\n## 標題\n內容\n');
    });

    test('同時像兩種時，行程優先', () {
      expect(
        parse('## 🏨 住宿\n### 📆 2025/03/01（六）\n'),
        isA<ItineraryNote>(),
      );
    });

    test('現況：一般筆記只要有 H2 以景點清單的 emoji 開頭（如 📝），就被當成景點清單', () {
      final note = parse('# 隨手記\n## 📝 想法\n內容\n');
      expect(note, isA<LocationNote>());
      expect((note as LocationNote).data, {'📝 想法': '內容'});
    });
  });

  group('標題', () {
    test('取第一個 H1', () {
      expect(parse('# 日本\n## 標題\n').title, '日本');
    });

    test('沒有 H1 用檔名（不含副檔名）', () {
      expect(parse('## 標題\n', path: 'a/b/東京.md').title, '東京');
    });
  });

  group('行程筆記', () {
    test('區塊、單日項目與內容', () {
      final data = itineraryData(
        '# 日本\n'
        '前言文字\n'
        '\n'
        '## 📋 行程概要\n'
        '\n'
        '開頭說明\n'
        '\n'
        '### 📆 2025/03/01（六）\n'
        '- 早餐\n'
        '\n'
        '- 午餐\n'
        '\n'
        '### 📆 2025/03/02（日）\n'
        '\n'
        '## ✈️ 航班資訊\n'
        '\n'
        '- 無\n'
        '- 第二行\n'
        '\n'
        '## 🚇 交通安排\n',
      );
      expect(data, {
        '📋 行程概要': [
          {'年': '2025', '月': '03', '日': '01', '星期幾': '六', '內容': '- 早餐\n\n- 午餐'},
          {'年': '2025', '月': '03', '日': '02', '星期幾': '日'},
        ],
        '✈️ 航班資訊': '- 無\n- 第二行',
        '🚇 交通安排': '',
      });
    });

    test('第一個 H2 之前的文字，以及項目區塊裡第一個項目之前的文字，不會出現在結果', () {
      final data = itineraryData(
        '前言\n## 📋 行程概要\n開頭說明\n### 📆 2025/03/01（六）\n- a\n',
      );
      expect(data.keys, ['📋 行程概要']);
      expect((data['📋 行程概要'] as List).single, containsPair('內容', '- a'));
    });

    test('不在 schema 的 H2 也會保留為文字區塊', () {
      final data = itineraryData(
        '## 📋 行程概要\n### 📆 2025/03/01（六）\n## 未知區塊\n\n文字\n',
      );
      expect(data['未知區塊'], '文字');
    });

    test('同名 H2 重複出現時合併：項目接在後面、文字以換行接起來', () {
      final data = itineraryData(
        '## 📋 行程概要\n### 📆 2025/03/01（六）\n'
        '## 🛏️ 住宿\n甲\n## 🚇 交通安排\n車\n## 🛏️ 住宿\n乙\n## 📋 行程概要\n'
        '### 📆 2025/03/02（日）\n- 後來補的\n',
      );
      expect(data['🛏️ 住宿'], '甲\n乙');
      expect(data['📋 行程概要'], [
        {'年': '2025', '月': '03', '日': '01', '星期幾': '六'},
        {'年': '2025', '月': '03', '日': '02', '星期幾': '日', '內容': '- 後來補的'},
      ]);
    });

    test('合併時空白的文字區塊不會多出空行', () {
      final data = itineraryData(
        '## 📋 行程概要\n### 📆 2025/03/01（六）\n## 🛏️ 住宿\n## 🛏️ 住宿\n乙\n',
      );
      expect(data['🛏️ 住宿'], '乙');
    });

    test('換行是 CRLF 也能解析，行尾不留 \\r', () {
      final data = itineraryData(
        '## 📋 行程概要\r\n### 📆 2025/03/01（六）\r\n- 早餐\r\n',
      );
      expect(data['📋 行程概要'], [
        {'年': '2025', '月': '03', '日': '01', '星期幾': '六', '內容': '- 早餐'},
      ]);
    });
  });

  group('景點清單筆記', () {
    test('欄位、座標拆成緯度與經度、續行與空行後的文字進「內容」', () {
      final data = locationData(
        '# 清單\n'
        '## 🏨 住宿\n'
        '雜訊\n'
        '### 飯店\n'
        '- 網址：https://x.test/?q=1,2\n'
        '- 地址：某地\n'
        '- 經緯度：35.1, 139.2\n'
        '- 地圖ID：abc\n'
        '- 預算：1000\n'
        '- [x] 已預約\n'
        '- 備註：好\n'
        '  - 續行\n'
        '\n'
        '空行後文字\n'
        '### 無欄位\n'
        '## 🧳 行李寄放\n',
      );
      expect(data, {
        '🏨 住宿': [
          {
            '景點名稱': '飯店',
            '網址': 'https://x.test/?q=1,2',
            '地址': '某地',
            '緯度': '35.1',
            '經度': '139.2',
            'placeId': 'abc',
            '預算': '1000',
            '已預約': 'x',
            '備註': '好',
            '內容': '- 續行\n\n空行後文字',
          },
          {'景點名稱': '無欄位'},
        ],
        '🧳 行李寄放': [],
      });
    });

    test('欄位順序可以和 schema 不同', () {
      final data = locationData(
        '## 🗺️ 周邊地點\n### 亂序\n- 備註：先\n- 地址：後\n## 🧳 行李寄放\n',
      );
      expect(data['🗺️ 周邊地點'], [
        {'景點名稱': '亂序', '備註': '先', '地址': '後'},
      ]);
    });

    test('檔案最後一個項目有沒有結尾換行，解析結果相同（沒有內容就沒有「內容」）', () {
      for (final text in ['## 🗺️ 周邊地點\n### 甲\n- 地址：後\n', '## 🗺️ 周邊地點\n### 甲\n- 地址：後']) {
        expect(locationData(text)['🗺️ 周邊地點'], [
          {'景點名稱': '甲', '地址': '後'},
        ]);
      }
    });

    test('項目後面只有空行時，沒有「內容」', () {
      final data = locationData('## 🗺️ 周邊地點\n### 甲\n- 地址：後\n\n\n## 🧳 行李寄放\n');
      expect(data['🗺️ 周邊地點'], [
        {'景點名稱': '甲', '地址': '後'},
      ]);
    });

    test('核取方塊：[ ] 為空字串、[x] 為 x，其他待辦不是欄位', () {
      final data = locationData(
        '## 🏨 住宿\n'
        '### A\n- [ ] 已預約\n'
        '### B\n- [x] 已預約\n'
        '### C\n- [ ] 其他待辦\n- 預算：\n',
      );
      expect(data['🏨 住宿'], [
        {'景點名稱': 'A', '已預約': ''},
        {'景點名稱': 'B', '已預約': 'x'},
        {'景點名稱': 'C', '預算': '', '內容': '- [ ] 其他待辦'},
      ]);
    });

    test('沒有項目的區塊是文字，裡面的 ### 不會變成項目', () {
      final data = locationData('## 🏨 住宿\n### 飯店\n## 📝 備註\n### 這是文字\n自由內容\n');
      expect(data['📝 備註'], '### 這是文字\n自由內容');
    });

    test('同名區塊合併時，placeId 相同的景點併成一個；沒有 placeId 的一律保留', () {
      final data = locationData(
        '## 🏨 住宿\n'
        '### 甲\n- 地圖ID：p1\n- 備註：先\n'
        '### 無ID一\n'
        '## 🗺️ 周邊地點\n'
        '### 乙\n- 地圖ID：p2\n'
        '## 🏨 住宿\n'
        '### 甲重複\n- 地圖ID：p1\n- 備註：後\n'
        '### 丙\n- 地圖ID：p3\n'
        '### 無ID二\n',
      );
      expect(data['🏨 住宿'], [
        {'景點名稱': '甲', 'placeId': 'p1', '備註': '先'},
        {'景點名稱': '無ID一'},
        {'景點名稱': '丙', 'placeId': 'p3'},
        {'景點名稱': '無ID二'},
      ]);
      expect(data['🗺️ 周邊地點'], [
        {'景點名稱': '乙', 'placeId': 'p2'},
      ]);
    });

    test('合併：已有的值優先，缺少或空白的欄位用後面的補上', () {
      final data = locationData(
        '## 🏨 住宿\n'
        '### 甲\n- 地圖ID：p1\n- 地址：\n- 預算：\n- [ ] 已預約\n- 備註：先\n'
        '## 🏨 住宿\n'
        '### 甲\n- 地圖ID：p1\n- 地址：新地址\n- 預算：1000\n- [x] 已預約\n- 備註：後\n',
      );
      expect(data['🏨 住宿'], [
        {
          '景點名稱': '甲',
          'placeId': 'p1',
          '地址': '新地址',
          '預算': '1000',
          '已預約': 'x',
          '備註': '先',
        },
      ]);
    });

    test('合併：「內容」兩邊都有且不同時以空行接起來，相同則不重複', () {
      final data = locationData(
        '## 🏨 住宿\n### 甲\n- 地圖ID：p1\n補充一\n'
        '## 🏨 住宿\n### 甲\n- 地圖ID：p1\n補充二\n'
        '## 🏨 住宿\n### 甲\n- 地圖ID：p1\n補充二\n',
      );
      expect((data['🏨 住宿'] as List).single['內容'], '補充一\n\n補充二');
    });

    test('沒有合併時，同一區塊內 placeId 相同的景點都保留', () {
      final data = locationData(
        '## 🏨 住宿\n### 甲\n- 地圖ID：p1\n### 甲二\n- 地圖ID：p1\n',
      );
      expect((data['🏨 住宿'] as List).length, 2);
    });
  });
}

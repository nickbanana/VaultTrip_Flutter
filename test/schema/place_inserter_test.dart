import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/services/schema/place_inserter.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';

final _schema = SchemaLoader().parse(
  File('assets/schemas/trip_schema_v1.yml').readAsStringSync(),
);

const _item = '### 乙\n- 網址：\n- 地址：\n- 地圖ID：\n- 預算：\n- [ ] 已預約\n- 備註：';

String insert(
  String content, {
  String section = '🏨 住宿',
  Map<String, String> values = const {'景點名稱': '乙'},
}) {
  final after = insertPlaceItem(
    content: content,
    schema: _schema,
    sectionHeading: section,
    values: values,
  );
  _expectInsertionOnly(content, after);
  return after;
}

/// [after] 必須是在 [before] 某處插入一段文字的結果
void _expectInsertionOnly(String before, String after) {
  var prefix = 0;
  while (prefix < before.length && before[prefix] == after[prefix]) {
    prefix++;
  }
  var suffix = 0;
  while (suffix < before.length &&
      before[before.length - 1 - suffix] == after[after.length - 1 - suffix]) {
    suffix++;
  }
  expect(prefix + suffix, greaterThanOrEqualTo(before.length), reason: after);
}

Map<String, dynamic> parsedData(String content) =>
    (SchemaParser(_schema).parse(filePath: 'a.md', content: content)
            as LocationNote)
        .data;

void main() {
  test('插在區塊最後一個項目之後，空欄位保留標籤、名稱去空白', () {
    const before = '## 🏨 住宿\n\n\n### 甲\n- 備註：\n\n\n## 📝 備註\n';
    final after = insert(before, values: {'景點名稱': ' 乙 ', '備註': '早到'});
    expect(
      after,
      '## 🏨 住宿\n\n\n### 甲\n- 備註：\n\n$_item早到\n\n\n## 📝 備註\n',
    );
  });

  test('有座標時寫出經緯度行，位置在地址之後', () {
    final after = insert(
      '## 🏨 住宿\n',
      values: {'景點名稱': '乙', '緯度': '35.1', '經度': '139.2'},
    );
    expect(after, contains('- 地址：\n- 經緯度：35.1, 139.2\n- 地圖ID：'));
  });

  test('空區塊：H2 後與下一區塊前各兩個空行', () {
    expect(
      insert('## 🏨 住宿\n\n\n## 📝 備註\n'),
      '## 🏨 住宿\n\n\n$_item\n\n\n## 📝 備註\n',
    );
  });

  test('下一區塊緊貼著時補足空行', () {
    expect(
      insert('## 🏨 住宿\n## 📝 備註\n'),
      '## 🏨 住宿\n\n\n$_item\n\n\n## 📝 備註\n',
    );
  });

  test('檔尾、沒有換行', () {
    expect(insert('## 🏨 住宿'), '## 🏨 住宿\n\n\n$_item');
  });

  test('CRLF：不混入單獨的 LF', () {
    final after = insert(
      '## 🏨 住宿\r\n\r\n\r\n### 甲\r\n- 備註：\r\n\r\n\r\n## 📝 備註\r\n',
    );
    expect(after.replaceAll('\r\n', ''), isNot(contains('\n')));
    expect(after, contains('- 備註：\r\n\r\n### 乙\r\n'));
  });

  test('解析回來：該區塊多一筆，欄位值一致', () {
    final after = insert(
      '## 🏨 住宿\n\n\n### 甲\n- 備註：\n',
      values: {
        '景點名稱': '乙',
        '網址': ' https://example.com ',
        '地址': '台北',
        '緯度': '35.1',
        '經度': '139.2',
        'placeId': 'ChIJ_x',
        '預算': '1200',
        '已預約': 'x',
        '備註': '早到',
      },
    );
    final items = parsedData(after)['🏨 住宿'] as List;
    expect(items, hasLength(2));
    expect(items.last, {
      '景點名稱': '乙',
      '網址': 'https://example.com',
      '地址': '台北',
      '緯度': '35.1',
      '經度': '139.2',
      'placeId': 'ChIJ_x',
      '預算': '1200',
      '已預約': 'x',
      '備註': '早到',
    });
  });

  test('多行備註：第一行在欄位，其餘是內容', () {
    final after = insert(
      '## 🏨 住宿\n',
      values: {'景點名稱': '乙', '備註': '第一行\r\n第二行'},
    );
    final item = (parsedData(after)['🏨 住宿'] as List).single as Map;
    expect(item['備註'], '第一行');
    expect(item['內容'], '第二行');
  });

  test('重複區塊插在第一個', () {
    expect(
      insert('## 🏨 住宿\n\n\n## 🏨 住宿\n'),
      '## 🏨 住宿\n\n\n$_item\n\n\n## 🏨 住宿\n',
    );
  });

  test('區塊不存在或不是放景點的區塊', () {
    for (final section in ['🍜 美食推薦', '📝 備註']) {
      expect(
        () => insert('## 🏨 住宿\n## 📝 備註\n', section: section),
        throwsA(isA<PlaceInsertException>()),
        reason: section,
      );
    }
  });

  test('預算與 App 讀取規則一致：接受千分位，拒絕非有限數字', () {
    String? check(String budget) =>
        validatePlaceValues(_schema.placeItem, {'景點名稱': '乙', '預算': budget});
    expect(check('1,000'), isNull);
    for (final bad in ['NaN', 'Infinity', '1e400']) {
      expect(check(bad), isNotNull, reason: bad);
    }
  });

  test('不合法的值：validatePlaceValues 回報、insertPlaceItem 丟例外', () {
    final bad = <Map<String, String>>[
      {'景點名稱': '   '},
      {'景點名稱': '甲\n乙'},
      {'景點名稱': '乙', '地址': 'a\nb'},
      {'景點名稱': '乙', '備註': 'a\n  ## b'},
      {'景點名稱': '乙', '備註': 'a\n- 地址：x'},
      {'景點名稱': '乙', '備註': 'a\n- [x] 已預約'},
      {'景點名稱': '乙', '預算': 'abc'},
      {'景點名稱': '乙', '緯度': '35.1'},
    ];
    for (final values in bad) {
      expect(
        validatePlaceValues(_schema.placeItem, values),
        isNotNull,
        reason: '$values',
      );
      expect(
        () => insert('## 🏨 住宿\n', values: values),
        throwsA(isA<PlaceInsertException>()),
        reason: '$values',
      );
    }
    expect(validatePlaceValues(_schema.placeItem, {'景點名稱': '乙'}), isNull);
  });
}

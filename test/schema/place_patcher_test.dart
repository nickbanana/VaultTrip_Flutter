import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/services/schema/place_inserter.dart';
import 'package:vault_trip/services/schema/place_locator.dart';
import 'package:vault_trip/services/schema/place_patcher.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';

final _schema = SchemaLoader().parse(
  File('assets/schemas/trip_schema_v1.yml').readAsStringSync(),
);

PlaceRef _ref(String content, [int index = 0]) {
  final blocks = findPlaceBlocks(content, _schema);
  final block = blocks[index];
  return PlaceRef(
    section: block.section,
    raw: block.raw,
    occurrence: blocks
        .take(index)
        .where((b) => b.section == block.section && b.raw == block.raw)
        .length,
  );
}

String _update(String content, Map<String, String> changes) => updatePlace(
  content: content,
  schema: _schema,
  ref: _ref(content),
  changes: changes,
);

Map<String, String> _editable(String content) =>
    editablePlaceValues(_schema.placeItem, _ref(content).raw);

const _old =
    '## 🏨 住宿\n\n\n### 甲\n- 網址：u\n- 地址：\n  - 地圖ID：id\n手寫\n- 備註：一\n二\n\n三\n';

void main() {
  group('改欄位', () {
    test('改一個欄位只換那一行', () {
      expect(
        _update(_old, {'地址': '東京'}),
        _old.replaceFirst('- 地址：', '- 地址：東京'),
      );
    });

    test('保留縮排', () {
      expect(
        _update(_old, {'placeId': 'new'}),
        _old.replaceFirst('  - 地圖ID：id', '  - 地圖ID：new'),
      );
    });

    test('改名稱改標題行', () {
      expect(_update(_old, {'景點名稱': '乙'}), _old.replaceFirst('### 甲', '### 乙'));
    });

    test('預填值含多行備註的續行與空行', () {
      final values = _editable(_old);
      expect(values['景點名稱'], '甲');
      expect(values['placeId'], 'id');
      expect(values['預算'], '');
      expect(values['備註'], '一\n二\n\n三');
    });

    test('備註整段取代，前面的手寫文字不動', () {
      expect(
        _update(_old, {'備註': '新'}),
        _old.replaceFirst('- 備註：一\n二\n\n三', '- 備註：新'),
      );
    });

    test('清空值保留標籤行', () {
      expect(_update(_old, {'網址': ''}), _old.replaceFirst('- 網址：u', '- 網址：'));
    });

    test('清空座標移除整行', () {
      const content = '## 🏨 住宿\n### 甲\n- 經緯度：1, 2\n- 備註：\n';
      expect(
        _update(content, {'緯度': '', '經度': ''}),
        '## 🏨 住宿\n### 甲\n- 備註：\n',
      );
    });

    test('清空檔尾的座標行不留多餘換行', () {
      const content = '## 🏨 住宿\n### 甲\n- 經緯度：1, 2';
      expect(_update(content, {'緯度': '', '經度': ''}), '## 🏨 住宿\n### 甲');
    });

    test('補插缺少的欄位行在 schema 順序的位置', () {
      expect(
        _update(_old, {'預算': '500', '已預約': 'x'}),
        _old.replaceFirst(
          '  - 地圖ID：id\n',
          '  - 地圖ID：id\n- 預算：500\n- [x] 已預約\n',
        ),
      );
    });

    test('空值與未勾選不補插', () {
      expect(_update(_old, {'預算': '', '已預約': ''}), _old);
    });

    test('沒有備註行：備註框空白，改備註時加在段落最後，手寫文字不動', () {
      const content = '## 🏨 住宿\n### 甲\n- 地址：a\n手寫';
      expect(_editable(content)['備註'], '');
      final after = _update(content, {'備註': '新'});
      expect(after, '$content\n- 備註：新');
      expect(_editable(after)['備註'], '新');
    });

    test('重複的欄位行改最後一個', () {
      const content = '## 🏨 住宿\n### 甲\n- 地址：a\n- 地址：b\n- 備註：c\n- 備註：d\n';
      expect(_editable(content)['地址'], 'b');
      expect(
        _update(content, {'地址': 'B', '備註': 'D'}),
        '## 🏨 住宿\n### 甲\n- 地址：a\n- 地址：B\n- 備註：c\n- 備註：D\n',
      );
    });

    test('CRLF：表單看到 \\n，寫回是 CRLF', () {
      final content = _old.replaceAll('\n', '\r\n');
      expect(_editable(content)['備註'], '一\n二\n\n三');
      final after = _update(content, {'備註': '甲\n乙', '預算': '5'});
      expect(
        after,
        _old
            .replaceFirst('- 備註：一\n二\n\n三', '- 備註：甲\n乙')
            .replaceFirst('  - 地圖ID：id\n', '  - 地圖ID：id\n- 預算：5\n')
            .replaceAll('\n', '\r\n'),
      );
    });

    test('沒改的壞預算不擋其他修改', () {
      const content = '## 🏨 住宿\n### 甲\n- 地址：\n- 預算：約500\n';
      expect(
        _update(content, {'地址': 'a'}),
        content.replaceFirst('- 地址：', '- 地址：a'),
      );
    });

    test('改壞的值丟 PlaceInsertException', () {
      for (final changes in [
        {'預算': 'abc'},
        {'景點名稱': ' '},
        {'備註': 'a\n# x'},
        {'緯度': '1', '經度': ''},
      ]) {
        expect(
          () => _update(_old, changes),
          throwsA(isA<PlaceInsertException>()),
          reason: '$changes',
        );
      }
    });

    test('ref 對不上丟 PlaceNotFoundException', () {
      expect(
        () => updatePlace(
          content: _old.replaceFirst('手寫', '改了'),
          schema: _schema,
          ref: _ref(_old),
          changes: {'地址': 'a'},
        ),
        throwsA(isA<PlaceNotFoundException>()),
      );
    });
  });
}

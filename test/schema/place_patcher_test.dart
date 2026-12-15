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

    test('模板留下的空座標行：補座標時直接換成有值的那行，不多出一行', () {
      const content = '## 🏨 住宿\n### 甲\n- 網址：\n- 經緯度：\n- 地圖ID：\n- 備註：\n';
      expect(
        _update(content, {'緯度': '35.1', '經度': '139.2'}),
        '## 🏨 住宿\n### 甲\n- 網址：\n- 經緯度：35.1, 139.2\n- 地圖ID：\n- 備註：\n',
      );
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
        {'備註': 'a\n## x'},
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

  const three =
      '## 🏨 住宿\n\n\n### 甲\n\n### 乙\n手寫\n\n### 丙\n\n\n## 🍜 美食推薦\n\n\n## 📝 備註\n';

  PlaceRef named(String content, String name) => _ref(
    content,
    findPlaceBlocks(content, _schema).indexWhere((b) => b.data['景點名稱'] == name),
  );
  String delete(String content, String name) =>
      deletePlace(content: content, schema: _schema, ref: named(content, name));
  String move(
    String content,
    String name,
    String target, {
    Map<String, String> changes = const {},
  }) => updatePlace(
    content: content,
    schema: _schema,
    ref: named(content, name),
    changes: changes,
    targetSection: target,
  );

  group('刪除', () {
    test('刪中間', () {
      expect(delete(three, '乙'), three.replaceFirst('### 乙\n手寫\n\n', ''));
    });

    test('刪第一個', () {
      expect(delete(three, '甲'), three.replaceFirst('### 甲\n\n', ''));
    });

    test('刪最後一個', () {
      expect(delete(three, '丙'), three.replaceFirst('\n\n### 丙', ''));
    });

    test('刪唯一一個保留 H2', () {
      expect(
        delete('## 🏨 住宿\n\n\n### 甲\n\n\n## 📝 備註\n', '甲'),
        '## 🏨 住宿\n\n\n## 📝 備註\n',
      );
    });

    test('刪檔尾：保留原本有沒有結尾換行', () {
      expect(delete('## 🏨 住宿\n\n\n### 甲', '甲'), '## 🏨 住宿');
      expect(delete('## 🏨 住宿\n### 甲\n\n### 乙\n', '乙'), '## 🏨 住宿\n### 甲\n');
    });

    test('完全相同的兩段只刪指定那一段', () {
      const content = '## 🏨 住宿\n### 甲\n\n### 乙\n\n### 甲\n';
      expect(
        deletePlace(content: content, schema: _schema, ref: _ref(content, 2)),
        '## 🏨 住宿\n### 甲\n\n### 乙\n',
      );
    });
  });

  group('換區塊', () {
    const moved =
        '## 🏨 住宿\n\n\n### 甲\n\n### 丙\n\n\n## 🍜 美食推薦\n\n\n### 乙\n手寫\n\n\n## 📝 備註\n';

    test('搬到空區塊：原文照搬，版面正確', () {
      expect(move(three, '乙', '🍜 美食推薦'), moved);
    });

    test('搬移同時改欄位', () {
      expect(
        move(three, '乙', '🍜 美食推薦', changes: {'景點名稱': '丁'}),
        moved.replaceFirst('### 乙', '### 丁'),
      );
    });

    test('目標區塊同名多次用第一個', () {
      const content = '## 🏨 住宿\n### 甲\n## 🍜 美食推薦\n## 🍜 美食推薦\n### 乙\n';
      final after = move(content, '甲', '🍜 美食推薦');
      expect(after.indexOf('### 甲'), lessThan(after.lastIndexOf('## 🍜')));
    });

    test('目標是原區塊：不搬移', () {
      expect(move(three, '乙', '🏨 住宿'), three);
    });

    test('目標不是景點區塊丟 PlaceInsertException', () {
      expect(
        () => move(three, '乙', '📝 備註'),
        throwsA(isA<PlaceInsertException>()),
      );
    });

    test('CRLF 搬移與刪除不出現單獨的 \\n', () {
      final content = three.replaceAll('\n', '\r\n');
      expect(move(content, '乙', '🍜 美食推薦'), moved.replaceAll('\n', '\r\n'));
      expect(delete(content, '乙'), delete(three, '乙').replaceAll('\n', '\r\n'));
    });
  });

  group('審查修正', () {
    const nested = '## 🏨 住宿\n### 甲\n- 備註：\n  - 早上去\n  - 要預約\n';

    test('標籤行空白的備註：子清單維持在續行、縮排不變', () {
      final value = _editable(nested)['備註']!;
      expect(_update(nested, {'備註': '$value\n  - 帶護照'}), '$nested  - 帶護照\n');
    });

    test('備註裡的 #標籤 與 #### 小標不擋儲存', () {
      const content = '## 🏨 住宿\n### 甲\n- 備註：a\n#東京 #美食\n#### 小標\n';
      expect(
        _update(content, {'備註': 'a!\n#東京 #美食\n#### 小標'}),
        content.replaceFirst('- 備註：a', '- 備註：a!'),
      );
    });

    test('備註續行是 H2 或景點標題仍然擋下', () {
      for (final line in ['## x', '### x', '- 地址：x']) {
        expect(
          () => _update(nested, {'備註': 'a\n$line'}),
          throwsA(isA<PlaceInsertException>()),
          reason: line,
        );
      }
    });
  });
}

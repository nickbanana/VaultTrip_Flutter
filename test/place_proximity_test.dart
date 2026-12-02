import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/models/place_proximity.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';

final _schema = SchemaLoader().parse(
  File('assets/schemas/trip_schema_v1.yml').readAsStringSync(),
);

LocationNote _note(List<Map<String, dynamic>> items) => LocationNote(
  filePath: 'a.md',
  title: 'a',
  data: {'🏨 住宿': items, '📝 備註': '文字'},
);

void main() {
  final item = _schema.placeItem;
  // 緯度差 0.001 約 111 公尺
  final note = _note([
    {'景點名稱': 'ABC', '緯度': '35.0', '經度': '139.0'},
    {'景點名稱': '遠', '緯度': '35.01', '經度': '139.0'},
  ]);
  bool duplicate(String name, {double? latitude, String placeId = ''}) =>
      isLikelyDuplicate(
        note,
        item,
        name: name,
        placeId: placeId,
        point: latitude == null
            ? null
            : (latitude: latitude, longitude: 139.0),
      );

  test('distanceMeters', () {
    expect(
      distanceMeters(
        (latitude: 35.0, longitude: 139.0),
        (latitude: 35.001, longitude: 139.0),
      ),
      closeTo(111, 1),
    );
  });

  test('名稱相同（不分大小寫與前後空白）', () {
    expect(duplicate(' abc '), isTrue);
    expect(duplicate('別的'), isFalse);
  });

  test('50 公尺內算重複，超過不算', () {
    expect(duplicate('別的', latitude: 35.00036), isTrue); // 約 40 公尺
    expect(duplicate('別的', latitude: 35.00054), isFalse); // 約 60 公尺
  });

  test('地圖ID 相同；空的不算', () {
    final withId = _note([
      {'景點名稱': '甲', 'placeId': 'ChIJ_1'},
      {'景點名稱': '乙', 'placeId': ''},
    ]);
    bool check(String id) =>
        isLikelyDuplicate(withId, item, name: '丙', placeId: id);
    expect(check('ChIJ_1'), isTrue);
    expect(check(''), isFalse);
  });

  test('nearestDistance 取最近；沒有座標為 null', () {
    final here = (latitude: 35.009, longitude: 139.0);
    expect(nearestDistance(note, item, here), closeTo(111, 1));
    expect(
      nearestDistance(
        _note([
          {'景點名稱': '甲'},
        ]),
        item,
        here,
      ),
      isNull,
    );
  });
}

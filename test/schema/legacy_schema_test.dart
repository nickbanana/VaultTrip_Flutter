import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';

// 與舊版四份模板等價的 schema（凍結的副本）：確保舊格式的旅途資料夾持續可用
const _schemaPath = 'test/fixtures/schemas/legacy_equivalent.yml';
const _sampleDir = 'test/fixtures/sample_trip';

String _read(String path) => File(path).readAsStringSync();

void main() {
  final schema = SchemaLoader().parse(_read(_schemaPath));
  final parser = SchemaParser(schema);

  group('等價 schema（凍結副本）', () {
    test('可以被載入，版本為 1', () {
      expect(schema.version, 1);
      expect(schema.itinerary.sections.length, 6);
      expect(schema.placeList.sections.length, 7);
      expect(schema.placeItem.fields.map((f) => f.label).toList(), [
        '網址',
        '地址',
        '分類',
        '經緯度',
        '地圖ID',
        '備註',
      ]);
      expect(schema.placeItem.fields[3].type, FieldType.latlng);
      expect(schema.placeItem.fields[3].keys, ['緯度', '經度']);
    });
  });

  group('解析（以虛構的範例筆記）', () {
    ParsedNote parse(String fileName) => parser.parse(
      filePath: fileName,
      content: _read('$_sampleDir/$fileName'),
    );

    test('行程筆記', () {
      final note =
          parse('itinerary_sample.md') as ItineraryNote;
      final days = note.data['📋 行程概要'] as List;
      expect(days.length, 2);
      final first = days.first as Map;
      expect(first['年'], '2025');
      expect(first['月'], '03');
      expect(first['日'], '01');
      expect(first['星期幾'], '六');
      expect(first['內容'], startsWith('- 早餐後整理行李'));
      expect(first['內容'], contains('[[預定資訊/住宿]]'));
      expect(note.data['✈️ 航班資訊'], '- 無');
    });

    test('景點清單筆記', () {
      final note =
          parse('location_list_sample.md') as LocationNote;

      final hotel = (note.data['🏨 住宿'] as List).single as Map;
      expect(hotel['景點名稱'], '示範飯店');
      expect(hotel['緯度'], '35.0001000');
      expect(hotel['經度'], '139.0001000');
      expect(hotel['placeId'], 'ChIJ_FAKE_0001');
      expect(hotel['備註'], '', reason: '空的「備註：」要保留為空字串');

      final nearby = note.data['🗺️ 周邊地點'] as List;
      expect(nearby.length, 2);
      final shrine = nearby.first as Map;
      expect(shrine['備註'], '御朱印，早上人少');
      expect(shrine['內容'], '- 續行說明：不屬於任何欄位的內容');

      expect((note.data['🍜 美食推薦'] as List).length, 2);
      expect(note.data['🧳 行李寄放'], isEmpty);
    });
  });

  group('SchemaLoader 驗證', () {
    String withReplaced(String from, String to) {
      final source = _read(_schemaPath);
      expect(source, contains(from), reason: '測試前提：schema 內要有「$from」');
      return source.replaceFirst(from, to);
    }

    void expectInvalid(String source, String messagePart) {
      expect(
        () => SchemaLoader().parse(source),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains(messagePart),
          ),
        ),
      );
    }

    test('不是 YAML', () {
      expectInvalid('schema_version: [1', '不是有效的 YAML');
    });

    test('缺少 schema_version', () {
      expectInvalid(
        withReplaced('schema_version: 1', 'version: 1'),
        'schema_version',
      );
    });

    test('不支援的 schema_version', () {
      expectInvalid(
        withReplaced('schema_version: 1', 'schema_version: 2'),
        '不支援版本 2',
      );
    });

    test('不支援的欄位型別', () {
      expectInvalid(
        withReplaced('type: link', 'type: rainbow'),
        '不支援的型別「rainbow」',
      );
    });

    test('latlng 必須兩個 key', () {
      expectInvalid(
        withReplaced('keys: [緯度, 經度]', 'keys: [緯度]'),
        '剛好兩個 key',
      );
    });

    test('標題中的大括號必須成對', () {
      expectInvalid(
        withReplaced('"### {景點名稱}"', '"### {景點名稱"'),
        '大括號沒有成對',
      );
    });

    test('標題至少要有一個 {key}', () {
      expectInvalid(
        withReplaced('"### {景點名稱}"', '"### 固定標題"'),
        '至少要有一個 {key}',
      );
    });

    test('同一個項目內 key 不可重複', () {
      expectInvalid(
        withReplaced('key: 地址', 'key: 網址'),
        'key「網址」重複',
      );
    });

    test('標籤不可重複', () {
      expectInvalid(
        withReplaced('label: 地址', 'label: 網址'),
        '標籤重複「網址」',
      );
    });

    test('區塊標題不可重複', () {
      expectInvalid(
        withReplaced('heading: "✈️ 航班資訊"', 'heading: "📋 行程概要"'),
        '標題重複',
      );
    });

    test('行程筆記的項目只能是 day_item', () {
      expectInvalid(
        withReplaced(
          '''      - heading: "📋 行程概要"
        items: day_item''',
          '''      - heading: "📋 行程概要"
        items: place_item''',
        ),
        '只能是「day_item」',
      );
    });
  });
}

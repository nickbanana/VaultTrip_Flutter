import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/models/parsing_models.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/services/markdown_parser_service.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_template_adapter.dart';

// 與舊四份模板完全等價的 schema（凍結的副本，用來證明轉接機制正確）
const _schemaPath = 'test/fixtures/schemas/legacy_equivalent.yml';
const _legacyDir = 'test/fixtures/legacy_templates';
const _sampleDir = 'test/fixtures/sample_trip';

String _read(String path) => File(path).readAsStringSync();

/// 比較「有內容的行」：忽略空行與行尾空白
List<String> _contentLines(String text) => text
    .split('\n')
    .map((l) => l.trimRight())
    .where((l) => l.isNotEmpty)
    .toList();

String? _lineTemplate(LineTemplate? t) =>
    t == null ? null : '${t.regex.pattern} | ${t.placeholders.join(',')}';

String _rule(ParsingRule r) => '${r.level}|${r.key}|${r.subTemplateName}';

void _expectSameBlueprint(TemplateBlueprint actual, TemplateBlueprint expected) {
  expect(actual.name, expected.name);
  expect(actual.rules.map(_rule).toList(), expected.rules.map(_rule).toList());
  expect(
    _lineTemplate(actual.itemHeaderTemplate),
    _lineTemplate(expected.itemHeaderTemplate),
  );
  expect(actual.fingerprintRegex?.pattern, expected.fingerprintRegex?.pattern);
  expect(
    actual.itemBodyTemplates.map(_lineTemplate).toList(),
    expected.itemBodyTemplates.map(_lineTemplate).toList(),
  );
}

void main() {
  final service = MarkdownParserService();
  final schema = SchemaLoader().parse(_read(_schemaPath));
  final generated = const SchemaTemplateAdapter().toTemplates(schema);

  // 舊版：直接用四份模板檔
  final legacyBlueprints = service.analyzeTemplates(
    itineraryTplContent: _read('$_legacyDir/itinerary.md'),
    itineraryDayTplContent: _read('$_legacyDir/itinerary_day.md'),
    locationListTplContent: _read('$_legacyDir/location_list.md'),
    locationItemTplContent: _read('$_legacyDir/location_item.md'),
  );
  // 新版：由 schema.yml 產生
  final schemaBlueprints = service.analyzeTemplates(
    itineraryTplContent: generated.itinerary,
    itineraryDayTplContent: generated.itineraryDay,
    locationListTplContent: generated.locationList,
    locationItemTplContent: generated.locationItem,
  );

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

    test('產生的四份模板與舊模板檔的有效內容逐行相同', () {
      expect(
        _contentLines(generated.itinerary),
        _contentLines(_read('$_legacyDir/itinerary.md')),
      );
      expect(
        _contentLines(generated.itineraryDay),
        _contentLines(_read('$_legacyDir/itinerary_day.md')),
      );
      expect(
        _contentLines(generated.locationList),
        _contentLines(_read('$_legacyDir/location_list.md')),
      );
      expect(
        _contentLines(generated.locationItem),
        _contentLines(_read('$_legacyDir/location_item.md')),
      );
    });
  });

  group('藍圖等價', () {
    test('兩邊產生同一組藍圖', () {
      expect(schemaBlueprints.keys.toSet(), legacyBlueprints.keys.toSet());
      for (final name in legacyBlueprints.keys) {
        _expectSameBlueprint(schemaBlueprints[name]!, legacyBlueprints[name]!);
      }
    });
  });

  group('解析等價（以虛構的範例筆記）', () {
    Future<ParsedNote> parse(
      String fileName,
      Map<String, TemplateBlueprint> blueprints,
    ) async => service.parseContent(
      filePath: fileName,
      content: _read('$_sampleDir/$fileName'),
      allBlueprints: blueprints,
    );

    test('行程筆記：兩邊解析結果完全相同', () async {
      final legacy = await parse('itinerary_sample.md', legacyBlueprints);
      final fromSchema = await parse('itinerary_sample.md', schemaBlueprints);

      expect(legacy, isA<ItineraryNote>());
      expect(fromSchema, isA<ItineraryNote>());
      expect(
        (fromSchema as ItineraryNote).data,
        equals((legacy as ItineraryNote).data),
      );
    });

    test('景點清單筆記：兩邊解析結果完全相同', () async {
      final legacy = await parse('location_list_sample.md', legacyBlueprints);
      final fromSchema = await parse(
        'location_list_sample.md',
        schemaBlueprints,
      );

      expect(legacy, isA<LocationNote>());
      expect(fromSchema, isA<LocationNote>());
      expect(
        (fromSchema as LocationNote).data,
        equals((legacy as LocationNote).data),
      );
    });

    test('解析結果不是空的（避免測試空轉）：行程', () async {
      final note =
          await parse('itinerary_sample.md', schemaBlueprints) as ItineraryNote;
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

    test('解析結果不是空的（避免測試空轉）：景點', () async {
      final note =
          await parse('location_list_sample.md', schemaBlueprints)
              as LocationNote;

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

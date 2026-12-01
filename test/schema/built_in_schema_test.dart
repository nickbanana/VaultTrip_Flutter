import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/models/parsing_models.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/services/markdown_parser_service.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_template_adapter.dart';

const _builtInPath = 'assets/schemas/trip_schema_v1.yml';
const _legacyDir = 'test/fixtures/legacy_templates';
const _sampleDir = 'test/fixtures/sample_trip';

String _read(String path) => File(path).readAsStringSync();

void main() {
  final service = MarkdownParserService();
  final schema = SchemaLoader().parse(_read(_builtInPath));
  final generated = const SchemaTemplateAdapter().toTemplates(schema);

  final builtInBlueprints = service.analyzeTemplates(
    itineraryTplContent: generated.itinerary,
    itineraryDayTplContent: generated.itineraryDay,
    locationListTplContent: generated.locationList,
    locationItemTplContent: generated.locationItem,
  );
  final legacyBlueprints = service.analyzeTemplates(
    itineraryTplContent: _read('$_legacyDir/itinerary.md'),
    itineraryDayTplContent: _read('$_legacyDir/itinerary_day.md'),
    locationListTplContent: _read('$_legacyDir/location_list.md'),
    locationItemTplContent: _read('$_legacyDir/location_item.md'),
  );

  Future<ParsedNote> parse(
    String fileName,
    Map<String, TemplateBlueprint> blueprints,
  ) async => service.parseContent(
      filePath: fileName,
      content: _read('$_sampleDir/$fileName'),
      allBlueprints: blueprints,
    );

  group('內建 schema 的欄位', () {
    final labels = schema.placeItem.fields.map((f) => f.label).toList();

    test('沒有「分類」，預算與已預約在備註之前，備註永遠最後', () {
      expect(labels, ['網址', '地址', '經緯度', '地圖ID', '預算', '已預約', '備註']);
      expect(labels.last, '備註');
    });

    test('預算是數字、單位在 schema；已預約是核取方塊', () {
      final budget = schema.placeItem.fields.firstWhere((f) => f.label == '預算');
      expect(budget.type, FieldType.number);
      expect(budget.unit, '円');
      final reserved = schema.placeItem.fields.firstWhere(
        (f) => f.label == '已預約',
      );
      expect(reserved.type, FieldType.checkbox);
    });

    test('產生的景點項目模板', () {
      expect(generated.locationItem.trimRight().split('\n'), [
        '### {{景點名稱}}',
        '- 網址：{{網址}}',
        '- 地址：{{地址}}',
        '- 經緯度：{{緯度}}, {{經度}}',
        '- 地圖ID：{{placeId}}',
        '- 預算：{{預算}}',
        '- [{{已預約}}] 已預約',
        '- 備註：{{備註}}',
      ]);
    });
  });

  group('相容舊檔案', () {
    test('舊的範例行程筆記解析結果不變', () async {
      final legacy = await parse('itinerary_sample.md', legacyBlueprints);
      final current = await parse('itinerary_sample.md', builtInBlueprints);
      expect(
        (current as ItineraryNote).data,
        equals((legacy as ItineraryNote).data),
      );
    });

    test('沒有預算與預約行的舊景點清單，解析結果不變', () async {
      final legacy = await parse('location_list_sample.md', legacyBlueprints);
      final current = await parse(
        'location_list_sample.md',
        builtInBlueprints,
      );
      expect(
        (current as LocationNote).data,
        equals((legacy as LocationNote).data),
      );
    });
  });

  group('預算、已預約、移除分類', () {
    late LocationNote note;
    setUpAll(() async {
      note =
          await parse('location_list_budget_sample.md', builtInBlueprints)
              as LocationNote;
    });

    test('有值：預算為數字文字，已勾選為 x', () {
      final hotel = (note.data['🏨 住宿'] as List).single as Map;
      expect(hotel['預算'], '12000');
      expect(hotel['已預約'], 'x');
      expect(hotel['備註'], '含早餐');
    });

    test('空值：預算為空字串，未勾選為空字串', () {
      final shrine = (note.data['🗺️ 周邊地點'] as List).first as Map;
      expect(shrine['預算'], '');
      expect(shrine['已預約'], '');
      expect(shrine['備註'], '');
    });

    test('缺少預算與預約行的舊項目：欄位不存在，其餘照常解析', () {
      final old = (note.data['🗺️ 周邊地點'] as List).last as Map;
      expect(old['景點名稱'], '舊格式的景點');
      expect(old.containsKey('預算'), isFalse);
      expect(old.containsKey('已預約'), isFalse);
      expect(old['備註'], '沒有預算與預約這兩行');
    });

    test('舊檔案裡的「分類」行不再是欄位，內容原樣保留在「內容」', () {
      final old = (note.data['🗺️ 周邊地點'] as List).last as Map;
      expect(old.containsKey('分類'), isFalse);
      expect(old['內容'], '- 分類：景點');
    });

    test('一般的待辦項目不會被誤判成已預約', () async {
      final blueprint = builtInBlueprints['景點項目模板']!;
      final reserved = blueprint.itemBodyTemplates.firstWhere(
        (t) => t.placeholders.contains('已預約'),
      );
      expect(reserved.regex.hasMatch('- [x] 已預約'), isTrue);
      expect(reserved.regex.hasMatch('- [ ] 已預約'), isTrue);
      expect(reserved.regex.hasMatch('- [x] 買伴手禮'), isFalse);
    });
  });

  group('SchemaLoader：新型別驗證', () {
    String withReplaced(String from, String to) {
      final source = _read(_builtInPath);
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

    test('unit 只能用在 number', () {
      expectInvalid(
        withReplaced('''        key: 已預約
        type: checkbox''', '''        key: 已預約
        type: checkbox
        unit: 円'''),
        '只有 number 型別可以設定 unit',
      );
    });

    test('checkbox 要用 key，不是 keys', () {
      expectInvalid(
        withReplaced('''        key: 已預約
        type: checkbox''', '''        keys: [已預約]
        type: checkbox'''),
        '要用 key（一個）',
      );
    });
  });
}

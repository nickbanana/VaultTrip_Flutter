import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';

const _builtInPath = 'assets/schemas/trip_schema_v1.yml';
const _sampleDir = 'test/fixtures/sample_trip';

String _read(String path) => File(path).readAsStringSync();

void main() {
  final schema = SchemaLoader().parse(_read(_builtInPath));
  final parser = SchemaParser(schema);

  ParsedNote parse(String fileName) =>
      parser.parse(filePath: fileName, content: _read('$_sampleDir/$fileName'));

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
  });

  group('相容舊檔案', () {
    test('舊的範例行程筆記照常解析', () {
      final note = parse('itinerary_sample.md');
      expect(note, isA<ItineraryNote>());
      expect(((note as ItineraryNote).data['📋 行程概要'] as List).length, 2);
    });

    test('沒有預算與預約行的舊景點清單照常解析，且沒有這兩個欄位', () {
      final note = parse('location_list_sample.md');
      expect(note, isA<LocationNote>());
      final hotel =
          ((note as LocationNote).data['🏨 住宿'] as List).single as Map;
      expect(hotel['景點名稱'], '示範飯店');
      expect(hotel.containsKey('預算'), isFalse);
      expect(hotel.containsKey('已預約'), isFalse);
    });
  });

  group('預算、已預約、移除分類', () {
    late LocationNote note;
    setUpAll(() {
      note = parse('location_list_budget_sample.md') as LocationNote;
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

    test('一般的待辦項目不會被誤判成已預約', () {
      final data =
          (parser.parse(
                    filePath: 'x.md',
                    content: '## 🏨 住宿\n### 甲\n- [x] 已預約\n- [x] 買伴手禮\n',
                  )
                  as LocationNote)
              .data;
      final item = (data['🏨 住宿'] as List).single as Map;
      expect(item['已預約'], 'x');
      expect(item['內容'], '- [x] 買伴手禮');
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
        withReplaced(
          '''        key: 已預約
        type: checkbox''',
          '''        key: 已預約
        type: checkbox
        unit: 円''',
        ),
        '只有 number 型別可以設定 unit',
      );
    });

    test('checkbox 要用 key，不是 keys', () {
      expectInvalid(
        withReplaced(
          '''        key: 已預約
        type: checkbox''',
          '''        keys: [已預約]
        type: checkbox''',
        ),
        '要用 key（一個）',
      );
    });
  });
}

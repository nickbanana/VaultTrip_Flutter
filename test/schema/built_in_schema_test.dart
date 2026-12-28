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

    test('欄位與順序', () {
      expect(labels, ['網址', '地址', '經緯度', '地圖ID', '預算', '已預約', '公休', '備註']);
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
  });

  group('已預約', () {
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

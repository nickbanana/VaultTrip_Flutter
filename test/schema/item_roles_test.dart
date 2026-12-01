import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/models/item_views.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/services/markdown_parser_service.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_template_adapter.dart';
import 'package:vault_trip/views/itinerary/itinerary_detail_screen.dart';

const _builtInPath = 'assets/schemas/trip_schema_v1.yml';
const _sampleDir = 'test/fixtures/sample_trip';

String _read(String path) => File(path).readAsStringSync();

/// 依 schema 解析一份筆記文字
ParsedNote _parse(VaultSchema schema, String path, String content) {
  final service = MarkdownParserService();
  final t = const SchemaTemplateAdapter().toTemplates(schema);
  final blueprints = service.analyzeTemplates(
    itineraryTplContent: t.itinerary,
    itineraryDayTplContent: t.itineraryDay,
    locationListTplContent: t.locationList,
    locationItemTplContent: t.locationItem,
  );
  return service.parseContent(
    filePath: path,
    content: content,
    allBlueprints: blueprints,
  );
}

/// 與內建 schema 結構相同，但 key 全是英文、標籤也不同：
/// 用來證明 UI 靠角色取值，不依賴 key 的名稱。
const _englishSchema = '''
schema_version: 1
notes:
  itinerary:
    sections:
      - heading: "📋 Days"
        items: day_item
  place_list:
    sections:
      - heading: "🏨 Stay"
        items: place_item
      - heading: "🍜 Food"
        items: place_item
items:
  day_item:
    header: "### 📆 {y}/{m}/{d}（{w}）"
  place_item:
    header: "### 📍 {title}"
    roles:
      name: title
      maps_url: link
      coordinates: [lat, lng]
      note: remark
    fields:
      - { label: Link, key: link, type: link }
      - { label: Position, keys: [lat, lng], type: latlng }
      - { label: Remark, key: remark, type: text }
''';

const _englishPlaceNote = '''
## 🏨 Stay

### 📍 Hotel X
- Link：https://maps.example/?q=35.5,139.5
- Position：35.1, 139.2
- Remark：quiet

## 🍜 Food

### 📍 Noodle Y
- Link：https://maps.example/search?x=1
- Position：not, numbers
- Remark：
''';

void main() {
  final builtIn = SchemaLoader().parse(_read(_builtInPath));

  group('內建 schema 的角色', () {
    test('景點項目的角色對應到預期的 key', () {
      expect(builtIn.placeItem.roles, {
        ItemRole.name: ['景點名稱'],
        ItemRole.mapsUrl: ['網址'],
        ItemRole.address: ['地址'],
        ItemRole.coordinates: ['緯度', '經度'],
        ItemRole.placeId: ['placeId'],
        ItemRole.budget: ['預算'],
        ItemRole.reserved: ['已預約'],
        ItemRole.note: ['備註'],
      });
      expect(builtIn.dayItem.roles, isEmpty);
    });
  });

  group('PlaceItemView（內建 schema）', () {
    late LocationNote note;
    setUpAll(() {
      note =
          _parse(
                builtIn,
                '$_sampleDir/location_list_budget_sample.md',
                _read('$_sampleDir/location_list_budget_sample.md'),
              )
              as LocationNote;
    });
    PlaceItemView view(String section, int index) => PlaceItemView(
      builtIn.placeItem,
      ((note.data[section] as List)[index] as Map).cast<String, dynamic>(),
    );

    test('各角色取到正確的值', () {
      final hotel = view('🏨 住宿', 0);
      expect(hotel.name, '示範飯店');
      expect(hotel.mapsUrl, contains('query_place_id=ChIJ_FAKE_0001'));
      expect(hotel.address, startsWith('日本〒000-0001'));
      expect(hotel.placeId, 'ChIJ_FAKE_0001');
      expect(hotel.budget, '12000');
      expect(hotel.reserved, isTrue);
      expect(hotel.note, '含早餐');
      expect(hotel.coordinates, (latitude: 35.0001, longitude: 139.0001));
    });

    test('空值：預算為空字串、未勾選', () {
      final shrine = view('🗺️ 周邊地點', 0);
      expect(shrine.budget, '');
      expect(shrine.reserved, isFalse);
      expect(shrine.note, '');
    });

    test('缺少的欄位為 null；內容取自自由文字', () {
      final old = view('🗺️ 周邊地點', 1);
      expect(old.name, '舊格式的景點');
      expect(old.address, isNull);
      expect(old.placeId, isNull);
      expect(old.budget, isNull);
      expect(old.content, '- 分類：景點');
    });

    test('連結不是 ?q=座標 格式時沒有備援座標', () {
      expect(view('🏨 住宿', 0).coordinatesFromMapsUrl, isNull);
    });
  });

  group('PlaceItemView（不依賴 key 名稱）', () {
    late VaultSchema schema;
    late LocationNote note;
    setUpAll(() {
      schema = SchemaLoader().parse(_englishSchema);
      note =
          _parse(schema, 'places.md', _englishPlaceNote) as LocationNote;
    });
    PlaceItemView view(String section) => PlaceItemView(
      schema.placeItem,
      ((note.data[section] as List).single as Map).cast<String, dynamic>(),
    );

    test('資料的 key 確實是英文，但角色照樣取得值', () {
      final hotelData = view('🏨 Stay').data;
      expect(hotelData.keys, containsAll(['title', 'link', 'lat', 'lng', 'remark']));

      final hotel = view('🏨 Stay');
      expect(hotel.name, 'Hotel X');
      expect(hotel.mapsUrl, 'https://maps.example/?q=35.5,139.5');
      expect(hotel.coordinates, (latitude: 35.1, longitude: 139.2));
      expect(hotel.note, 'quiet');
    });

    test('沒有對應角色的欄位為 null / false', () {
      final hotel = view('🏨 Stay');
      expect(hotel.address, isNull);
      expect(hotel.placeId, isNull);
      expect(hotel.budget, isNull);
      expect(hotel.reserved, isFalse);
    });

    test('座標不是數字時為 null，連結備援可取得 ?q= 座標', () {
      final hotel = view('🏨 Stay');
      expect(hotel.coordinatesFromMapsUrl, (latitude: 35.5, longitude: 139.5));

      final noodle = view('🍜 Food');
      expect(noodle.coordinates, isNull);
      expect(noodle.coordinatesFromMapsUrl, isNull);
    });
  });

  group('DayItemView', () {
    test('依 schema 的標題格式組出標題行（內建）', () {
      final note =
          _parse(
                builtIn,
                '$_sampleDir/itinerary_sample.md',
                _read('$_sampleDir/itinerary_sample.md'),
              )
              as ItineraryNote;
      final day = ((note.data['📋 行程概要'] as List).first as Map)
          .cast<String, dynamic>();
      final view = DayItemView(builtIn.dayItem, day);
      expect(view.title, '### 📆 2025/03/01（六）');
      expect(view.content, startsWith('- 早餐後整理行李'));
    });

    test('標題格式與 key 名稱都由 schema 決定', () {
      final schema = SchemaLoader().parse(_englishSchema);
      final view = DayItemView(schema.dayItem, {
        'y': '2026',
        'm': '04',
        'd': '02',
        'w': '四',
      });
      expect(view.title, '### 📆 2026/04/02（四）');
    });

    test('缺資料的欄位以 ? 代替', () {
      final view = DayItemView(builtIn.dayItem, {'年': '2026'});
      expect(view.title, '### 📆 2026/?/?（?）');
    });
  });

  group('SchemaLoader：角色驗證', () {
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

    test('景點項目必須有 roles', () {
      final source = _read(_builtInPath);
      final start = source.indexOf('    roles:');
      final end = source.indexOf('    fields:', start);
      expectInvalid(
        source.replaceRange(start, end, ''),
        'items.place_item.roles：缺少',
      );
    });

    test('必須指定 name', () {
      expectInvalid(
        withReplaced('      name: 景點名稱\n', ''),
        '必須指定 name',
      );
    });

    test('name 必須是標題行裡的 key', () {
      expectInvalid(withReplaced('name: 景點名稱', 'name: 網址'), '不是標題行裡的 {key}');
    });

    test('不支援的角色', () {
      expectInvalid(
        withReplaced('      note: 備註', '      note: 備註\n      color: 備註'),
        '不支援的角色「color」',
      );
    });

    test('角色指到不存在的 key', () {
      expectInvalid(withReplaced('address: 地址', 'address: 不存在'), '找不到 key「不存在」');
    });

    test('角色需要的欄位型別要對', () {
      expectInvalid(
        withReplaced('budget: 預算', 'budget: 地址'),
        '這個角色需要 number',
      );
    });

    test('coordinates 必須是 latlng 欄位的兩個 key（依序）', () {
      expectInvalid(
        withReplaced('coordinates: [緯度, 經度]', 'coordinates: [經度, 緯度]'),
        '必須是某個 latlng 欄位的兩個 key',
      );
      expectInvalid(
        withReplaced('coordinates: [緯度, 經度]', 'coordinates: [緯度]'),
        '必須剛好兩個 key',
      );
    });

    test('同一個 key 不可同時是兩個角色', () {
      expectInvalid(
        withReplaced('note: 備註', 'note: 地址'),
        '已經被角色',
      );
    });

    test('單日項目目前沒有可用的角色', () {
      expectInvalid(
        withReplaced(
          '    header: "### 📆 {年}/{月}/{日}（{星期幾}）"\n',
          '    header: "### 📆 {年}/{月}/{日}（{星期幾}）"\n    roles:\n      name: 年\n',
        ),
        '這種項目目前沒有可用的角色',
      );
    });
  });

  group('行程頁（ItineraryDetailScreen）', () {
    testWidgets('單日標題由 schema 組出，內容照常顯示', (tester) async {
      final note =
          _parse(
                builtIn,
                '/vault/itinerary_sample.md',
                _read('$_sampleDir/itinerary_sample.md'),
              )
              as ItineraryNote;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeSchemaProvider.overrideWithValue(builtIn),
            wikiLinkIndexProvider.overrideWith(
              (ref) => VaultLinkIndex(vaultPath: '/vault', filePaths: const []),
            ),
          ],
          child: MaterialApp(home: ItineraryDetailScreen(note: note)),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.textContaining('2025/03/01（六）', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.textContaining('2025/03/02（日）', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.textContaining('搭乘電車前往示範市', findRichText: true),
        findsOneWidget,
      );
    });
  });
}

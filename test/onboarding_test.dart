import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/models/item_views.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/services/markdown_parser_service.dart';
import 'package:vault_trip/services/onboarding/trip_onboarding.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_template_adapter.dart';
import 'package:vault_trip/services/storage/io_vault_storage.dart';

void main() {
  final schemaSource = File('assets/schemas/trip_schema_v1.yml').readAsStringSync();
  final schema = SchemaLoader().parse(schemaSource);

  late Directory dir;
  late IoVaultStorage storage;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('vault_trip_onboarding_');
    storage = IoVaultStorage(dir.path);
  });

  tearDown(() => dir.deleteSync(recursive: true));

  group('inspectFolder', () {
    test('空資料夾；只有隱藏內容也算空', () async {
      expect(await inspectFolder(storage), FolderKind.empty);
      Directory('${dir.path}/.obsidian').createSync();
      File('${dir.path}/.obsidian/app.json').writeAsStringSync('{}');
      expect(await inspectFolder(storage), FolderKind.empty);
    });

    test('有筆記但沒有 schema.yml', () async {
      File('${dir.path}/a.md').writeAsStringSync('# a');
      expect(await inspectFolder(storage), FolderKind.noSchema);
    });

    test('有 schema.yml', () async {
      File('${dir.path}/schema.yml').writeAsStringSync(schemaSource);
      expect(await inspectFolder(storage), FolderKind.hasSchema);
    });
  });

  group('createTripScaffold', () {
    final now = DateTime(2030, 1, 30, 15); // 7 天後是 2030/02/06（三）

    test('建立 schema.yml 與兩份範例', () async {
      final created = await createTripScaffold(
        storage,
        schemaSource: schemaSource,
        now: now,
      );
      expect(created, ['schema.yml', sampleItineraryPath, samplePlacesPath]);
      expect(await storage.readString('schema.yml'), schemaSource);
      expect(await inspectFolder(storage), FolderKind.hasSchema);
    });

    test('不會覆蓋已存在的檔案', () async {
      await storage.writeString(samplePlacesPath, '我的內容');
      final created = await createTripScaffold(
        storage,
        schemaSource: schemaSource,
        now: now,
      );
      expect(created, isNot(contains(samplePlacesPath)));
      expect(await storage.readString(samplePlacesPath), '我的內容');
    });

    test('範例能被內建 schema 正確解析（行程 2 天、景點含預算與預約）', () async {
      await createTripScaffold(storage, schemaSource: schemaSource, now: now);
      final service = MarkdownParserService();
      final generated = const SchemaTemplateAdapter().toTemplates(schema);
      final blueprints = service.analyzeTemplates(
        itineraryTplContent: generated.itinerary,
        itineraryDayTplContent: generated.itineraryDay,
        locationListTplContent: generated.locationList,
        locationItemTplContent: generated.locationItem,
      );

      final itinerary = service.parseContent(
        filePath: sampleItineraryPath,
        content: await storage.readString(sampleItineraryPath),
        allBlueprints: blueprints,
      );
      expect(itinerary, isA<ItineraryNote>());
      final days = (itinerary as ItineraryNote).data.values
          .whereType<List>()
          .expand((l) => l)
          .cast<Map<String, dynamic>>()
          .map((d) => DayItemView(schema.dayItem, d).title)
          .toList();
      expect(days, [
        '### 📆 2030/02/06（三）',
        '### 📆 2030/02/07（四）',
      ]);

      final places = service.parseContent(
        filePath: samplePlacesPath,
        content: await storage.readString(samplePlacesPath),
        allBlueprints: blueprints,
      );
      expect(places, isA<LocationNote>());
      final items = (places as LocationNote).data.values
          .whereType<List>()
          .expand((l) => l)
          .cast<Map<String, dynamic>>()
          .map((d) => PlaceItemView(schema.placeItem, d))
          .toList();
      expect(items.map((i) => i.name), ['示範飯店', '示範神社']);
      expect(items.first.budget, '12000');
      expect(items.first.reserved, isTrue);
      expect(items.last.reserved, isFalse);
      expect(items.first.coordinates, isNotNull);
    });
  });
}

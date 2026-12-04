import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/all_vault_files_provider.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/services/itinerary/place_reference.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';
import 'package:vault_trip/widgets/itinerary/place_picker_sheet.dart';

void main() {
  final schemaSource = File(
    'assets/schemas/trip_schema_v1.yml',
  ).readAsStringSync();
  final schema = SchemaLoader().parse(schemaSource);
  final parser = SchemaParser(schema);

  ParsedNote parse(String path, String content) =>
      parser.parse(filePath: path, content: content);

  const listA =
      '## 🗺️ 周邊地點\n\n\n### 示範神社\n- 備註：\n\n### 甲|乙: #丙\n- 備註：\n\n\n## 🍜 美食推薦\n\n\n### 拉麵\n- 備註：\n\n\n## 📝 備註\n\n### 不是景點\n';
  const listB = '## 🏨 住宿\n\n\n### 飯店\n- 備註：\n';

  group('buildPlaceWikilink', () {
    test('檔名唯一時只用檔名', () {
      final index = VaultLinkIndex(filePaths: ['04_景點/川越.md']);
      expect(
        buildPlaceWikilink(
          filePath: '04_景點/川越.md',
          name: '示範神社',
          index: index,
        ),
        '[[川越#示範神社|示範神社]]',
      );
    });

    test('同名檔案時加上資料夾才能唯一指到', () {
      final index = VaultLinkIndex(
        filePaths: ['a/清單.md', 'b/清單.md'],
      );
      expect(
        buildPlaceWikilink(filePath: 'b/清單.md', name: 'x', index: index),
        '[[b/清單#x|x]]',
      );
    });

    test('標題裡的連結特殊字元換成空格，別名只去掉 |', () {
      final index = VaultLinkIndex(filePaths: ['l.md']);
      expect(
        buildPlaceWikilink(filePath: 'l.md', name: '甲|乙: #丙', index: index),
        '[[l#甲 乙 丙|甲 乙: #丙]]',
      );
    });
  });

  group('collectPlaceCandidates', () {
    final index = VaultLinkIndex(filePaths: ['b/清單B.md', 'a/清單A.md']);
    final candidates = collectPlaceCandidates(
      notes: [
        parse('b/清單B.md', listB),
        parse('a/清單A.md', listA),
        GenericNote(filePath: 'g.md', title: 'g', rawContent: ''),
      ],
      schema: schema,
      index: index,
    );

    test('依檔案路徑與檔案內順序，只收放景點區塊的項目', () {
      expect(candidates.map((c) => '${c.noteTitle}/${c.section}/${c.name}'), [
        '清單A/🗺️ 周邊地點/示範神社',
        '清單A/🗺️ 周邊地點/甲|乙: #丙',
        '清單A/🍜 美食推薦/拉麵',
        '清單B/🏨 住宿/飯店',
      ]);
      expect(candidates.first.wikilink, '[[清單A#示範神社|示範神社]]');
    });

    test('篩選比對名稱、區塊與清單標題', () {
      expect(filterPlaceCandidates(candidates, '').length, 4);
      expect(
        filterPlaceCandidates(candidates, '拉麵').map((c) => c.name),
        ['拉麵'],
      );
      expect(filterPlaceCandidates(candidates, '住宿').single.name, '飯店');
      expect(filterPlaceCandidates(candidates, '清單a').length, 3);
      expect(filterPlaceCandidates(candidates, '不存在'), isEmpty);
    });
  });

  group('PlacePickerSheet', () {
    Future<String?> open(WidgetTester tester, Future<void> Function() act) async {
      String? result;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            activeSchemaProvider.overrideWithValue(schema),
            allVaultFilesProvider.overrideWith(
              (ref) async => ['a/清單A.md', 'b/清單B.md'],
            ),
            parsedNotesProvider.overrideWith(_FakeNotes.new),
          ],
          child: MaterialApp(
            builder: legacyMaterialBridge,
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () async => result = await showPlacePicker(context),
                child: const Text('引用'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('引用'));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await act();
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      return result;
    }

    testWidgets('列出景點並可搜尋；點選回傳 wikilink', (tester) async {
      final result = await open(tester, () async {
        expect(find.text('示範神社'), findsOneWidget);
        expect(find.text('飯店'), findsOneWidget);
        await tester.enterText(find.byType(TextField), '拉麵');
        await tester.pump();
        expect(find.text('飯店'), findsNothing);
        await tester.tap(find.widgetWithText(ListTile, '拉麵'));
      });
      expect(result, '[[清單A#拉麵|拉麵]]');
    });

    testWidgets('沒有符合時顯示提示', (tester) async {
      await open(tester, () async {
        await tester.enterText(find.byType(TextField), 'zzz');
        await tester.pump();
        expect(find.text('沒有符合的景點'), findsOneWidget);
      });
    });
  });
}

class _FakeNotes extends ParsedNotesNotifier {
  @override
  Future<ParsedNotesState> build() async {
    final parser = SchemaParser(
      SchemaLoader().parse(
        File('assets/schemas/trip_schema_v1.yml').readAsStringSync(),
      ),
    );
    return ParsedNotesState(
      isLoading: false,
      notes: [
        parser.parse(
          filePath: 'a/清單A.md',
          content:
              '## 🗺️ 周邊地點\n\n\n### 示範神社\n- 備註：\n\n## 🍜 美食推薦\n\n\n### 拉麵\n- 備註：\n',
        ),
        parser.parse(
          filePath: 'b/清單B.md',
          content: '## 🏨 住宿\n\n\n### 飯店\n- 備註：\n',
        ),
      ],
    );
  }
}

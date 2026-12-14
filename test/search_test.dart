import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/search_provider.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';
import 'package:vault_trip/services/search/search_index.dart';
import 'package:vault_trip/services/search/search_text.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';
import 'package:vault_trip/views/itinerary/day_screen.dart';
import 'package:vault_trip/views/search/search_screen.dart';

class _FakeNotes extends ParsedNotesNotifier {
  final List<ParsedNote> notes;
  _FakeNotes(this.notes);

  @override
  Future<ParsedNotesState> build() async =>
      ParsedNotesState(isLoading: false, notes: notes);
}

void main() {
  final schemaSource = File(
    'assets/schemas/trip_schema_v1.yml',
  ).readAsStringSync();
  final schema = SchemaLoader().parse(schemaSource);
  final parser = SchemaParser(schema);
  final notes = [
    for (final name in ['行程-東京春遊.md', '景點-東京.md', '候選行程-東京.md'])
      parser.parse(
        filePath: '/trip/$name',
        content: File('docs/sample-trip/$name').readAsStringSync(),
      ),
  ];
  final index = buildSearchIndex((notes: notes, schema: schema));

  group('正規化', () {
    test('全形半形、大小寫視為相同', () {
      expect(normalizeSearchText('ＣＩ１００　ＡＢＣ！'), 'ci100 abc!');
    });

    test('平假名、片假名、半形片假名視為相同', () {
      expect(normalizeSearchText('ラーメン'), normalizeSearchText('らーめん'));
      expect(normalizeSearchText('ﾗｰﾒﾝ'), normalizeSearchText('らーめん'));
      expect(normalizeSearchText('ｶﾞｲﾄﾞ'), normalizeSearchText('がいど'));
      expect(normalizeSearchText('ﾊﾟﾝ'), normalizeSearchText('ぱん'));
    });

    test('連結只取顯示文字', () {
      expect(searchableText('晚餐 [[景點-東京#阿美橫町]]'), '晚餐 景點-東京 > 阿美橫町');
      expect(searchableText('[[景點-東京#淺草寺|雷門]]'), '雷門');
      expect(searchableText('[地圖](https://example.com/x)'), '地圖');
    });

    test('關鍵字以半形或全形空白分隔', () {
      expect(searchTerms('  Ａｂ　cd  '), ['ab', 'cd']);
      expect(searchTerms('   '), isEmpty);
    });
  });

  group('以範例旅途搜尋', () {
    List<SearchHit> find(String q, [SearchKind? kind]) => [
      for (final h in searchEntries(index, q))
        if (kind == null || h.entry.kind == kind) h,
    ];

    test('沒有關鍵字沒有結果', () {
      expect(searchEntries(index, ''), isEmpty);
      expect(searchEntries(index, '   '), isEmpty);
    });

    test('行程項目：全形英數也找得到，並對回那一天', () {
      final hits = find('ＣＩ１００', SearchKind.itinerary);
      // 單日項目，以及航班區塊的文字
      expect(hits, hasLength(2));
      final day = hits.first;
      final target = day.entry.target as DayTarget;
      expect(target.section, '📋 行程概要');
      expect(target.index, 0);
      expect(day.entry.title, contains('2027/03/12'));
      expect(day.line, contains('CI100'));
      expect(day.ranges, isNotEmpty);
    });

    test('景點：名稱、地址、備註都搜得到，對回景點', () {
      final byName = find('淺草寺', SearchKind.place);
      expect(byName.any((h) => h.entry.title == '淺草寺'), isTrue);
      final byNote = find('雷門', SearchKind.place);
      expect(byNote.map((h) => h.entry.title), contains('淺草寺'));
      expect(byNote.first.entry.target, isA<PlaceTarget>());
      expect(find('日本〒111-0000', SearchKind.place), isNotEmpty);
    });

    test('景點：不比對網址與座標', () {
      expect(find('35.7148000', SearchKind.place), isEmpty);
      expect(find('google.com', SearchKind.place), isEmpty);
    });

    test('待辦', () {
      final hits = find('護照', SearchKind.todo);
      expect(hits.map((h) => h.entry.title), contains('辦護照'));
      expect(hits.first.entry.noteTitle, isNotEmpty);
    });

    test('一般筆記：全文與標題', () {
      expect(
        find('谷根千', SearchKind.note).single.entry.filePath,
        '/trip/候選行程-東京.md',
      );
      expect(find('候選行程', SearchKind.note), isNotEmpty);
    });

    test('多個關鍵字全部要命中', () {
      expect(find('淺草 人形燒', SearchKind.itinerary), isNotEmpty);
      expect(find('淺草 不存在的字', SearchKind.itinerary), isEmpty);
    });

    test('wikilink 只比對顯示文字，不比對檔案路徑', () {
      // 「景點-東京」是檔名，只出現在連結路徑；整行文字裡沒有。
      final hits = find('景點-東京', SearchKind.itinerary);
      expect(hits.where((h) => h.line?.contains('晚餐') ?? false), isEmpty);
    });

    test('結果依種類排序', () {
      final kinds = find('東京').map((h) => h.entry.kind.index).toList();
      expect(kinds, [...kinds]..sort());
    });
  });

  group('搜尋頁', () {
    Future<void> pump(WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            parsedNotesProvider.overrideWith(() => _FakeNotes(notes)),
            builtInSchemaSourceProvider.overrideWith(
              (ref) async => schemaSource,
            ),
            searchIndexProvider.overrideWith((ref) async => index),
          ],
          child: MaterialApp(
            builder: legacyMaterialBridge,
            home: const SearchScreen(debounce: Duration.zero),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('輸入後依種類分組顯示，點行程結果開單日頁', (tester) async {
      await pump(tester);
      expect(find.text('輸入關鍵字，多個關鍵字用空白分開'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'CI100');
      await tester.pumpAndSettle();
      expect(find.text('行程（2）'), findsOneWidget);
      await tester.tap(find.textContaining('2027/03/12').first);
      // 單日頁的時間軸一直有動畫，不會 settle
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(DayScreen), findsOneWidget);
    });

    testWidgets('沒有結果時提示', (tester) async {
      await pump(tester);
      await tester.enterText(find.byType(TextField), 'zzzzzz');
      await tester.pumpAndSettle();
      expect(find.text('沒有找到符合的內容'), findsOneWidget);
    });

    testWidgets('超過五筆先收起來，可以展開', (tester) async {
      await pump(tester);
      await tester.enterText(find.byType(TextField), '東京');
      await tester.pumpAndSettle();
      final more = find.textContaining('顯示全部');
      expect(more, findsWidgets);
      await tester.ensureVisible(more.first);
      await tester.tap(more.first);
      await tester.pumpAndSettle();
      expect(find.text('收合'), findsWidgets);
    });
  });
}

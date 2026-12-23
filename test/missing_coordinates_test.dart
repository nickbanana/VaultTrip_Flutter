import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/services/itinerary/day_places.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';
import 'package:vault_trip/states/settings_state.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';
import 'package:vault_trip/views/itinerary/day_screen.dart';
import 'package:vault_trip/views/location/location_detail_screen.dart';
import 'package:vault_trip/views/location/location_list_screen.dart';
import 'package:vault_trip/views/location/missing_coordinates_screen.dart';
import 'package:vault_trip/views/location/place_coordinates_actions.dart';

/// 測試環境的預設實作沒有地面覆蓋層；地圖重建時會呼叫到
class _FakeMaps extends MethodChannelGoogleMapsFlutter {
  @override
  Future<void> updateGroundOverlays(
    GroundOverlayUpdates updates, {
    required int mapId,
  }) async {}
}

class _FakeSettings extends SettingsNotifier {
  final String vaultPath;
  _FakeSettings(this.vaultPath);

  @override
  Future<SettingsState> build() async =>
      SettingsState(vaultPath: vaultPath, isLoading: false);
}

void main() {
  final schemaSource = File(
    'assets/schemas/trip_schema_v1.yml',
  ).readAsStringSync();
  final schema = SchemaLoader().parse(schemaSource);
  final parser = SchemaParser(schema);
  const sample = 'docs/sample-trip';
  final places =
      parser.parse(
            filePath: '景點-東京.md',
            content: File('$sample/景點-東京.md').readAsStringSync(),
          )
          as LocationNote;
  final trip =
      parser.parse(
            filePath: '行程-東京春遊.md',
            content: File('$sample/行程-東京春遊.md').readAsStringSync(),
          )
          as ItineraryNote;
  final index = VaultLinkIndex(
    filePaths: ['景點-東京.md', '行程-東京春遊.md', '候選行程-東京.md'],
  );

  group('placesMissingCoordinates / placesOnDay', () {
    test('範例旅途只有築地場外市場缺座標', () {
      final missing = placesMissingCoordinates([places, trip], schema);
      expect(missing.map((p) => p.name), ['築地場外市場']);
      expect(missing.single.section, '🍜 美食推薦');
      expect(missing.single.noteTitle, places.title);
    });

    test('座標欄位空白但連結帶座標，不算缺', () {
      final withUrl = parser.parse(
        filePath: 'p.md',
        content:
            '## 🍜 美食推薦\n\n### 店\n'
            '- 網址：https://www.google.com/maps/search/?api=1&query=35.1,139.2\n'
            '- 經緯度：\n',
      );
      expect(placesMissingCoordinates([withUrl], schema), isEmpty);
    });

    test('單日引用的景點依出現順序、同一個只算一次', () {
      final days = (trip.data['📋 行程概要'] as List).cast<Map<String, dynamic>>();
      final body = DayBody.parse(
        days[2][SchemaParser.itemContentKey] as String,
      );
      final onDay = placesOnDay(
        body: body,
        notes: [places, trip],
        schema: schema,
        index: index,
      );
      expect(onDay.map((p) => p.name), ['築地場外市場', '東京車站']);
      expect(onDay.map((p) => p.point == null), [true, false]);

      final twice = DayBody.parse(
        '- [[景點-東京#淺草寺]]\n- 回頭看 [[景點-東京#淺草寺|淺草寺]]\n- [[景點-東京#不存在]]\n- [[別的檔案#淺草寺]]\n',
      );
      expect(
        placesOnDay(
          body: twice,
          notes: [places],
          schema: schema,
          index: index,
        ).map((p) => p.name),
        ['淺草寺'],
      );
    });

    test('同名且資料相同的景點用 occurrence 分開', () {
      final dup = parser.parse(
        filePath: 'd.md',
        content: '## 🍜 美食推薦\n\n### 店\n- 經緯度：\n\n### 店\n- 經緯度：\n',
      );
      final targets = listedPlacesOf(dup as LocationNote, schema);
      expect(targets.map((t) => t.occurrence), [0, 1]);
      expect(targets.map((t) => t.identity).toSet(), hasLength(2));
    });
  });

  group('畫面與寫回', () {
    late Directory vault;

    setUp(() async {
      final maps = GoogleMapsFlutterPlatform.instance;
      GoogleMapsFlutterPlatform.instance = _FakeMaps();
      addTearDown(() => GoogleMapsFlutterPlatform.instance = maps);
      final messenger =
          TestWidgetsFlutterBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        SystemChannels.platform_views,
        (call) async => call.method == 'create' ? 0 : null,
      );
      addTearDown(
        () => messenger.setMockMethodCallHandler(
          SystemChannels.platform_views,
          null,
        ),
      );
      for (var id = 0; id < 100; id++) {
        final map = MethodChannel('plugins.flutter.io/google_maps_$id');
        messenger.setMockMethodCallHandler(map, (call) async => null);
        addTearDown(() => messenger.setMockMethodCallHandler(map, null));
      }
      vault = await Directory.systemTemp.createTemp('vault_trip_missing');
      addTearDown(() => vault.delete(recursive: true));
      for (final name in ['景點-東京.md', '行程-東京春遊.md', 'schema.yml']) {
        File('$sample/$name').copySync('${vault.path}/$name');
      }
    });

    Future<void> settle(WidgetTester tester, [int times = 40]) async {
      for (var i = 0; i < times; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    Future<void> pump(WidgetTester tester, Widget home) async {
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final overrides = <Override>[
        settingsProvider.overrideWith(() => _FakeSettings(vault.path)),
        builtInSchemaSourceProvider.overrideWith((ref) async => schemaSource),
      ];
      await tester.pumpWidget(
        ProviderScope(
          overrides: overrides,
          child: MaterialApp(builder: legacyMaterialBridge, home: home),
        ),
      );
      await settle(tester);
    }

    testWidgets('清單列出缺座標的景點；寫回座標後清單變空', (tester) async {
      // 用一個按鈕在畫面內拿到 ref，直接呼叫寫回（地圖選點只能實機驗證）
      late WidgetRef captured;
      await pump(
        tester,
        Stack(
          children: [
            const MissingCoordinatesScreen(),
            Consumer(
              builder: (context, ref, _) {
                captured = ref;
                return const SizedBox.shrink();
              },
            ),
          ],
        ),
      );
      expect(find.text('築地場外市場'), findsOneWidget);
      expect(find.textContaining('1 個景點沒有座標'), findsOneWidget);

      final target = placesMissingCoordinates([places], schema).single;
      // 真實 IO 要靠 settle 一步步推進，不能包在單一個 runAsync 裡等
      unawaited(
        saveCoordinates(
          captured,
          target,
          const LatLng(35.6654321, 139.7707654),
        ),
      );
      await settle(tester, 80);

      final saved = File('${vault.path}/景點-東京.md').readAsStringSync();
      expect(saved, contains('- 經緯度：35.6654321, 139.7707654'));
      // 只改了那一行
      final before = File('$sample/景點-東京.md').readAsStringSync();
      expect(
        saved,
        before.replaceFirst('- 經緯度：\n', '- 經緯度：35.6654321, 139.7707654\n'),
      );
      expect(
        find.byKey(const Key('missing-coordinates-empty')),
        findsOneWidget,
      );
    });

    testWidgets('景點導覽：「沒座標」標籤只列缺座標的景點，有逐個補座標連結', (tester) async {
      await pump(tester, const LocationListScreen());
      // 右上角不再有徽章
      expect(find.byKey(const Key('missing-coordinates-button')), findsNothing);
      expect(find.text('沒座標 (1)'), findsOneWidget);
      expect(find.byKey(const Key('open-missing-coordinates')), findsNothing);

      await tester.tap(find.byKey(const Key('filter-noCoordinates')));
      await tester.pump();
      expect(find.byKey(const Key('missing-places-list')), findsOneWidget);
      expect(find.text('築地場外市場'), findsOneWidget);
      expect(find.text('淺草寺'), findsNothing);

      await tester.tap(find.byKey(const Key('open-missing-coordinates')));
      await settle(tester, 5);
      expect(find.text('補上缺的座標'), findsOneWidget);
    });

    testWidgets('景點清單頁：「沒座標」標籤過濾景點', (tester) async {
      await pump(tester, LocationDetailScreen(note: places));
      expect(find.text('沒座標 (1)'), findsOneWidget);
      expect(find.text('淺草寺'), findsOneWidget);

      await tester.tap(find.byKey(const Key('filter-noCoordinates')));
      await tester.pump();
      expect(find.text('築地場外市場'), findsOneWidget);
      expect(find.text('淺草寺'), findsNothing);
      expect(find.byKey(const Key('open-missing-coordinates')), findsOneWidget);
    });

    testWidgets('單日頁有當天地圖：數量與缺座標的提示，展開看到「選點」', (tester) async {
      await pump(tester, DayScreen(note: trip, section: '📋 行程概要', index: 2));
      expect(find.byKey(const Key('day-map-box')), findsOneWidget);
      expect(find.text('當天地圖（2 個景點）'), findsOneWidget);
      expect(find.text('1 個景點沒有座標'), findsOneWidget);
    });

    testWidgets('單日頁沒有引用景點就不顯示地圖', (tester) async {
      await pump(tester, DayScreen(note: trip, section: '📋 行程概要', index: 3));
      expect(find.byKey(const Key('day-map-box')), findsNothing);
    });
  });
}

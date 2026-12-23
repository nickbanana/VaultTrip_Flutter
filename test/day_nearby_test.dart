import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/services/itinerary/nearby_places.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';
import 'package:vault_trip/states/settings_state.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';
import 'package:vault_trip/views/itinerary/day_screen.dart';
import 'package:vault_trip/services/itinerary/day_places.dart';
import 'package:vault_trip/services/schema/day_body.dart';

class _FakeSettings extends SettingsNotifier {
  final String vaultPath;
  _FakeSettings(this.vaultPath);

  @override
  Future<SettingsState> build() async =>
      SettingsState(vaultPath: vaultPath, isLoading: false);
}

/// 「這附近還有」：用範例旅途（3/12 的淺草寺、阿美橫町附近有還沒排的上野公園）
void main() {
  const sample = 'docs/sample-trip';
  final schemaSource = File(
    'assets/schemas/trip_schema_v1.yml',
  ).readAsStringSync();
  final schema = SchemaLoader().parse(schemaSource);
  final parser = SchemaParser(schema);
  ParsedNote parse(String dir, String name) => parser.parse(
    filePath: name,
    content: File('$dir/$name').readAsStringSync(),
  );

  List<NearbyPlace> nearbyOn(
    String dir,
    int dayIndex, {
    double radius = nearbyRadiusMeters,
  }) {
    final itinerary = parse(dir, '行程-東京春遊.md') as ItineraryNote;
    final notes = [itinerary, parse(dir, '景點-東京.md'), parse(dir, '候選行程-東京.md')];
    final index = VaultLinkIndex(
      filePaths: ['景點-東京.md', '行程-東京春遊.md', '候選行程-東京.md'],
    );
    final days = (itinerary.data['📋 行程概要'] as List)
        .cast<Map<String, dynamic>>();
    final body = DayBody.parse(days[dayIndex][SchemaParser.itemContentKey]);
    return nearbyPlaces(
      dayPlaces: placesOnDay(
        body: body,
        notes: notes,
        schema: schema,
        index: index,
      ),
      notes: notes,
      schema: schema,
      index: index,
      radius: radius,
    );
  }

  group('nearbyPlaces', () {
    test('3/12：阿美橫町旁邊還沒排的上野公園（只在候選行程裡）', () {
      final found = nearbyOn(sample, 0);
      expect(found.map((n) => n.place.name), ['上野公園']);
      expect(found.single.nearName, '阿美橫町');
      expect(found.single.meters, lessThan(1000));
      expect(found.single.wikilink, '[[景點-東京#上野公園|上野公園]]');
    });

    test('範圍縮小到 100 公尺就沒有', () {
      expect(nearbyOn(sample, 0, radius: 100), isEmpty);
    });

    test('已經排進某一天的景點不會列出；晴空塔附近沒有別的景點', () {
      final names = nearbyOn(sample, 1).map((n) => n.place.name);
      expect(names, ['上野公園'], reason: '3/13 的 Plan B1 阿美橫町附近');
      expect(names, isNot(contains('阿美橫町')));
      expect(names, isNot(contains('淺草寺')));
    });

    test('當天沒有有座標的景點（3/14 只有缺座標的築地與東京車站附近沒有景點）', () {
      expect(nearbyOn(sample, 2), isEmpty);
      expect(nearbyOn(sample, 3), isEmpty);
    });
  });

  group('單日頁', () {
    late Directory vault;

    setUp(() async {
      vault = await Directory.systemTemp.createTemp('vault_trip_nearby');
      addTearDown(() => vault.delete(recursive: true));
      for (final f in Directory(sample).listSync().whereType<File>()) {
        f.copySync('${vault.path}/${f.uri.pathSegments.last}');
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

    Future<void> openDay(WidgetTester tester, int index) async {
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final note = parser.parse(
        filePath: '行程-東京春遊.md',
        content: File('${vault.path}/行程-東京春遊.md').readAsStringSync(),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            settingsProvider.overrideWith(() => _FakeSettings(vault.path)),
            builtInSchemaSourceProvider.overrideWith(
              (ref) async => schemaSource,
            ),
          ],
          child: MaterialApp(
            builder: legacyMaterialBridge,
            home: DayScreen(
              note: note as ItineraryNote,
              section: '📋 行程概要',
              index: index,
            ),
          ),
        ),
      );
      await settle(tester);
    }

    testWidgets('3/12 有「這附近還有」，按加入寫進當天、卡片隨之消失', (tester) async {
      await openDay(tester, 0);
      expect(find.byKey(const Key('day-nearby-box')), findsOneWidget);
      await tester.tap(find.byKey(const Key('day-nearby-tile')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('day-nearby-上野公園')), findsOneWidget);

      await tester.tap(find.byKey(const Key('day-nearby-add-上野公園')));
      final file = File('${vault.path}/行程-東京春遊.md');
      for (var i = 0; i < 500; i++) {
        if (file.readAsStringSync().contains('[[景點-東京#上野公園|上野公園]]')) break;
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
      }
      await settle(tester);
      final text = file.readAsStringSync();
      expect(text, contains('- [[景點-東京#上野公園|上野公園]]'));
      // 加在 3/12 裡（3/13 標題之前）
      expect(
        text.indexOf('上野公園|'),
        lessThan(text.indexOf('### 📆 2027/03/13')),
      );
      expect(find.byKey(const Key('day-nearby-box')), findsNothing);
    });

    testWidgets('3/14 附近沒有未排的景點，不顯示', (tester) async {
      await openDay(tester, 2);
      expect(find.byKey(const Key('day-nearby-box')), findsNothing);
    });
  });
}

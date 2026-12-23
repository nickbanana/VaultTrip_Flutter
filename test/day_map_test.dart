import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
// ignore: depend_on_referenced_packages
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';
import 'package:vault_trip/states/settings_state.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';
import 'package:vault_trip/views/itinerary/day_screen.dart';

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

/// 當天地圖：虛線、點標記進詳情、整天路線與各段大眾運輸、候選點。
/// 地圖本身在測試裡只是個空殼，標記與虛線從 [GoogleMap] 的參數檢查；
/// 點氣泡、開 Google 地圖要實機驗證。
void main() {
  const sample = 'docs/sample-trip';
  final schemaSource = File(
    'assets/schemas/trip_schema_v1.yml',
  ).readAsStringSync();
  final schema = SchemaLoader().parse(schemaSource);
  final parser = SchemaParser(schema);
  late Directory vault;

  setUp(() async {
    final maps = GoogleMapsFlutterPlatform.instance;
    GoogleMapsFlutterPlatform.instance = _FakeMaps();
    addTearDown(() => GoogleMapsFlutterPlatform.instance = maps);
    final messenger = TestWidgetsFlutterBinding.instance.defaultBinaryMessenger;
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
    vault = await Directory.systemTemp.createTemp('vault_trip_day_map');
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
          builtInSchemaSourceProvider.overrideWith((ref) async => schemaSource),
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

  GoogleMap theMap(WidgetTester tester) => tester.widget<GoogleMap>(
    find.descendant(
      of: find.byKey(const Key('day-map')),
      matching: find.byType(GoogleMap),
    ),
  );

  testWidgets('3/12：標記依序連成虛線，有整天路線按鈕與各段大眾運輸', (tester) async {
    await openDay(tester, 0);
    await tester.tap(find.byKey(const Key('day-map-tile')));
    await tester.pumpAndSettle();

    final map = theMap(tester);
    final stopCount = map.markers.length;
    expect(stopCount, greaterThanOrEqualTo(2));
    final line = map.polylines.single;
    expect(line.points, hasLength(stopCount));
    expect(line.patterns, isNotEmpty, reason: '虛線');
    expect(
      map.markers.every((m) => m.infoWindow.onTap != null),
      isTrue,
      reason: '點氣泡進景點詳情',
    );

    expect(find.byKey(const Key('day-route-mode')), findsOneWidget);
    expect(find.text('步行'), findsOneWidget);
    expect(find.text('開車'), findsOneWidget);
    expect(find.text('用 Google 地圖開整天路線'), findsOneWidget);

    await tester.tap(find.byKey(const Key('day-legs-tile')));
    await tester.pumpAndSettle();
    expect(find.byKey(Key('day-leg-transit-${stopCount - 2}')), findsOneWidget);
    expect(find.byKey(Key('day-leg-transit-${stopCount - 1}')), findsNothing);
  });

  testWidgets('候選點只在「這附近還有」展開時才標在地圖上', (tester) async {
    await openDay(tester, 0);
    await tester.tap(find.byKey(const Key('day-map-tile')));
    await tester.pumpAndSettle();
    final before = theMap(tester).markers.length;
    expect(
      theMap(tester).markers.where((m) => m.markerId.value.startsWith('cand')),
      isEmpty,
    );

    await tester.ensureVisible(find.byKey(const Key('day-nearby-tile')));
    await tester.tap(find.byKey(const Key('day-nearby-tile')));
    await tester.pumpAndSettle();
    final candidates = theMap(
      tester,
    ).markers.where((m) => m.markerId.value.startsWith('cand')).toList();
    expect(candidates.map((m) => m.infoWindow.title), ['上野公園']);
    expect(theMap(tester).markers.length, before + 1);
    // 候選點不在虛線上
    expect(theMap(tester).polylines.single.points, hasLength(before));

    await tester.tap(find.byKey(const Key('day-nearby-tile')));
    await tester.pumpAndSettle();
    expect(theMap(tester).markers.length, before);
  });
}

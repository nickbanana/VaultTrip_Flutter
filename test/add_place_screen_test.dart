import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';
import 'package:vault_trip/services/storage/io_vault_storage.dart';
import 'package:vault_trip/services/storage/vault_storage.dart';
import 'package:vault_trip/states/settings_state.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';
import 'package:vault_trip/views/location/add_place_screen.dart';
import 'package:vault_trip/views/location/location_detail_screen.dart';

class _FakeSettings extends SettingsNotifier {
  final String vaultPath;
  _FakeSettings(this.vaultPath);

  @override
  Future<SettingsState> build() async =>
      SettingsState(vaultPath: vaultPath, isLoading: false);
}

class _ReadOnlyStorage extends IoVaultStorage {
  const _ReadOnlyStorage(super.rootPath);

  @override
  Future<void> writeString(String path, String content) async =>
      throw VaultStorageException(path, '沒有寫入權限');
}

const _original =
    '## 🏨 住宿\n\n\n### 舊景點\n- 地圖ID：ChIJ_old\n- 備註：\n\n\n## 📝 備註\n';
const _name = '名稱（必填）';
const _url = '網址';
const _coordinates = '座標或含座標的網址';

void main() {
  final schemaSource = File(
    'assets/schemas/trip_schema_v1.yml',
  ).readAsStringSync();
  late Directory vault;
  late File file;

  setUp(() async {
    // 有座標的景點會讓清單頁建立地圖的原生畫面，測試環境沒有實作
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
    // 地圖畫面的編號在整個測試檔裡遞增，每個畫面各用一個頻道
    for (var id = 0; id < 10; id++) {
      final map = MethodChannel('plugins.flutter.io/google_maps_$id');
      messenger.setMockMethodCallHandler(map, (call) async => null);
      addTearDown(() => messenger.setMockMethodCallHandler(map, null));
    }
    vault = await Directory.systemTemp.createTemp('vault_trip_add_place_test');
    addTearDown(() => vault.delete(recursive: true));
    file = File('${vault.path}/list.md')..writeAsStringSync(_original);
  });

  // 真實的檔案 IO 不會跟著假時鐘前進；每一步 await 都要 pump 一次才會往下走
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> openForm(
    WidgetTester tester, {
    List<Override> overrides = const [],
  }) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final note =
        SchemaParser(
              SchemaLoader().parse(schemaSource),
            ).parse(filePath: 'list.md', content: _original)
            as LocationNote;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsProvider.overrideWith(() => _FakeSettings(vault.path)),
          builtInSchemaSourceProvider.overrideWith((ref) async => schemaSource),
          ...overrides,
        ],
        child: MaterialApp(
          builder: legacyMaterialBridge,
          home: LocationDetailScreen(note: note),
        ),
      ),
    );
    await settle(tester);
    await tester.tap(find.byTooltip('新增景點'));
    await settle(tester);
  }

  Finder input(String label) => find.widgetWithText(TextField, label);

  /// 等到新增表單關閉（儲存、重新載入、關閉動畫都要時間；CI 比較慢）
  Future<void> settleUntilFormClosed(WidgetTester tester) async {
    for (
      var i = 0;
      i < 200 && find.byType(AddPlaceScreen).evaluate().isNotEmpty;
      i++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(FilledButton, '儲存'));
    await settle(tester);
  }

  testWidgets('座標欄可以開地圖選位置；沒點之前不能確認', (tester) async {
    await openForm(tester);
    await tester.tap(find.byTooltip('在地圖上選位置'));
    await settle(tester);
    expect(find.text('點地圖放上標記'), findsOneWidget);
    final confirm = find.widgetWithText(FilledButton, '使用這個位置');
    expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
    await tester.pageBack();
    await settle(tester);
    expect(input(_coordinates), findsOneWidget);
  });

  testWidgets('新增後清單立刻出現新景點', (tester) async {
    await openForm(tester);
    await tester.enterText(input(_name), '新景點');
    await save(tester);
    await settleUntilFormClosed(tester);
    expect(find.text('新景點'), findsOneWidget);
    expect(find.text('已新增「新景點」'), findsOneWidget);
    expect(file.readAsStringSync(), contains('### 新景點'));
  });

  testWidgets('名稱空白不寫入', (tester) async {
    await openForm(tester);
    await tester.enterText(input(_name), '   ');
    await save(tester);
    expect(find.text('名稱必填'), findsOneWidget);
    expect(file.readAsStringSync(), _original);
  });

  testWidgets('座標認不出不寫入', (tester) async {
    await openForm(tester);
    await tester.enterText(input(_name), '新景點');
    await tester.enterText(input(_coordinates), 'abc');
    await save(tester);
    expect(find.text('認不出座標'), findsOneWidget);
    expect(file.readAsStringSync(), _original);
  });

  testWidgets('網址帶入座標與地圖ID', (tester) async {
    await openForm(tester);
    await tester.enterText(input(_name), '新景點');
    await tester.enterText(
      input(_url),
      'https://www.google.com/maps/x/!3d35.1!4d139.2?query_place_id=ChIJ_n',
    );
    await save(tester);
    expect(file.readAsStringSync(), contains('- 經緯度：35.1, 139.2'));
    expect(file.readAsStringSync(), contains('- 地圖ID：ChIJ_n'));
  });

  testWidgets('網址欄貼上分享的整段文字：只存網址', (tester) async {
    await openForm(tester);
    await tester.enterText(input(_name), '新景點');
    await tester.enterText(input(_url), '淺草寺\nhttps://maps.app.goo.gl/abc');
    await save(tester);
    expect(
      file.readAsStringSync(),
      contains('- 網址：https://maps.app.goo.gl/abc\n'),
    );
  });

  testWidgets('重複地圖ID先詢問', (tester) async {
    await openForm(tester);
    await tester.enterText(input(_name), '新景點');
    await tester.enterText(input('地圖ID'), 'ChIJ_old');
    await save(tester);
    expect(find.text('清單裡已經有這個地點'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await settle(tester);
    expect(file.readAsStringSync(), _original);

    await save(tester);
    await tester.tap(find.text('仍要新增'));
    await settle(tester);
    expect(file.readAsStringSync(), contains('### 新景點'));
  });

  testWidgets('同名的景點先詢問', (tester) async {
    await openForm(tester);
    await tester.enterText(input(_name), '舊景點');
    await save(tester);
    expect(find.text('清單裡已經有這個地點'), findsOneWidget);
    expect(file.readAsStringSync(), _original);
  });

  testWidgets('連點儲存只新增一筆', (tester) async {
    await openForm(tester);
    await tester.enterText(input(_name), '新景點');
    final button = find.widgetWithText(FilledButton, '儲存');
    await tester.tap(button);
    await tester.tap(button);
    await settle(tester);
    expect('### 新景點'.allMatches(file.readAsStringSync()), hasLength(1));
  });

  testWidgets('寫入失敗保留表單', (tester) async {
    await openForm(
      tester,
      overrides: [
        vaultStorageProvider.overrideWith(
          (ref) async => _ReadOnlyStorage(vault.path),
        ),
      ],
    );
    await tester.enterText(input(_name), '新景點');
    await save(tester);
    expect(find.textContaining('無法儲存'), findsOneWidget);
    expect(find.text('新景點'), findsOneWidget);
    expect(file.readAsStringSync(), _original);
  });
}

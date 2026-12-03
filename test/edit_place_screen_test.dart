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
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';
import 'package:vault_trip/services/storage/io_vault_storage.dart';
import 'package:vault_trip/services/storage/vault_storage.dart';
import 'package:vault_trip/states/settings_state.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';
import 'package:vault_trip/views/location/location_detail_screen.dart';
import 'package:vault_trip/views/location/location_item_detail_screen.dart';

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

/// 測試環境的預設實作沒有地面覆蓋層；地圖重建時會呼叫到
class _FakeMaps extends MethodChannelGoogleMapsFlutter {
  @override
  Future<void> updateGroundOverlays(
    GroundOverlayUpdates updates, {
    required int mapId,
  }) async {}
}

const _original =
    '## 🏨 住宿\n\n\n### 甲\n- 網址：\n- 地址：舊址\n- 經緯度：1.5, 2.5\n- 地圖ID：\n- 備註：\n\n\n## 🍜 美食推薦\n\n\n## 📝 備註\n';
const _name = '名稱（必填）';
const _coordinates = '座標或含座標的網址';

void main() {
  final schemaSource = File(
    'assets/schemas/trip_schema_v1.yml',
  ).readAsStringSync();
  late Directory vault;
  late File file;

  setUp(() async {
    final maps = GoogleMapsFlutterPlatform.instance;
    GoogleMapsFlutterPlatform.instance = _FakeMaps();
    addTearDown(() => GoogleMapsFlutterPlatform.instance = maps);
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
    for (var id = 0; id < 100; id++) {
      final map = MethodChannel('plugins.flutter.io/google_maps_$id');
      messenger.setMockMethodCallHandler(map, (call) async => null);
      addTearDown(() => messenger.setMockMethodCallHandler(map, null));
    }
    vault = await Directory.systemTemp.createTemp('vault_trip_edit_place_test');
    addTearDown(() => vault.delete(recursive: true));
    file = File('${vault.path}/list.md');
  });

  // 真實的檔案 IO 不會跟著假時鐘前進；每一步 await 都要 pump 一次才會往下走
  Future<void> settle(WidgetTester tester, [int times = 40]) async {
    for (var i = 0; i < times; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  /// 開清單頁，點第 [index] 個叫 [name] 的景點進詳情頁
  Future<void> openDetail(
    WidgetTester tester, {
    String content = _original,
    String name = '甲',
    int index = 0,
    String? filter,
    List<Override> overrides = const [],
  }) async {
    file.writeAsStringSync(content);
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final note =
        SchemaParser(
              SchemaLoader().parse(schemaSource),
            ).parse(filePath: 'list.md', content: content)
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
    if (filter != null) {
      await tester.tap(find.widgetWithText(ChoiceChip, filter));
      await settle(tester, 5);
    }
    await tester.tap(find.widgetWithText(ListTile, name).at(index));
    await settle(tester);
  }

  Future<void> openForm(WidgetTester tester) async {
    await tester.tap(find.byTooltip('編輯'));
    await settle(tester);
  }

  Finder input(String label) => find.widgetWithText(TextField, label);
  String text(WidgetTester tester, String label) =>
      tester.widget<TextField>(input(label)).controller!.text;

  /// 儲存或刪除後等到回到清單
  Future<void> settleUntilList(WidgetTester tester) async {
    for (
      var i = 0;
      i < 200 && find.byType(LocationItemDetailScreen).evaluate().isNotEmpty;
      i++
    ) {
      await settle(tester, 1);
    }
  }

  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(FilledButton, '儲存'));
    await settle(tester);
  }

  Future<void> confirmDelete(WidgetTester tester, String button) async {
    await tester.tap(find.byTooltip('刪除'));
    await settle(tester);
    await tester.tap(find.widgetWithText(TextButton, button));
    await settle(tester);
  }

  testWidgets('預填現值；改地址只差該行，回到清單', (tester) async {
    await openDetail(tester);
    await openForm(tester);
    expect(find.text('編輯景點'), findsOneWidget);
    expect(text(tester, _name), '甲');
    expect(text(tester, '地址'), '舊址');
    expect(text(tester, _coordinates), '1.5, 2.5');
    await tester.enterText(input('地址'), '新址');
    await save(tester);
    await settleUntilList(tester);
    expect(file.readAsStringSync(), _original.replaceFirst('舊址', '新址'));
    expect(find.byType(LocationDetailScreen), findsOneWidget);
    expect(find.text('已儲存「甲」'), findsOneWidget);
  });

  testWidgets('只加前後空白：檔案不變', (tester) async {
    await openDetail(tester);
    await openForm(tester);
    await tester.enterText(input('地址'), '  舊址 ');
    final before = file.lastModifiedSync();
    await save(tester);
    await settleUntilList(tester);
    expect(file.readAsStringSync(), _original);
    expect(file.lastModifiedSync(), before);
  });

  testWidgets('換區塊', (tester) async {
    await openDetail(tester);
    await openForm(tester);
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await settle(tester);
    await tester.tap(find.text('🍜 美食推薦').last);
    await settle(tester);
    await save(tester);
    await settleUntilList(tester);
    final content = file.readAsStringSync();
    expect(content.indexOf('### 甲'), greaterThan(content.indexOf('## 🍜')));
    expect(find.widgetWithText(ExpansionTile, '🍜 美食推薦'), findsOneWidget);
    expect(find.widgetWithText(ExpansionTile, '🏨 住宿'), findsNothing);
  });

  const url =
      'https://www.google.com/maps/x/!3d35.1!4d139.2?query_place_id=ChIJ_n';

  testWidgets('只改網址：空的地圖ID被帶入，已有的座標不覆蓋', (tester) async {
    await openDetail(tester);
    await openForm(tester);
    await tester.enterText(input('網址'), url);
    await save(tester);
    await settleUntilList(tester);
    expect(file.readAsStringSync(), contains('- 地圖ID：ChIJ_n'));
    expect(file.readAsStringSync(), contains('- 經緯度：1.5, 2.5'));
  });

  testWidgets('只改網址：空的座標被帶入', (tester) async {
    await openDetail(tester, content: '## 🏨 住宿\n### 甲\n- 網址：\n- 備註：\n');
    await openForm(tester);
    await tester.enterText(input('網址'), url);
    await save(tester);
    await settleUntilList(tester);
    expect(file.readAsStringSync(), contains('- 經緯度：35.1, 139.2'));
  });

  testWidgets('清空座標移除經緯度行', (tester) async {
    await openDetail(tester);
    await openForm(tester);
    await tester.enterText(input(_coordinates), '');
    await save(tester);
    await settleUntilList(tester);
    expect(
      file.readAsStringSync(),
      _original.replaceFirst('- 經緯度：1.5, 2.5\n', ''),
    );
  });

  testWidgets('刪除：取消不動，確認後消失', (tester) async {
    await openDetail(tester);
    await confirmDelete(tester, '取消');
    expect(file.readAsStringSync(), _original);
    await confirmDelete(tester, '刪除');
    await settleUntilList(tester);
    expect(file.readAsStringSync(), isNot(contains('### 甲')));
    expect(find.widgetWithText(ListTile, '甲'), findsNothing);
    expect(find.text('已刪除「甲」'), findsOneWidget);
  });

  testWidgets('開詳情後檔案被改：顯示無法修改', (tester) async {
    await openDetail(tester);
    file.writeAsStringSync(_original.replaceFirst('舊址', '同步改的'));
    await openForm(tester);
    expect(find.textContaining('這個景點無法在此修改'), findsOneWidget);
    expect(find.text('編輯景點'), findsNothing);
  });

  testWidgets('寫入失敗保留表單', (tester) async {
    await openDetail(
      tester,
      overrides: [
        vaultStorageProvider.overrideWith(
          (ref) async => _ReadOnlyStorage(vault.path),
        ),
      ],
    );
    await openForm(tester);
    await tester.enterText(input('地址'), '新址');
    await save(tester);
    expect(find.textContaining('無法儲存'), findsOneWidget);
    expect(text(tester, '地址'), '新址');
    expect(file.readAsStringSync(), _original);
  });

  testWidgets('篩選下刪除相同內容的第二筆，刪到正確那一筆', (tester) async {
    const content =
        '## 🏨 住宿\n### 甲\n- [x] 已預約\n\n### 中\n- [ ] 已預約\n\n### 甲\n- [x] 已預約\n';
    await openDetail(tester, content: content, index: 1, filter: '已預約');
    await confirmDelete(tester, '刪除');
    await settleUntilList(tester);
    expect(
      file.readAsStringSync(),
      '## 🏨 住宿\n### 甲\n- [x] 已預約\n\n### 中\n- [ ] 已預約\n',
    );
  });

  testWidgets('編輯子清單備註後儲存，縮排與版面不變', (tester) async {
    const content = '## 🏨 住宿\n### 甲\n- 備註：\n  - 早上去\n';
    await openDetail(tester, content: content);
    await openForm(tester);
    await tester.enterText(input('備註'), '\n  - 早上去\n  - 帶護照');
    await save(tester);
    await settleUntilList(tester);
    expect(file.readAsStringSync(), '$content  - 帶護照\n');
  });
}

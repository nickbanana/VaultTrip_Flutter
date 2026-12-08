import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/providers/share_provider.dart';
import 'package:vault_trip/services/share/short_link_resolver.dart';
import 'package:vault_trip/services/share/tabelog_page.dart';
import 'package:vault_trip/states/settings_state.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';
import 'package:vault_trip/views/share/share_import_screen.dart';

class _FakeSettings extends SettingsNotifier {
  final String? vaultPath;
  _FakeSettings(this.vaultPath);

  @override
  Future<SettingsState> build() async =>
      SettingsState(vaultPath: vaultPath, isLoading: false);
}

const _shared = '好吃的店\nhttps://maps.app.goo.gl/abc';
const _shop =
    'https://www.google.com/maps/place/New+Ramen/data=!3d35.7001!4d139.7';
const _pin = 'https://www.google.com/maps/search/35.7001,+139.7';

void main() {
  final schemaSource = File(
    'assets/schemas/trip_schema_v1.yml',
  ).readAsStringSync();
  late Directory vault;

  void write(String name, String latitude) =>
      File('${vault.path}/$name').writeAsStringSync(
        '## 🏨 住宿\n\n\n### $name 的景點\n- 經緯度：$latitude, 139.7\n- 備註：\n',
      );

  setUp(() async {
    final messenger = TestWidgetsFlutterBinding.instance.defaultBinaryMessenger;
    for (final channel in [
      SystemChannels.platform_views,
      const MethodChannel('plugins.flutter.io/google_maps_0'),
    ]) {
      messenger.setMockMethodCallHandler(channel, (call) async => null);
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    }
    vault = await Directory.systemTemp.createTemp('vault_trip_share_test');
    addTearDown(() => vault.delete(recursive: true));
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> open(
    WidgetTester tester, {
    String shared = _shared,
    required RedirectFetcher fetch,
    PageFetcher? fetchPage,
    bool hasVault = true,
  }) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsProvider.overrideWith(
            () => _FakeSettings(hasVault ? vault.path : null),
          ),
          builtInSchemaSourceProvider.overrideWith((ref) async => schemaSource),
          redirectFetcherProvider.overrideWithValue(fetch),
          if (fetchPage != null)
            tabelogPageFetcherProvider.overrideWithValue(fetchPage),
        ],
        child: MaterialApp(
          builder: legacyMaterialBridge,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => ShareImportScreen(sharedText: shared),
                  ),
                ),
                child: const Text('分享'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('分享'));
    await settle(tester);
  }

  String textOf(WidgetTester tester, String label) => tester
      .widget<TextField>(find.widgetWithText(TextField, label))
      .controller!
      .text;

  testWidgets('近的清單排第一；表單預填；存檔寫入名稱與座標', (tester) async {
    write('a遠.md', '36.0');
    write('b近.md', '35.7011');
    await open(tester, fetch: (_) async => _shop);

    expect(
      tester.getTopLeft(find.text('b近')).dy,
      lessThan(tester.getTopLeft(find.text('a遠')).dy),
    );
    expect(find.textContaining('最近'), findsOneWidget);
    expect(find.textContaining('111 公尺'), findsOneWidget);
    expect(find.textContaining('33.3 公里'), findsOneWidget);

    await tester.tap(find.text('b近'));
    await settle(tester);
    expect(textOf(tester, '名稱（必填）'), 'New Ramen');
    expect(textOf(tester, '座標或含座標的網址'), '35.7001, 139.7');
    expect(textOf(tester, '網址'), 'https://maps.app.goo.gl/abc');

    await tester.tap(find.widgetWithText(FilledButton, '儲存'));
    await settle(tester);
    final content = File('${vault.path}/b近.md').readAsStringSync();
    expect(content, contains('### New Ramen'));
    expect(content, contains('- 經緯度：35.7001, 139.7\n'));
    expect(find.text('分享'), findsOneWidget); // 回到原本的畫面
  });

  testWidgets('圖釘：名稱空白、座標已填', (tester) async {
    write('a.md', '35.7');
    await open(tester, fetch: (_) async => _pin);
    await tester.tap(find.text('a'));
    await settle(tester);
    expect(textOf(tester, '名稱（必填）'), '');
    expect(textOf(tester, '座標或含座標的網址'), '35.7001, 139.7');
  });

  testWidgets('展開失敗：表單顯示提示、網址已填、座標空白', (tester) async {
    write('a.md', '35.7');
    await open(tester, fetch: (_) async => throw Exception('offline'));
    await tester.tap(find.text('a'));
    await settle(tester);
    expect(find.text('取不到座標，請手動補上'), findsOneWidget);
    expect(textOf(tester, '網址'), 'https://maps.app.goo.gl/abc');
    expect(textOf(tester, '座標或含座標的網址'), '');
  });

  const tabelogShared = '網元料理 德造丸 本店\nhttps://tabelog.com/tw/x/22000227/';
  const tabelogHtml =
      '{"@type":"GeoCoordinates","latitude":35.7005,"longitude":139.7}';

  testWidgets('Tabelog：名稱取自分享文字、座標取自頁面，依距離排序', (tester) async {
    write('a遠.md', '36.0');
    write('b近.md', '35.7011');
    await open(
      tester,
      shared: tabelogShared,
      fetch: (_) async => throw Exception('不該展開短連結'),
      fetchPage: (_) async => tabelogHtml,
    );
    expect(
      tester.getTopLeft(find.text('b近')).dy,
      lessThan(tester.getTopLeft(find.text('a遠')).dy),
    );
    await tester.tap(find.text('b近'));
    await settle(tester);
    expect(textOf(tester, '名稱（必填）'), '網元料理 德造丸 本店');
    expect(textOf(tester, '座標或含座標的網址'), '35.7005, 139.7');
    expect(textOf(tester, '網址'), 'https://tabelog.com/tw/x/22000227/');
  });

  testWidgets('Tabelog：頁面抓不到時提示手動補座標', (tester) async {
    write('a.md', '35.7');
    await open(
      tester,
      shared: tabelogShared,
      fetch: (_) async => null,
      fetchPage: (_) async => throw Exception('offline'),
    );
    await tester.tap(find.text('a'));
    await settle(tester);
    expect(find.text('取不到座標，請手動補上'), findsOneWidget);
    expect(textOf(tester, '名稱（必填）'), '網元料理 德造丸 本店');
  });

  testWidgets('不支援的分享', (tester) async {
    write('a.md', '35.7');
    await open(
      tester,
      shared: 'https://example.com',
      fetch: (_) async => _shop,
    );
    expect(find.text('只支援 Google 地圖與 Tabelog 的分享'), findsOneWidget);
  });

  testWidgets('沒選資料夾', (tester) async {
    await open(tester, hasVault: false, fetch: (_) async => _shop);
    expect(find.text('請先選擇旅途資料夾'), findsOneWidget);
  });

  testWidgets('沒有清單：建立新清單後直接進表單並存檔', (tester) async {
    await open(tester, fetch: (_) async => _shop);
    expect(find.text('還沒有景點清單，先建立一份'), findsOneWidget);

    await tester.tap(find.text('建立新清單'));
    await settle(tester);
    await tester.enterText(find.byType(TextField), '東京');
    await tester.tap(find.text('建立'));
    await settle(tester);

    expect(textOf(tester, '名稱（必填）'), 'New Ramen');
    await tester.tap(find.widgetWithText(FilledButton, '儲存'));
    await settle(tester);
    // 資料夾是平的、也沒有 04_景點筆記：放根目錄
    final content = File('${vault.path}/東京.md').readAsStringSync();
    expect(content, startsWith('# 東京\n'));
    expect(content, contains('## 🏨 住宿'));
    expect(content, contains('### New Ramen'));
  });

  testWidgets('建立新清單：可以選資料夾', (tester) async {
    // 空資料夾也可以選
    Directory('${vault.path}/其他').createSync();
    await open(tester, fetch: (_) async => _shop);
    await tester.tap(find.text('建立新清單'));
    await settle(tester);
    await tester.enterText(find.byType(TextField), '京都');
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await settle(tester);
    await tester.tap(find.text('其他').last);
    await settle(tester);
    await tester.tap(find.text('建立'));
    await settle(tester);
    expect(File('${vault.path}/其他/京都.md').existsSync(), isTrue);
  });

  testWidgets('建立新清單：同名不覆蓋', (tester) async {
    Directory('${vault.path}/04_景點筆記').createSync();
    File('${vault.path}/04_景點筆記/東京.md').writeAsStringSync('原本的內容');
    await open(tester, fetch: (_) async => _shop);
    await tester.tap(find.text('建立新清單'));
    await settle(tester);
    await tester.enterText(find.byType(TextField), '東京');
    await tester.tap(find.text('建立'));
    await settle(tester);
    expect(find.text('已經有「東京」這份筆記'), findsOneWidget);
    expect(File('${vault.path}/04_景點筆記/東京.md').readAsStringSync(), '原本的內容');
  });

  testWidgets('解析中返回：之後完成也不出現任何畫面或例外', (tester) async {
    write('a.md', '35.7');
    final pending = Completer<String?>();
    await open(tester, fetch: (_) => pending.future);
    expect(find.text('解析中…'), findsOneWidget);
    await tester.pageBack();
    await settle(tester);
    pending.complete(_shop);
    await settle(tester);
    expect(find.text('分享'), findsOneWidget);
    expect(find.byType(ShareImportScreen), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

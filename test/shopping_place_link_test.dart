import 'support/l10n.dart';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';
import 'package:vault_trip/views/itinerary/shopping_list_screen.dart';
import 'package:vault_trip/widgets/home/home_shopping_card.dart';

import 'support/sync_vault.dart';
import 'support/fakes.dart';

void main() {
  late Directory vault;

  setUp(() async {
    vault = await Directory.systemTemp.createTemp('vault_trip_shop_place');
    addTearDown(() => vault.delete(recursive: true));
    for (final f in Directory('docs/sample-trip').listSync()) {
      if (f is File) {
        f.copySync('${vault.path}/${f.uri.pathSegments.last}');
      }
    }
  });

  testWidgets('編輯面板「選景點」：地點寫成景點連結，清單列出現開啟景點的圖示', (tester) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          syncVaultOverride,
          settingsProvider.overrideWith(() => FakeSettings(vault.path)),
          builtInSchemaSourceProvider.overrideWith(
            (ref) async => builtInSchemaSource,
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: testLocalizationsDelegates,
          supportedLocales: const [Locale('zh', 'TW')],
          locale: testLocale,

          builder: legacyMaterialBridge,
          home: const ShoppingListScreen(),
        ),
      ),
    );
    await settle(tester);
    await tester.tap(find.byKey(const Key('shopping-add')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('shopping-name')), '人形燒');
    await tester.ensureVisible(find.byKey(const Key('shopping-pick-place')));
    await tester.tap(find.byKey(const Key('shopping-pick-place')));
    await settle(tester);
    await tester.tap(find.text('淺草寺').first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('shopping-save')));
    await tester.tap(find.byKey(const Key('shopping-save')));
    await tester.pumpAndSettle();
    await settle(tester);
    expect(
      File('${vault.path}/代購清單.md').readAsStringSync(),
      contains('- [ ] 人形燒\n  - 地點：[[景點-東京#淺草寺|淺草寺]]\n'),
    );
    expect(find.text('人形燒'), findsOneWidget);
    expect(find.byTooltip('開啟景點：淺草寺'), findsOneWidget);
  });

  testWidgets('多個候選景點：編輯面板顯示名稱標籤、按鈕先跳出候選清單', (tester) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          syncVaultOverride,
          settingsProvider.overrideWith(() => FakeSettings(vault.path)),
          builtInSchemaSourceProvider.overrideWith(
            (ref) async => builtInSchemaSource,
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: testLocalizationsDelegates,
          supportedLocales: const [Locale('zh', 'TW')],
          locale: testLocale,

          builder: legacyMaterialBridge,
          home: const ShoppingListScreen(),
        ),
      ),
    );
    await settle(tester);
    // 單一景點的項目照舊：tooltip 直接是景點名稱
    expect(find.byTooltip('開啟景點：阿美橫町'), findsOneWidget);
    // 兩個候選的項目：按鈕先跳出候選清單
    await tester.ensureVisible(find.byTooltip('選一個候選景點開啟'));
    await tester.tap(find.byTooltip('選一個候選景點開啟'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('shopping-place-option-上野公園')), findsOneWidget);
    expect(
      find.byKey(const Key('shopping-place-option-東京晴空塔')),
      findsOneWidget,
    );
    await tester.tapAt(const Offset(10, 10)); // 點外面關掉
    await tester.pumpAndSettle();

    // 編輯：地點是名稱標籤，不是 [[…]] 原文；移除一個、存檔後檔案只剩一個連結
    await tester.tap(find.text('自動鉛筆'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('shopping-place-chip-上野公園')), findsOneWidget);
    expect(find.textContaining('[['), findsNothing);
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('shopping-place-chip-上野公園')),
        matching: find.byIcon(Icons.clear),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('shopping-save')));
    await tester.tap(find.byKey(const Key('shopping-save')));
    await tester.pumpAndSettle();
    await settle(tester);
    expect(
      File('${vault.path}/代購清單.md').readAsStringSync(),
      contains('地點：[[景點-東京#東京晴空塔|東京晴空塔]]\n'),
    );
  });

  testWidgets('首頁卡片：還剩幾項沒買；沒有代購項目不顯示', (tester) async {
    final schema = builtInSchema;
    final note = GenericNote(
      filePath: '代購清單.md',
      title: '代購清單',
      rawContent: '# 代購清單\n\n## 🛍️ 購物/代購事項\n\n- [ ] 茶\n- [x] 傘\n- [ ] 筆\n',
    );
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: testLocalizationsDelegates,
        supportedLocales: const [Locale('zh', 'TW')],
        locale: testLocale,

        builder: legacyMaterialBridge,
        home: Scaffold(
          body: HomeShoppingCard(notes: [note], schema: schema),
        ),
      ),
    );
    expect(find.text('還剩 2 項沒買，已買 1／3'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: testLocalizationsDelegates,
        supportedLocales: const [Locale('zh', 'TW')],
        locale: testLocale,

        builder: legacyMaterialBridge,
        home: Scaffold(
          body: HomeShoppingCard(notes: const [], schema: schema),
        ),
      ),
    );
    expect(find.byKey(const Key('home-shopping')), findsNothing);
  });
}

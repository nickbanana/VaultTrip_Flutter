import 'support/l10n.dart';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/services/diagnostics/error_log.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';
import 'package:vault_trip/views/itinerary/itinerary_detail_screen.dart';
import 'package:vault_trip/views/itinerary/shopping_list_screen.dart';

import 'support/sync_vault.dart';
import 'support/fakes.dart';

const _trip =
    '# 行程\n\n## 📋 行程概要\n\n\n### 📆 2025/10/18（六）\n- 早餐\n\n'
    '## 🛍️ 購物/代購事項\n\n'
    '- [ ] 退熱貼\n'
    '  - 委託：小明\n'
    '  - 數量：2\n'
    '  - 預算：¥1,000\n'
    '- [x] 東京香蕉\n'
    '  - 委託：媽媽\n'
    '  - 實付：¥1,380\n'
    '  - 網址：https://example.com/banana\n'
    '- 淺草傳統和菓子\n\n'
    '## 📎 備註\n\n手寫\n';

void main() {
  late Directory vault;
  late File trip;

  setUp(() async {
    vault = await Directory.systemTemp.createTemp('vault_trip_shopping');
    addTearDown(() => vault.delete(recursive: true));
    trip = File('${vault.path}/trip.md')..writeAsStringSync(_trip);
  });

  Future<void> open(WidgetTester tester, {bool viaDetail = false}) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final schema = builtInSchema;
    final note =
        SchemaParser(
              schema,
            ).parse(filePath: 'trip.md', content: trip.readAsStringSync())
            as ItineraryNote;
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
          home: viaDetail
              ? ItineraryDetailScreen(note: note)
              : const ShoppingListScreen(),
        ),
      ),
    );
    await settle(tester);
  }

  testWidgets('行程頁右上角的購物籃可進代購清單', (tester) async {
    await open(tester, viaDetail: true);
    await tester.tap(find.byKey(const Key('appbar-shopping')));
    await settle(tester);
    expect(find.byType(ShoppingListScreen), findsOneWidget);
    expect(find.text('已買 1／2'), findsOneWidget);
  });

  testWidgets('顯示：摘要、依委託人分組、舊寫法放在最後', (tester) async {
    await open(tester);
    expect(find.text('已買 1／2'), findsOneWidget);
    expect(find.text('媽媽'), findsOneWidget);
    expect(find.text('小明'), findsOneWidget);
    expect(find.text('東京香蕉'), findsOneWidget);
    expect(find.text('其他（沒有核取方塊）'), findsOneWidget);
    expect(find.text('淺草傳統和菓子'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('其他（沒有核取方塊）')).dy,
      greaterThan(tester.getTopLeft(find.text('小明')).dy),
    );
    expect(find.byKey(const Key('shopping-link-4')), findsOneWidget);
  });

  testWidgets('勾選：只改方括號', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('shopping-check-0')));
    await tester.pumpAndSettle();
    await settle(tester);
    expect(
      trip.readAsStringSync(),
      _trip.replaceFirst('- [ ] 退熱貼', '- [x] 退熱貼'),
    );
  });

  testWidgets('已買未收款：點圖示標成已收款，只加一行', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('shopping-received-4')));
    await tester.pumpAndSettle();
    await settle(tester);
    expect(
      trip.readAsStringSync(),
      _trip.replaceFirst(
        '  - 網址：https://example.com/banana\n',
        '  - 網址：https://example.com/banana\n  - 已收款：是\n',
      ),
    );
  });

  testWidgets('新增：寫在區塊最後，其餘原樣', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('shopping-add')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('shopping-name')), '藥膏');
    await tester.enterText(find.byKey(const Key('shopping-client')), '阿姨');
    await tester.tap(find.byKey(const Key('shopping-save')));
    await tester.pumpAndSettle();
    await settle(tester);
    // 還沒有獨立的代購清單筆記：新增時建立，行程筆記不動
    expect(trip.readAsStringSync(), _trip);
    expect(
      File('${vault.path}/代購清單.md').readAsStringSync(),
      '# 代購清單\n\n## 🛍️ 購物/代購事項\n\n- [ ] 藥膏\n  - 委託：阿姨\n',
    );
  });

  testWidgets('已有獨立的代購清單筆記：新增寫進去，兩邊的項目都顯示', (tester) async {
    final shared = File('${vault.path}/代購清單.md')
      ..writeAsStringSync('# 代購清單\n\n## 🛍️ 購物/代購事項\n\n- [ ] 護手霜\n  - 委託：阿姨\n');
    await open(tester);
    expect(find.text('護手霜'), findsOneWidget);
    expect(find.text('退熱貼'), findsOneWidget);
    expect(find.text('已買 1／3'), findsOneWidget);
    await tester.tap(find.byKey(const Key('shopping-add')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('shopping-name')), '藥膏');
    await tester.ensureVisible(find.byKey(const Key('shopping-save')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('shopping-save')));
    await tester.pumpAndSettle();
    await settle(tester);
    expect(trip.readAsStringSync(), _trip);
    expect(
      shared.readAsStringSync(),
      '# 代購清單\n\n## 🛍️ 購物/代購事項\n\n- [ ] 護手霜\n  - 委託：阿姨\n- [ ] 藥膏\n',
    );
  });

  testWidgets('行程筆記裡舊寫法的項目照樣能勾選（寫回行程筆記）', (tester) async {
    File(
      '${vault.path}/代購清單.md',
    ).writeAsStringSync('# 代購清單\n\n## 🛍️ 購物/代購事項\n\n- [ ] 護手霜\n');
    await open(tester);
    await tester.tap(find.text('退熱貼'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('shopping-done')));
    await tester.tap(find.byKey(const Key('shopping-save')));
    await tester.pumpAndSettle();
    await settle(tester);
    expect(
      trip.readAsStringSync(),
      _trip.replaceFirst('- [ ] 退熱貼', '- [x] 退熱貼'),
    );
  });

  testWidgets('搬移：行程筆記裡的代購項目搬進獨立筆記，先備份原檔', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('shopping-migrate')));
    await tester.pumpAndSettle();
    // 有核取方塊的預設勾選：退熱貼、東京香蕉；舊寫法不勾
    expect(find.text('搬入（2）'), findsOneWidget);
    await tester.tap(find.byKey(const Key('shopping-migrate-confirm')));
    await tester.pumpAndSettle();
    await settle(tester);
    final moved = File('${vault.path}/代購清單.md').readAsStringSync();
    expect(
      moved,
      '# 代購清單\n\n## 🛍️ 購物/代購事項\n\n'
      '- [ ] 退熱貼\n  - 委託：小明\n  - 數量：2\n  - 預算：¥1,000\n'
      '- [x] 東京香蕉\n  - 委託：媽媽\n  - 實付：¥1,380\n'
      '  - 網址：https://example.com/banana\n',
    );
    final left = trip.readAsStringSync();
    expect(left, isNot(contains('退熱貼')));
    expect(left, contains('- 淺草傳統和菓子'));
    // 原檔備份在隱藏資料夾
    final backups = Directory('${vault.path}/.vault_trip/backups');
    final saved = backups
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('trip.md'))
        .single;
    expect(saved.readAsStringSync(), _trip);
    // 沒勾的舊寫法項目還在行程筆記裡，入口仍在；清單仍顯示全部項目
    expect(find.byKey(const Key('shopping-migrate')), findsOneWidget);
    expect(find.text('東京香蕉'), findsOneWidget);
  });

  testWidgets('首頁卡片：沒有代購項目不顯示', (tester) async {
    // 只驗證卡片元件：見 home_screen_test；這裡確認入口頁沒有項目時畫面不當掉
    trip.writeAsStringSync(
      _trip.replaceAll(RegExp(r'- \[.\] [\s\S]*?(?=\n## 📎)'), ''),
    );
    await open(tester);
    expect(find.text('沒有符合的代購項目。'), findsOneWidget);
  });

  testWidgets('編輯：參考網址的鍵盤可以換行（一行一個）', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('shopping-add')));
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(
      find.byKey(const Key('shopping-urls')),
    );
    // 只有 multiline 的鍵盤右下角是換行，其他種類是「完成」
    expect(field.keyboardType, TextInputType.multiline);
  });

  testWidgets('編輯：改委託人只動那一行；刪除要確認', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('shopping-item-0')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('shopping-client')), '小華');
    await tester.tap(find.byKey(const Key('shopping-save')));
    await tester.pumpAndSettle();
    await settle(tester);
    expect(trip.readAsStringSync(), _trip.replaceFirst('委託：小明', '委託：小華'));

    await tester.tap(find.byKey(const Key('shopping-item-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('shopping-delete')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('刪除').last);
    await tester.pumpAndSettle();
    await settle(tester);
    expect(trip.readAsStringSync(), isNot(contains('退熱貼')));
    expect(trip.readAsStringSync(), contains('- [x] 東京香蕉'));
  });

  testWidgets('新增：輸入名單以外的委託人並選存進名單，建立 委託人.md', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('shopping-add')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('shopping-name')), '藥膏');
    await tester.enterText(find.byKey(const Key('shopping-client')), '阿姨');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('shopping-save-client')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('shopping-save')));
    await tester.pumpAndSettle();
    // 先寫代購清單、重新讀取，才寫委託人名單
    final roster = File('${vault.path}/委託人.md');
    await waitForFile(tester, roster, (c) => c.contains('- 阿姨\n'));
    await settle(tester);
    expect(roster.readAsStringSync(), '# 委託人\n\n- 阿姨\n');
    expect(
      File('${vault.path}/代購清單.md').readAsStringSync(),
      contains('- [ ] 藥膏\n  - 委託：阿姨\n'),
    );
  });

  testWidgets('存檔失敗：提示之外也留下錯誤紀錄', (tester) async {
    final errors = <String>[];
    errorSink = errors.add;
    addTearDown(() => errorSink = null);
    await open(tester);
    // 畫面開著時在別處改過
    trip.writeAsStringSync(_trip.replaceFirst('退熱貼', '冰枕'));
    await tester.tap(find.byKey(const Key('shopping-check-0')));
    await tester.pumpAndSettle();
    await settle(tester);
    expect(errors.single, startsWith('儲存失敗：ShoppingChangedException'));
    expect(errors.single, contains('shopping_actions.dart'));
  });

  testWidgets('委託人名單存不進去：留下錯誤紀錄', (tester) async {
    final errors = <String>[];
    errorSink = errors.add;
    addTearDown(() => errorSink = null);
    // 同名的資料夾擋住了 委託人.md
    Directory('${vault.path}/委託人.md').createSync();
    await open(tester);
    await tester.tap(find.byKey(const Key('shopping-item-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('shopping-save-client')));
    await tester.tap(find.byKey(const Key('shopping-save')));
    await tester.pumpAndSettle();
    await settle(tester);
    expect(errors.single, startsWith('存進名單失敗：'));
    expect(errors.single, contains('委託人.md'));
  });

  testWidgets('依日期分組：沒填日期的是「未定哪天」', (tester) async {
    trip.writeAsStringSync(
      _trip.replaceFirst('  - 數量：2\n', '  - 數量：2\n  - 日期：2025-10-18\n'),
    );
    await open(tester);
    await tester.tap(find.text('日期'));
    await tester.pumpAndSettle();
    expect(find.text('2025/10/18'), findsWidgets);
    expect(find.text('未定哪天'), findsOneWidget);
  });

  testWidgets('行程頁的代購區塊卡片有摘要與入口', (tester) async {
    await open(tester, viaDetail: true);
    expect(find.byKey(const Key('shopping-card-summary')), findsOneWidget);
    await tester.tap(find.byKey(const Key('open-shopping')));
    await tester.pumpAndSettle();
    expect(find.text('代購清單'), findsOneWidget);
  });
}

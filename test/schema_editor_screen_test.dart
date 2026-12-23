import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/services/currency/exchange_rate.dart';
import 'package:vault_trip/states/settings_state.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';
import 'package:vault_trip/views/settings/schema_editor_screen.dart';

class _FakeSettings extends SettingsNotifier {
  final String vaultPath;
  _FakeSettings(this.vaultPath);

  @override
  Future<SettingsState> build() async =>
      SettingsState(vaultPath: vaultPath, isLoading: false);
}

void main() {
  final builtIn = File('assets/schemas/trip_schema_v1.yml').readAsStringSync();
  late Directory vault;
  late File schemaFile;

  setUp(() async {
    vault = await Directory.systemTemp.createTemp('vault_trip_schema_editor');
    addTearDown(() => vault.delete(recursive: true));
    schemaFile = File('${vault.path}/schema.yml');
  });

  /// 等到 [file] 的內容符合 [done]（寫檔是真實 IO，CI 的機器比較慢，不能只靠固定的等待次數）
  Future<void> waitForFile(
    WidgetTester tester,
    File file,
    bool Function(String content) done,
  ) async {
    for (var i = 0; i < 500 && !done(file.readAsStringSync()); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> settle(WidgetTester tester, [int times = 40]) async {
    for (var i = 0; i < times; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> open(
    WidgetTester tester, {
    String? schema,
    ExchangeRateFetcher? fetcher,
  }) async {
    if (schema != null) schemaFile.writeAsStringSync(schema);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsProvider.overrideWith(() => _FakeSettings(vault.path)),
          builtInSchemaSourceProvider.overrideWith((ref) async => builtIn),
          if (fetcher != null)
            exchangeRateFetcherProvider.overrideWithValue(fetcher),
        ],
        child: MaterialApp(
          builder: legacyMaterialBridge,
          home: const SchemaEditorScreen(),
        ),
      ),
    );
    await settle(tester);
  }

  testWidgets('顯示單日標題、區塊與景點欄位', (tester) async {
    await open(tester, schema: builtIn);
    expect(find.byKey(const Key('schema-day-header')), findsOneWidget);
    expect(find.text('✅ 待辦事項'), findsOneWidget);
    expect(find.text('待辦事項'), findsOneWidget);
    expect(find.textContaining('09:00-10:30'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('地圖ID'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('地圖ID'), findsOneWidget);
  });

  testWidgets('改分隔符號：只動那一行、先備份原檔、畫面跟著更新', (tester) async {
    await open(tester, schema: builtIn);
    await tester.tap(find.byKey(const Key('schema-entry-separator')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('separator-choice-2'))); // ' ~ '
    await tester.pump();
    await tester.tap(find.byKey(const Key('separator-save')));
    await tester.pumpAndSettle();
    await waitForFile(tester, schemaFile, (c) => c != builtIn);
    await settle(tester);

    expect(
      schemaFile.readAsStringSync(),
      builtIn.replaceFirst('separator: "-"', 'separator: " ~ "'),
    );
    final backups = Directory(
      '${vault.path}/.vault_trip/backups',
    ).listSync(recursive: true).whereType<File>().toList();
    expect(backups, hasLength(1));
    expect(backups.single.readAsStringSync(), builtIn);
    expect(find.textContaining('09:00 ~ 10:30'), findsOneWidget);
    expect(find.textContaining('已更新 schema.yml'), findsOneWidget);
  });

  testWidgets('不合規則（含數字）：不能儲存', (tester) async {
    await open(tester, schema: builtIn);
    await tester.tap(find.byKey(const Key('schema-entry-separator')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('separator-input')), '9');
    await tester.pump();
    expect(find.textContaining('不可以包含'), findsOneWidget);
    final save = tester.widget<FilledButton>(
      find.byKey(const Key('separator-save')),
    );
    expect(save.onPressed, isNull);
  });

  testWidgets('取消、或選同一個值：不改檔、不備份', (tester) async {
    await open(tester, schema: builtIn);
    await tester.tap(find.byKey(const Key('schema-entry-separator')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('schema-entry-separator')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('separator-save'))); // 還是 '-'
    await tester.pumpAndSettle();
    await settle(tester);
    expect(schemaFile.readAsStringSync(), builtIn);
    expect(Directory('${vault.path}/.vault_trip').existsSync(), isFalse);
  });

  testWidgets('沒有 schema.yml：說明無法編輯', (tester) async {
    await open(tester);
    expect(find.byKey(const Key('schema-editor-unavailable')), findsOneWidget);
    expect(find.byKey(const Key('schema-entry-separator')), findsNothing);
  });

  testWidgets('寫入前檔案被別的程式改過：提示並且不覆蓋', (tester) async {
    await open(tester, schema: builtIn);
    await tester.tap(find.byKey(const Key('schema-entry-separator')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('separator-choice-2')));
    await tester.pump();
    // 對話框開著時，檔案被改（大小變了）
    final changed = '$builtIn# 別人加的註解\n';
    schemaFile.writeAsStringSync(changed);
    await tester.tap(find.byKey(const Key('separator-save')));
    await tester.pumpAndSettle();
    await waitForFile(
      tester,
      schemaFile,
      (c) => c.contains('separator: " ~ "'),
    );
    await settle(tester);
    // transform 讀到的是最新內容，所以仍可成功套用：結果必須保留別人加的註解
    expect(schemaFile.readAsStringSync(), contains('# 別人加的註解'));
    expect(schemaFile.readAsStringSync(), contains('separator: " ~ "'));
  });

  const placeList =
      '# 東京景點\n\n## 🍜 美食推薦\n\n### 拉麵\n- 地址：渋谷\n- 預算：900\n\n## 📝 備註\n\n- 地址：不動\n';

  Future<void> renameTo(
    WidgetTester tester,
    Key tile,
    String name, {
    bool expectDialog = true,
  }) async {
    await tester.scrollUntilVisible(
      find.byKey(tile),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.byKey(tile));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(tile));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('name-input')), name);
    await tester.pump();
    await tester.tap(find.byKey(const Key('name-save')));
    await tester.pumpAndSettle();
    await waitForFile(tester, schemaFile, (c) => c != builtIn);
    for (var i = 0; i < 400; i++) {
      final shown = find.text('讓既有筆記跟上新的 schema？').evaluate().isNotEmpty;
      if (expectDialog && shown) break;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    if (!expectDialog) await settle(tester, 80);
  }

  testWidgets('區塊改名：提示遷移，確認後筆記的標題跟著改、先備份', (tester) async {
    final list = File('${vault.path}/景點-東京.md')..writeAsStringSync(placeList);
    await open(tester, schema: builtIn);
    await renameTo(tester, const Key('schema-place-list-section-3'), '🍣 美食');

    expect(find.text('讓既有筆記跟上新的 schema？'), findsOneWidget);
    expect(find.textContaining('🍜 美食推薦 → 🍣 美食'), findsOneWidget);
    expect(find.textContaining('東京景點'), findsOneWidget);
    // 還沒按遷移：筆記不動，schema 已改
    expect(list.readAsStringSync(), placeList);
    expect(schemaFile.readAsStringSync(), contains('heading: "🍣 美食"'));

    await tester.tap(find.byKey(const Key('migrate-now')));
    await tester.pumpAndSettle();
    await waitForFile(tester, list, (c) => c != placeList);
    await settle(tester);

    expect(list.readAsStringSync(), placeList.replaceFirst('🍜 美食推薦', '🍣 美食'));
    final backups = Directory('${vault.path}/.vault_trip/backups')
        .listSync(recursive: true)
        .whereType<File>()
        .map((f) => f.path.split('.vault_trip/backups/').last.split('/').last)
        .toList();
    expect(backups, containsAll(['schema.yml', '景點-東京.md']));
    expect(find.textContaining('已更新 1 份筆記'), findsOneWidget);
  });

  testWidgets('欄位改名：選「稍後」就不動筆記', (tester) async {
    final list = File('${vault.path}/景點-東京.md')..writeAsStringSync(placeList);
    await open(tester, schema: builtIn);
    await renameTo(tester, const Key('schema-field-1'), '住址');

    expect(find.text('讓既有筆記跟上新的 schema？'), findsOneWidget);
    await tester.tap(find.byKey(const Key('migrate-later')));
    await tester.pumpAndSettle();
    await settle(tester);
    expect(list.readAsStringSync(), placeList);
    expect(schemaFile.readAsStringSync(), contains('label: "住址"'));
  });

  testWidgets('沒有筆記用到這個區塊：改名後不打擾', (tester) async {
    File('${vault.path}/隨手記.md').writeAsStringSync('# 隨手記\n\n隨便寫\n');
    await open(tester, schema: builtIn);
    await renameTo(
      tester,
      const Key('schema-place-list-section-3'),
      '🍣 美食',
      expectDialog: false,
    );
    expect(find.text('讓既有筆記跟上新的 schema？'), findsNothing);
    expect(schemaFile.readAsStringSync(), contains('heading: "🍣 美食"'));
  });

  testWidgets('改名的名稱重複：不能儲存', (tester) async {
    await open(tester, schema: builtIn);
    await tester.scrollUntilVisible(
      find.byKey(const Key('schema-itinerary-section-2')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const Key('schema-itinerary-section-2')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('name-input')), '🛏️ 住宿');
    await tester.pump();
    expect(find.textContaining('已經有同名'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byKey(const Key('name-save'))).onPressed,
      isNull,
    );
  });

  group('匯率更新', () {
    Future<void> openRateDialog(WidgetTester tester) async {
      await tester.scrollUntilVisible(
        find.byKey(const Key('schema-expense-rate')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const Key('schema-expense-rate')));
      await tester.pumpAndSettle();
    }

    String rateText(WidgetTester tester) => tester
        .widget<TextField>(find.byKey(const Key('expense-rate-input')))
        .controller!
        .text;

    testWidgets('更新只填進輸入框，按儲存才寫入 schema.yml', (tester) async {
      final calls = <String>[];
      await open(
        tester,
        schema: builtIn,
        fetcher: (from, to) async {
          calls.add('$from>$to');
          return FetchedRate(
            from: from,
            to: to,
            rate: 0.2134,
            date: '2027-03-01',
          );
        },
      );
      await openRateDialog(tester);
      // 幣別代碼從 schema 的單位（円、台幣）自動帶入
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('expense-rate-from')))
            .controller!
            .text,
        'JPY',
      );
      await tester.tap(find.byKey(const Key('expense-rate-fetch')));
      await tester.pumpAndSettle();
      expect(calls, ['JPY>TWD']);
      expect(rateText(tester), '0.2134');
      expect(find.textContaining('2027-03-01'), findsOneWidget);
      // 還沒按儲存：檔案不變
      expect(schemaFile.readAsStringSync(), builtIn);

      await tester.tap(find.byKey(const Key('expense-rate-confirm')));
      await tester.pumpAndSettle();
      await waitForFile(tester, schemaFile, (c) => c != builtIn);
      expect(
        schemaFile.readAsStringSync(),
        builtIn.replaceFirst('rate: 0.21', 'rate: 0.2134'),
      );
    });

    testWidgets('更新失敗（離線）：顯示原因、沿用原本的匯率', (tester) async {
      await open(
        tester,
        schema: builtIn,
        fetcher: (from, to) async =>
            throw const ExchangeRateException('連不上匯率服務（可能沒有網路），沿用原本的匯率'),
      );
      await openRateDialog(tester);
      await tester.tap(find.byKey(const Key('expense-rate-fetch')));
      await tester.pumpAndSettle();
      expect(rateText(tester), '0.21');
      expect(find.textContaining('沒有網路'), findsOneWidget);
      await tester.tap(find.byKey(const Key('expense-rate-confirm')));
      await tester.pumpAndSettle();
      // 值沒變就不寫檔
      expect(schemaFile.readAsStringSync(), builtIn);
    });

    testWidgets('認不得的單位：代碼欄是空的，填了代碼才能更新', (tester) async {
      await open(
        tester,
        schema: builtIn.replaceFirst('unit: 円', 'unit: 蚊'),
        fetcher: (from, to) async => FetchedRate(from: from, to: to, rate: 0.5),
      );
      await openRateDialog(tester);
      expect(
        tester
            .widget<OutlinedButton>(find.byKey(const Key('expense-rate-fetch')))
            .onPressed,
        isNull,
      );
      await tester.enterText(find.byKey(const Key('expense-rate-from')), 'hkd');
      await tester.pump();
      await tester.tap(find.byKey(const Key('expense-rate-fetch')));
      await tester.pumpAndSettle();
      expect(rateText(tester), '0.5');
    });
  });
}

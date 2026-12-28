import 'package:vault_trip/l10n/app_localizations.dart';
import 'support/l10n.dart';
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:vault_trip/main.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/services/currency/exchange_rate.dart';
import 'package:vault_trip/states/settings_state.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';
import 'package:vault_trip/views/itinerary/itinerary_list_screen.dart';
import 'package:vault_trip/views/itinerary/wishlist_screen.dart';
import 'package:vault_trip/views/onboarding/new_trip_screen.dart';

import 'regressions/screen_harness.dart';
import 'support/sync_vault.dart';

/// 還沒選資料夾；選了之後就換成 [path]，和真的一樣會讓首頁換畫面
class _Picker extends SettingsNotifier {
  final String path;
  _Picker(this.path);

  @override
  Future<SettingsState> build() async => const SettingsState();

  @override
  Future<bool> selectAndSaveVaultPath() async {
    state = AsyncValue.data(SettingsState(vaultPath: path));
    return true;
  }
}

void main() {
  late Vault vault;
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    vault = Vault.create();
  });

  Future<void> openForm(
    WidgetTester tester, {
    ExchangeRateFetcher? rate,
  }) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...vault.overrides.skip(1),
          settingsProvider.overrideWith(() => _Picker(vault.dir.path)),
          exchangeRateFetcherProvider.overrideWithValue(
            rate ?? (_, _) => throw const ExchangeRateException('沒有網路'),
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: testLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: testLocale,

          builder: legacyMaterialBridge,
          home: const MainPage(),
        ),
      ),
    );
    await settle(tester);
    await tester.tap(find.text('選擇旅途資料夾'));
    await settle(tester, 10);
    expect(find.byType(NewTripScreen), findsOneWidget);
  }

  /// 選 15 到 17 號（顯示的那個月）
  Future<void> pickDates(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('new-trip-dates')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('15').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('17').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
  }

  FilledButton create(WidgetTester tester) =>
      tester.widget(find.byKey(const Key('new-trip-create')));
  String preview(WidgetTester tester) =>
      tester.widget<Text>(find.byKey(const Key('new-trip-preview'))).data!;

  testWidgets('從歡迎畫面選空資料夾：填日期與區域，建好進行程導覽', (tester) async {
    await openForm(tester);
    expect(create(tester).onPressed, isNull);
    expect(preview(tester), '先選日期');
    await pickDates(tester);
    await tester.enterText(find.byKey(const Key('new-trip-regions')), '東京、箱根');
    await tester.pumpAndSettle();
    expect(preview(tester), contains('景點/　景點-東京.md、景點-箱根.md'));
    expect(find.text('會建立 7 個檔案'), findsOneWidget);

    await tester.tap(find.byKey(const Key('new-trip-create')));
    await settle(tester, 20);
    expect(find.byType(NewTripScreen), findsNothing);
    expect(find.byType(ItineraryListScreen), findsOneWidget);
    expect(find.text('還沒有項目'), findsNWidgets(3));
    expect(find.text('旅途建好了，共 7 個檔案'), findsOneWidget);
    expect(vault.read('schema.yml'), contains('folders:'));
    expect(vault.file('景點/景點-箱根.md').existsSync(), isTrue);
  });

  testWidgets('建立到一半失敗：留在表單，可以再試一次', (tester) async {
    await openForm(tester);
    await pickDates(tester);
    vault.storage.failWrite = true;
    await tester.tap(find.byKey(const Key('new-trip-create')));
    await settle(tester, 10);
    expect(find.byKey(const Key('new-trip-error')), findsOneWidget);
    vault.storage.failWrite = false;
    await tester.tap(find.text('再試一次'));
    await settle(tester, 20);
    expect(find.byType(ItineraryListScreen), findsOneWidget);
  });

  testWidgets('看看範例：建立示範內容；返回：什麼都不建立', (tester) async {
    await openForm(tester);
    await tester.tap(find.byKey(const Key('new-trip-sample')));
    await settle(tester, 20);
    expect(vault.file('01_行程/範例行程.md').existsSync(), isTrue);

    vault = Vault.create();
    await tester.pumpWidget(const SizedBox());
    await openForm(tester);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byType(NewTripScreen), findsNothing);
    expect(vault.dir.listSync(), isEmpty);
  });

  testWidgets('換幣別：舊的查詢晚回來不蓋掉新的；相同幣別不問匯率', (tester) async {
    final pending = <String, Completer<FetchedRate>>{};
    await openForm(
      tester,
      rate: (from, to) => (pending[from] = Completer()).future,
    );
    Future<void> choose(String key, String name) async {
      await tester.tap(find.byKey(Key('new-trip-$key')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(name).last);
      await tester.pumpAndSettle();
    }

    String rate() => tester
        .widget<TextField>(find.byKey(const Key('new-trip-rate')))
        .controller!
        .text;
    expect(rate(), '0.21');
    await choose('unit', '韓元');
    expect(rate(), isEmpty);
    await choose('unit', '美金');
    pending['USD']!.complete(
      const FetchedRate(from: 'USD', to: 'TWD', rate: 32.5),
    );
    await tester.pumpAndSettle();
    pending['KRW']!.complete(
      const FetchedRate(from: 'KRW', to: 'TWD', rate: 0.023),
    );
    await tester.pumpAndSettle();
    expect(rate(), '32.5');
    await choose('unit', '台幣');
    expect(find.byKey(const Key('new-trip-rate')), findsNothing);
  });

  testWidgets('填錯：區域、匯率、整趟一份沒有名稱，都不能建立', (tester) async {
    await openForm(tester);
    await pickDates(tester);
    expect(create(tester).onPressed, isNotNull);
    Future<void> enter(String key, String text) async {
      await tester.enterText(find.byKey(Key('new-trip-$key')), text);
      await tester.pumpAndSettle();
    }

    await enter('regions', '東/京');
    expect(create(tester).onPressed, isNull);
    await enter('regions', '');
    await enter('rate', '0');
    expect(create(tester).onPressed, isNull);
    await enter('rate', '');
    expect(create(tester).onPressed, isNotNull);
    await tester.tap(find.byKey(const Key('new-trip-whole')));
    await tester.pumpAndSettle();
    expect(preview(tester), '旅途名稱還沒填');
    await enter('name', '東京冬遊');
    expect(preview(tester), contains('行程-東京冬遊.md'));
    expect(create(tester).onPressed, isNotNull);
  });

  testWidgets('新增待選行程：還沒有資料夾也可以，存好出現在清單', (tester) async {
    vault.write('景點-東京.md', '## 🏨 住宿\n\n### 甲\n- 備註：\n');
    await vault.pump(tester, const WishlistScreen());
    await tester.tap(find.byKey(const Key('wishlist-add')));
    await settle(tester);
    final save = find.byKey(const Key('new-wish-save'));
    expect(tester.widget<TextButton>(save).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('new-wish-name')), '川越一日');
    await tester.enterText(find.byKey(const Key('new-wish-region')), '川越');
    await tester.enterText(find.byKey(const Key('new-wish-point')), '蔵造り');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('new-wish-pick-place')));
    await settle(tester);
    await tester.tap(find.text('甲'));
    await settle(tester);
    expect(find.byKey(const Key('new-wish-point-0')), findsOneWidget);
    // 打了還沒按「加入」的點，儲存時一起算
    await tester.tap(save);
    await settle(tester, 15);
    expect(
      vault.read('待選行程/川越一日.md'),
      '區域：川越\n\n## 路線\n\n- [[景點-東京#甲|甲]]\n- **蔵造り**\n',
    );
    expect(find.byKey(const Key('wishlist-trip-川越一日')), findsOneWidget);
    expect(find.text('2 個點'), findsOneWidget);
  });
}

import 'support/l10n.dart';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:vault_trip/providers/note_sharer_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/services/currency/exchange_rate.dart';
import 'package:vault_trip/services/itinerary/shopping_settlement.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/shopping_list.dart';
import 'package:vault_trip/services/share/note_sharer.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';
import 'package:vault_trip/views/itinerary/shopping_list_screen.dart';
import 'package:vault_trip/views/itinerary/shopping_settlement_screen.dart';

import 'support/fakes.dart';
import 'support/sync_vault.dart';

const _note =
    '# 代購清單\r\n\r\n## 🛍️ 購物/代購事項\r\n\r\n'
    '- [x] 退熱貼\r\n'
    '  - 委託：小明\r\n'
    '  - 數量：2\r\n'
    '  - 實付：¥1,000\r\n'
    '- [x] 抹茶巧克力\r\n'
    '  - 委託：小明\r\n'
    '  - 實付：¥980\r\n'
    '- [x] 藥膏\r\n'
    '  - 委託：小明\r\n'
    '- [x] 餅乾\r\n'
    '  - 委託：小明\r\n'
    '  - 實付：¥500\r\n'
    '  - 已收款：是\r\n'
    '- [ ] 護手霜\r\n'
    '  - 委託：小明\r\n'
    '- [x] 東京香蕉\r\n'
    '  - 委託：媽媽\r\n'
    '  - 實付：¥1,380\r\n'
    '- [x] 自己的筆\r\n'
    '  - 實付：¥300\r\n';

class _FakeSharer implements NoteSharer {
  final texts = <String>[];

  @override
  Future<bool> shareText(String markdown, {required String title}) async {
    texts.add(markdown);
    return true;
  }

  @override
  Future<bool> shareFile(String markdown, {required String fileName}) =>
      throw UnimplementedError();

  @override
  Future<bool> shareBytes(
    Uint8List bytes, {
    required String fileName,
    required String mimeType,
  }) => throw UnimplementedError();
}

ShoppingSettlement _of({
  double? rate = 0.21,
  SettlementFees fees = const SettlementFees(),
}) => ShoppingSettlement(
  client: '小明',
  items: [
    for (final i in shoppingItemsOf(
      DayBody.parse(
        '- [x] 退熱貼\n  - 數量：2\n  - 實付：¥1,000\n'
        '- [x] 抹茶巧克力\n  - 實付：¥980\n',
      ),
    ))
      i,
  ],
  rate: rate,
  unit: '円',
  rateUnit: '台幣',
  fees: fees,
);

void main() {
  group('settlementText', () {
    test('百分比與固定手續費一起算', () {
      expect(
        settlementText(_of(fees: const SettlementFees(percent: 5, fixed: 50))),
        '小明的代購\n'
        '・退熱貼 ×2　2,000 円\n'
        '・抹茶巧克力　980 円\n'
        '合計 2,980 円\n'
        '匯率 0.21 → 626 台幣\n'
        '手續費 5% → 31 台幣\n'
        '手續費 50 台幣\n'
        '應付 707 台幣',
      );
    });

    test('沒有手續費就不列', () {
      final text = settlementText(_of());
      expect(text, isNot(contains('手續費')));
      expect(text, endsWith('匯率 0.21 → 626 台幣\n應付 626 台幣'));
    });

    test('不列手續費：匯率也不給，應付照樣含手續費', () {
      final text = settlementText(
        _of(fees: const SettlementFees(percent: 5, fixed: 50, itemized: false)),
      );
      expect(text, endsWith('合計 2,980 円\n應付 707 台幣'));
      expect(text, isNot(contains('匯率')));
      expect(text, isNot(contains('手續費')));
    });

    test('不換算：用原幣，匯率行不出現', () {
      final text = settlementText(
        _of(rate: null, fees: const SettlementFees(percent: 1.5)),
      );
      expect(text, endsWith('合計 2,980 円\n手續費 1.5% → 45 円\n應付 3,025 円'));
    });

    test('匯率的小數位都保留', () {
      expect(settlementText(_of(rate: 0.20835)), contains('匯率 0.20835 → 621'));
    });
  });

  test('手續費的存檔：看不懂的值用預設', () {
    const fees = SettlementFees(percent: 1.5, fixed: 50, itemized: false);
    expect(SettlementFees.fromJson({...fees.toJson()}), fees);
    expect(
      SettlementFees.fromJson({'percent': -1, 'fixed': 'x'}),
      const SettlementFees(),
    );
  });

  group('畫面', () {
    late Directory vault;
    late File file;
    late _FakeSharer sharer;

    setUp(() async {
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
      vault = await Directory.systemTemp.createTemp('vault_trip_settle');
      addTearDown(() => vault.delete(recursive: true));
      file = File('${vault.path}/代購清單.md')..writeAsStringSync(_note);
      sharer = _FakeSharer();
    });

    Future<void> open(WidgetTester tester, {ExchangeRateFetcher? rate}) async {
      tester.view.physicalSize = const Size(420, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            syncVaultOverride,
            settingsProvider.overrideWith(() => FakeSettings(vault.path)),
            builtInSchemaSourceProvider.overrideWith(
              (ref) async => builtInSchemaSource,
            ),
            noteSharerProvider.overrideWithValue(sharer),
            if (rate != null)
              exchangeRateFetcherProvider.overrideWithValue(rate),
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
    }

    Future<void> openSettle(
      WidgetTester tester, {
      ExchangeRateFetcher? rate,
    }) async {
      await open(tester, rate: rate);
      await tester.tap(find.byKey(const Key('shopping-settle-小明')));
      await settle(tester);
      await tester.pumpAndSettle();
      expect(find.byType(ShoppingSettlementScreen), findsOneWidget);
    }

    String shown(WidgetTester tester) =>
        tester.widget<Text>(find.byKey(const Key('settle-text'))).data!;

    testWidgets('只有依委託人分組、有已買的人才有「結算」', (tester) async {
      await open(tester);
      expect(find.byKey(const Key('shopping-settle-小明')), findsOneWidget);
      expect(find.byKey(const Key('shopping-settle-媽媽')), findsOneWidget);
      expect(find.byKey(const Key('shopping-settle-自己')), findsNothing);
      await tester.tap(find.text('地點'));
      await tester.pumpAndSettle();
      expect(find.text('結算'), findsNothing);
    });

    testWidgets('預設勾選有實付、未收款的；沒填實付與沒買的有提示', (tester) async {
      await openSettle(tester);
      expect(
        shown(tester),
        '小明的代購\n・退熱貼 ×2　2,000 円\n・抹茶巧克力　980 円\n'
        '合計 2,980 円\n匯率 0.21 → 626 台幣\n應付 626 台幣',
      );
      expect(find.text('沒填實付，不算進金額。點一下補上'), findsOneWidget);
      expect(find.byKey(const Key('settle-not-bought')), findsOneWidget);

      // 已收款的可以自己勾
      await tester.tap(find.byKey(const Key('settle-item-3')));
      await tester.pumpAndSettle();
      expect(shown(tester), contains('・餅乾　500 円\n合計 3,480 円'));
    });

    testWidgets('手續費：分享的就是預覽，下次帶入', (tester) async {
      await openSettle(tester);
      await tester.enterText(find.byKey(const Key('settle-percent')), '5');
      await tester.enterText(find.byKey(const Key('settle-fixed')), '50');
      await tester.pumpAndSettle();
      expect(shown(tester), endsWith('應付 707 台幣'));
      await tester.tap(find.byKey(const Key('settle-share')));
      await tester.pumpAndSettle();
      expect(sharer.texts, [shown(tester)]);
      expect(file.readAsStringSync(), _note, reason: '分享不改筆記');

      await openSettle(tester);
      expect(shown(tester), endsWith('應付 707 台幣'));
    });

    testWidgets('不是數字、匯率 0：不能分享；匯率空白是不換算', (tester) async {
      await openSettle(tester);
      FilledButton share() =>
          tester.widget(find.byKey(const Key('settle-share')));
      for (final bad in ['0', '-1', 'abc']) {
        await tester.enterText(find.byKey(const Key('settle-rate')), bad);
        await tester.pumpAndSettle();
        expect(share().onPressed, isNull, reason: bad);
      }
      await tester.enterText(find.byKey(const Key('settle-rate')), '');
      await tester.enterText(find.byKey(const Key('settle-percent')), 'x');
      await tester.pumpAndSettle();
      expect(share().onPressed, isNull);
      await tester.enterText(find.byKey(const Key('settle-percent')), '');
      await tester.pumpAndSettle();
      expect(share().onPressed, isNotNull);
      expect(shown(tester), endsWith('合計 2,980 円\n應付 2,980 円'));
    });

    testWidgets('抓最新匯率：只填進畫面；失敗沿用原本的', (tester) async {
      var fail = false;
      await openSettle(
        tester,
        rate: (from, to) async {
          if (fail) throw const ExchangeRateException('沒有網路');
          expect((from, to), ('JPY', 'TWD'));
          return FetchedRate(from: from, to: to, rate: 0.2, date: '2027-03-01');
        },
      );
      await tester.tap(find.byKey(const Key('settle-rate-fetch')));
      await tester.pumpAndSettle();
      expect(shown(tester), contains('匯率 0.2 → 596 台幣'));
      expect(File('${vault.path}/schema.yml').existsSync(), isFalse);
      fail = true;
      await tester.tap(find.byKey(const Key('settle-rate-fetch')));
      await tester.pumpAndSettle();
      expect(find.text('沒有網路'), findsOneWidget);
      expect(shown(tester), contains('匯率 0.2 → 596 台幣'));
    });

    testWidgets('補上實付：回來就算進去，原本取消的勾選不變', (tester) async {
      await openSettle(tester);
      await tester.tap(find.byKey(const Key('settle-item-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settle-item-2')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('shopping-paid')), '700');
      await tester.ensureVisible(find.byKey(const Key('shopping-save')));
      await tester.tap(find.byKey(const Key('shopping-save')));
      await tester.pumpAndSettle();
      await settle(tester);
      expect(shown(tester), contains('・退熱貼 ×2　2,000 円\n・藥膏　700 円\n合計 2,700 円'));
    });

    testWidgets('標為已收款：同一個檔案的多項一次寫入，只加那幾行', (tester) async {
      await openSettle(tester);
      await tester.tap(find.byKey(const Key('settle-received')));
      await tester.pumpAndSettle();
      expect(file.readAsStringSync(), _note, reason: '確認前不寫');
      await tester.tap(find.byKey(const Key('settle-received-confirm')));
      await tester.pumpAndSettle();
      await settle(tester);
      await tester.pumpAndSettle();
      expect(
        file.readAsStringSync(),
        _note
            .replaceFirst('  - 實付：¥1,000\r\n', '  - 實付：¥1,000\r\n  - 已收款：是\r\n')
            .replaceFirst('  - 實付：¥980\r\n', '  - 實付：¥980\r\n  - 已收款：是\r\n'),
      );
      expect(find.byType(ShoppingSettlementScreen), findsNothing);
    });

    testWidgets('畫面開著時檔案被改過：不寫入，留在結算畫面', (tester) async {
      await openSettle(tester);
      final changed = _note.replaceFirst('- [x] 抹茶巧克力', '- [x] 抹茶餅乾');
      file.writeAsStringSync(changed);
      await tester.tap(find.byKey(const Key('settle-received')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settle-received-confirm')));
      await tester.pumpAndSettle();
      await settle(tester);
      await tester.pumpAndSettle();
      expect(file.readAsStringSync(), changed);
      expect(find.byType(ShoppingSettlementScreen), findsOneWidget);
    });
  });
}

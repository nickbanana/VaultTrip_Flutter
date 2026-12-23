import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/services/itinerary/expenses.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';
import 'package:vault_trip/services/schema/schema_text_editor.dart';
import 'package:vault_trip/services/schema/schema_text_patcher.dart';
import 'package:vault_trip/states/settings_state.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';
import 'package:vault_trip/views/itinerary/day_screen.dart';
import 'package:vault_trip/views/itinerary/itinerary_detail_screen.dart';

class _FakeSettings extends SettingsNotifier {
  final String vaultPath;
  _FakeSettings(this.vaultPath);

  @override
  Future<SettingsState> build() async =>
      SettingsState(vaultPath: vaultPath, isLoading: false);
}

const _day =
    '- 15:30-17:30 [[景點-東京#淺草寺]]\n'
    '  - 雷門拍照\n'
    '  - 花費：500 御守\n'
    '  - 花費：¥300 抽籤\n'
    '  - 花費：1,200\n'
    '- 18:30 晚餐\n'
    '  - 花費：1380円 拉麵\n'
    '- 花費：3,200 伴手禮\n'
    '- 花費：很貴\n'
    '- 買花費：100 不算\n';

const _trip =
    '# 行程\n\n## 📋 行程概要\n\n### 📆 2025/10/18（六）\n'
    '- 09:00-10:00 早餐\n  - 花費：400 咖啡\n\n'
    '### 📆 2025/10/19（日）\n- 14:00 咖啡\n';

void main() {
  const schema = ExpenseSchema.defaults;
  final schemaSource = File(
    'assets/schemas/trip_schema_v1.yml',
  ).readAsStringSync();

  group('花費行解析', () {
    test('金額可有千分位、¥、單位；後面的文字是品項', () {
      expect(parseExpenseText('花費：1,380 午餐', schema), (
        amount: 1380.0,
        label: '午餐',
        category: null,
      ));
      expect(parseExpenseText('花費:¥300 抽籤', schema), (
        amount: 300.0,
        label: '抽籤',
        category: null,
      ));
      expect(parseExpenseText('花費：1380円 拉麵', schema), (
        amount: 1380.0,
        label: '拉麵',
        category: null,
      ));
      expect(parseExpenseText('花費：12.5', schema), (
        amount: 12.5,
        label: '',
        category: null,
      ));
    });

    test('不是花費行：沒有金額、關鍵字不在開頭、金額後面黏著文字', () {
      expect(parseExpenseText('花費：很貴', schema), isNull);
      expect(parseExpenseText('買花費：100', schema), isNull);
      expect(parseExpenseText('花費：100午餐', schema), isNull);
      expect(parseExpenseText('花費 100', schema), isNull);
    });

    test('自訂關鍵字與單位', () {
      const custom = ExpenseSchema(keyword: '支出', unit: 'USD');
      expect(parseExpenseText('支出：25 USD 咖啡', custom), (
        amount: 25.0,
        label: '咖啡',
        category: null,
      ));
      expect(parseExpenseText('花費：25', custom), isNull);
    });

    test('分類：品項最後的 #標籤；沒有品項也行；中間的 # 不算', () {
      expect(parseExpenseText('花費：1380 拉麵 #餐飲', schema), (
        amount: 1380.0,
        label: '拉麵',
        category: '餐飲',
      ));
      expect(parseExpenseText('花費：300 #交通', schema), (
        amount: 300.0,
        label: '',
        category: '交通',
      ));
      expect(parseExpenseText('花費：100 #3 號出口 買水', schema), (
        amount: 100.0,
        label: '#3 號出口 買水',
        category: null,
      ));
      expect(parseExpenseText('花費：100 C#', schema), (
        amount: 100.0,
        label: 'C#',
        category: null,
      ));
    });

    test('寫入分類：接在品項後面', () {
      expect(
        expenseLineText(schema, 1380, '午餐', category: '餐飲'),
        '花費：1380 午餐 #餐飲',
      );
      expect(expenseLineText(schema, 300, '', category: '交通'), '花費：300 #交通');
      expect(expenseLineText(schema, 300, '', category: ' '), '花費：300');
      expect(
        parseExpenseText(
          expenseLineText(schema, 99, '兩 行', category: '其 他'),
          schema,
        ),
        (amount: 99.0, label: '兩 行', category: '其他'),
      );
    });

    test('依分類加總：照 schema 順序、清單外的在後面、未分類最後', () {
      final body = DayBody.parse(
        '- 10:00 景點\n'
        '  - 花費：100 a #購物\n'
        '  - 花費：200 b #餐飲\n'
        '  - 花費：50 c\n'
        '- 花費：700 d #按摩\n'
        '- 花費：30 e #餐飲\n',
      );
      final day = expensesOfBody(body, schema);
      final totals = categoryTotals([day], schema);
      expect(totals.map((t) => (t.name, t.amount, t.count)), [
        ('餐飲', 230.0, 2),
        ('購物', 100.0, 1),
        ('按摩', 700.0, 1),
        ('未分類', 50.0, 1),
      ]);
      expect(totals.last.isUncategorized, isTrue);
      expect(categoryTotals(const [], schema), isEmpty);
    });

    test('schema 的 categories：預設清單、可改、可清空、不可重複或含空白', () {
      expect(
        ExpenseSchema.defaults.categories,
        ExpenseSchema.defaultCategories,
      );
      String withCategories(String line) => schemaSource.replaceFirst(
        RegExp(r'      categories: \[[^\]]*\]\n'),
        line,
      );
      expect(
        SchemaLoader()
            .parse(withCategories('      categories: [吃, 玩]\n'))
            .dayItem
            .expenses
            .categories,
        ['吃', '玩'],
      );
      expect(
        SchemaLoader()
            .parse(withCategories('      categories: []\n'))
            .dayItem
            .expenses
            .categories,
        isEmpty,
      );
      expect(
        SchemaLoader().parse(withCategories('')).dayItem.expenses.categories,
        ExpenseSchema.defaultCategories,
      );
      expect(
        () =>
            SchemaLoader().parse(withCategories('      categories: [吃, 吃]\n')),
        throwsFormatException,
      );
      expect(
        () => SchemaLoader().parse(withCategories('      categories: [a b]\n')),
        throwsFormatException,
      );
    });

    test('寫入：整數不帶小數、不加千分位、品項選填', () {
      expect(expenseLineText(schema, 1380, '午餐'), '花費：1380 午餐');
      expect(expenseLineText(schema, 12.5, ''), '花費：12.5');
      expect(expenseLineText(schema, 100, '兩\n行'), '花費：100 兩 行');
    });
  });

  group('單日花費', () {
    final expenses = expensesOfBody(DayBody.parse(_day), schema);

    test('依項目分組，最上層的花費行合成「其他」', () {
      expect(expenses.groups.map((g) => g.title), ['淺草寺', '晚餐', null]);
      expect(expenses.groups.map((g) => g.subtotal), [2000, 1380, 3200]);
      expect(expenses.groups.first.entries.map((e) => e.label), [
        '御守',
        '抽籤',
        '',
      ]);
      expect(expenses.total, 6580);
      expect(expenses.count, 5);
    });

    test('備案底下與沒有採用的方案裡的花費不計入', () {
      const text =
          '- 搭車\n'
          '  - 花費：100 主項目\n'
          '  - 備案 另一班\n'
          '    - 花費：999 備案\n'
          '- Plan A：看展\n'
          '  - 花費：500 門票\n'
          '- Plan B：逛街\n'
          '  - 花費：700 買東西\n';
      var result = expensesOfBody(DayBody.parse(text), schema);
      expect(result.total, 100);
      final body = DayBody.parse(text);
      final adopted = body.adoptPlan(body.plansOf()!.plans.first.index);
      result = expensesOfBody(adopted, schema);
      expect(result.total, 600);
    });

    test('沒有花費就是空的', () {
      expect(expensesOfBody(DayBody.parse('- 午餐\n'), schema).isEmpty, isTrue);
    });

    test('顯示：金額與換算（四捨五入）；沒有匯率就不換算', () {
      expect(formatMoney(schema, 1380), '1,380 円');
      expect(formatConverted(schema, 6580), '約 1,382 台幣');
      expect(formatConverted(const ExpenseSchema(rate: null), 6580), isNull);
    });
  });

  group('整趟花費', () {
    test('每天加總，沒有花費的天不列出', () {
      final loader = SchemaLoader().parse(schemaSource);
      final note =
          SchemaParser(loader).parse(filePath: 'trip.md', content: _trip)
              as ItineraryNote;
      final days = tripExpenses([note], loader);
      expect(days, hasLength(1));
      expect(days.single.expenses.total, 400);
      expect(days.single.date, DateTime(2025, 10, 18));
    });
  });

  group('schema', () {
    test('沒寫 expenses 就用預設', () {
      final loaded = SchemaLoader().parse(
        schemaSource.replaceFirst(
          RegExp(
            r'    expenses:[\s\S]*?rate: 0\.21\n(?: *categories:[^\n]*\n)?',
          ),
          '',
        ),
      );
      expect(loaded.dayItem.expenses, ExpenseSchema.defaults);
    });

    test('內建 schema 讀得到匯率；刪掉 rate_to 就不換算', () {
      final loaded = SchemaLoader().parse(schemaSource);
      expect(loaded.dayItem.expenses.rate, 0.21);
      expect(loaded.dayItem.expenses.rateUnit, '台幣');
      final none = SchemaLoader().parse(
        schemaSource.replaceFirst(
          RegExp(r'      rate_to:\n        unit: 台幣\n        rate: 0\.21\n'),
          '',
        ),
      );
      expect(none.dayItem.expenses.rate, isNull);
    });

    test('匯率必須是大於 0 的數字、關鍵字不可有冒號', () {
      expect(
        () => SchemaLoader().parse(
          schemaSource.replaceFirst('rate: 0.21', 'rate: 0'),
        ),
        throwsFormatException,
      );
      expect(
        () => SchemaLoader().parse(
          schemaSource.replaceFirst('keyword: 花費', 'keyword: 花費：'),
        ),
        throwsFormatException,
      );
    });

    test('setExpenseRate 只改匯率那一行；沒有區塊時補上', () {
      final changed = setExpenseRate(schemaSource, 0.22);
      expect(changed, schemaSource.replaceFirst('rate: 0.21', 'rate: 0.22'));
      final bare = schemaSource.replaceFirst(
        RegExp(r'    expenses:[\s\S]*?rate: 0\.21\n(?: *categories:[^\n]*\n)?'),
        '',
      );
      final added = SchemaLoader().parse(setExpenseRate(bare, 0.25));
      expect(added.dayItem.expenses.rate, 0.25);
      expect(
        () => setExpenseRate(schemaSource, 0),
        throwsA(isA<SchemaPatchException>()),
      );
    });
  });

  group('畫面', () {
    late Directory vault;
    late File trip;

    setUp(() async {
      vault = await Directory.systemTemp.createTemp('vault_trip_expenses');
      addTearDown(() => vault.delete(recursive: true));
      trip = File('${vault.path}/trip.md')..writeAsStringSync(_trip);
    });

    Future<void> settle(WidgetTester tester, [int times = 40]) async {
      for (var i = 0; i < times; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.pump(const Duration(milliseconds: 400));
    }

    ItineraryNote noteOf() =>
        SchemaParser(
              SchemaLoader().parse(schemaSource),
            ).parse(filePath: 'trip.md', content: trip.readAsStringSync())
            as ItineraryNote;

    Future<void> pump(WidgetTester tester, Widget home) async {
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final overrides = <Override>[
        settingsProvider.overrideWith(() => _FakeSettings(vault.path)),
        builtInSchemaSourceProvider.overrideWith((ref) async => schemaSource),
      ];
      await tester.pumpWidget(
        ProviderScope(
          overrides: overrides,
          child: MaterialApp(builder: legacyMaterialBridge, home: home),
        ),
      );
      await settle(tester);
    }

    testWidgets('單日頁顯示當天的花費、合計與換算', (tester) async {
      await pump(
        tester,
        DayScreen(note: noteOf(), section: '📋 行程概要', index: 0),
      );
      expect(find.byKey(const Key('day-expense-box')), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('day-expense-total'))).data,
        '400 円',
      );
      expect(
        tester
            .widget<Text>(find.byKey(const Key('day-expense-converted')))
            .data,
        '約 84 台幣',
      );
      // 沒有花費的一天只有「記一筆」
      await tester.tap(find.byKey(const Key('day-next')));
      await settle(tester);
      expect(find.byKey(const Key('day-expense-box')), findsNothing);
      expect(find.byKey(const Key('day-expense-add')), findsOneWidget);
    });

    testWidgets('記一筆：寫成當天最上層的花費行', (tester) async {
      await pump(
        tester,
        DayScreen(note: noteOf(), section: '📋 行程概要', index: 1),
      );
      await tester.tap(find.byKey(const Key('day-expense-add')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('expense-amount')), '1,200');
      await tester.enterText(find.byKey(const Key('expense-label')), '伴手禮');
      await tester.pump();
      await tester.tap(find.byKey(const Key('expense-confirm')));
      for (var i = 0; i < 500; i++) {
        if (trip.readAsStringSync().contains('花費：1200 伴手禮')) break;
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(trip.readAsStringSync(), contains('- 14:00 咖啡\n- 花費：1200 伴手禮'));
    });

    testWidgets('記一筆：點分類會寫成品項後面的 #分類', (tester) async {
      await pump(
        tester,
        DayScreen(note: noteOf(), section: '📋 行程概要', index: 1),
      );
      await tester.tap(find.byKey(const Key('day-expense-add')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('expense-amount')), '800');
      await tester.enterText(find.byKey(const Key('expense-label')), '地鐵');
      await tester.tap(find.byKey(const Key('expense-category-交通')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('expense-confirm')));
      for (var i = 0; i < 500; i++) {
        if (trip.readAsStringSync().contains('花費：800 地鐵 #交通')) break;
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(trip.readAsStringSync(), contains('- 花費：800 地鐵 #交通'));
    });

    testWidgets('行程頁的花費卡片依分類列出金額與比例', (tester) async {
      trip.writeAsStringSync(
        _trip.replaceFirst('花費：400', '花費：300 #餐飲\n  - 花費：100 #交通\n  - 花費：0'),
      );
      await pump(tester, ItineraryDetailScreen(note: noteOf()));
      await tester.tap(find.byKey(const Key('trip-expense-card')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('trip-expense-categories')), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('category-total-餐飲'))).data,
        '300 円（75%）',
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('category-total-交通'))).data,
        '100 円（25%）',
      );
    });

    testWidgets('行程頁最上面是整趟合計，展開看每天', (tester) async {
      await pump(tester, ItineraryDetailScreen(note: noteOf()));
      expect(find.byKey(const Key('trip-expense-card')), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('trip-expense-total'))).data,
        '400 円（約 84 台幣）',
      );
    });
  });
}

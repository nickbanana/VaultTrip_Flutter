import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';
import 'package:vault_trip/views/itinerary/shopping_list_screen.dart';
import 'package:vault_trip/widgets/itinerary/day_shopping_box.dart';
import 'package:vault_trip/widgets/location/place_shopping_box.dart';

import 'support/fakes.dart';
import 'support/l10n.dart';
import 'support/sync_vault.dart';

const _list =
    '# 代購清單\n\n## 🛍️ 購物/代購事項\n\n'
    '- [ ] 退熱貼\n'
    '  - 委託：小明\n'
    '  - 地點：[[景點-東京#淺草寺]]\n'
    '  - 圖片：![[附件/代購/a.png]]\n'
    '  - 圖片：![[附件/代購/b.png]]\n'
    '- [ ] 護手霜\n'
    '- [ ] 眼藥水\n'
    '  - 圖片：![[還沒同步.jpg]]\n';

void main() {
  late Directory vault;
  late File list;

  setUp(() {
    vault = Directory.systemTemp.createTempSync('vault_trip_shop_images');
    addTearDown(() => vault.deleteSync(recursive: true));
    list = File('${vault.path}/代購清單.md')..writeAsStringSync(_list);
    File('docs/sample-trip/景點-東京.md').copySync('${vault.path}/景點-東京.md');
    Directory('${vault.path}/附件/代購').createSync(recursive: true);
    for (final name in ['a', 'b']) {
      File(
        '${vault.path}/附件/代購/$name.png',
      ).writeAsBytesSync(img.encodePng(img.Image(width: 1, height: 1)));
    }
  });

  Future<void> open(
    WidgetTester tester, {
    Widget home = const ShoppingListScreen(),
    Size size = const Size(900, 2400),
    double textScale = 1,
    List<Override> overrides = const [],
  }) async {
    tester.view.physicalSize = size;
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
          ...overrides,
        ],
        child: MaterialApp(
          localizationsDelegates: testLocalizationsDelegates,
          supportedLocales: const [Locale('zh', 'TW')],
          locale: testLocale,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: legacyMaterialBridge(context, child),
          ),
          home: home,
        ),
      ),
    );
    await settle(tester);
  }

  final viewer = find.byType(PageView);
  final nameField = find.byKey(const Key('shopping-name'));

  /// 清單裡 [name] 那一列
  Finder row(String name) =>
      find.ancestor(of: find.text(name), matching: find.byType(ListTile));
  Finder thumbIn(Finder row) => find.descendant(
    of: row,
    matching: find.byWidgetPredicate(
      (w) => '${w.key}'.contains('shopping-thumb-'),
    ),
  );

  group('顯示', () {
    testWidgets('有圖的列有縮圖與張數，沒圖的列沒有', (tester) async {
      await open(tester);
      expect(thumbIn(row('退熱貼')), findsOneWidget);
      expect(
        find.descendant(of: thumbIn(row('退熱貼')), matching: find.text('2')),
        findsOneWidget,
      );
      expect(thumbIn(row('護手霜')), findsNothing);
    });

    testWidgets('點縮圖開全螢幕；點品名開編輯面板', (tester) async {
      await open(tester);
      await tester.tap(thumbIn(row('退熱貼')));
      await settle(tester);
      expect(viewer, findsOneWidget);
      expect(find.text('1／2'), findsOneWidget);
      expect(nameField, findsNothing);
      await tester.pageBack();
      await settle(tester);
      await tester.tap(find.text('退熱貼'));
      await settle(tester);
      expect(nameField, findsOneWidget);
    });

    testWidgets('找不到圖片檔：顯示破圖圖示，勾選照常', (tester) async {
      await open(tester);
      expect(
        find.descendant(
          of: row('眼藥水'),
          matching: find.byKey(const Key('image-broken')),
        ),
        findsOneWidget,
      );
      await tester.tap(
        find.descendant(of: row('眼藥水'), matching: find.byType(Checkbox)),
      );
      await settle(tester);
      expect(
        list.readAsStringSync(),
        _list.replaceFirst('- [ ] 眼藥水', '- [x] 眼藥水'),
      );
    });

    testWidgets('窄手機加大字級：有圖又有三顆按鈕，品名仍讀得到', (tester) async {
      list.writeAsStringSync(
        '# 代購清單\n\n## 🛍️ 購物/代購事項\n\n'
        '- [x] 小林製藥退熱貼兒童用\n'
        '  - 委託：小明\n'
        '  - 單項實付：¥1,000\n'
        '  - 地點：[[景點-東京#淺草寺]]\n'
        '  - 網址：https://example.com/a\n'
        '  - 圖片：![[附件/代購/a.png]]\n',
      );
      await open(tester, size: const Size(360, 800), textScale: 1.3);
      expect(tester.takeException(), isNull);
      final item = row('小林製藥退熱貼兒童用');
      await tester.ensureVisible(item);
      // 品名實際能用的寬度
      expect(
        tester
            .renderObject<RenderBox>(find.text('小林製藥退熱貼兒童用'))
            .constraints
            .maxWidth,
        greaterThanOrEqualTo(120),
      );
      for (final key in ['received', 'place', 'link']) {
        final button = find.descendant(
          of: item,
          matching: find.byWidgetPredicate(
            (w) => '${w.key}'.contains('shopping-$key-'),
          ),
        );
        expect(button.hitTestable(), findsOneWidget, reason: key);
      }
    });

    for (final (name, box) in [
      ('單日頁', DayShoppingBox(body: DayBody.parse('- [[景點-東京#淺草寺]]\n'))),
      ('景點詳情', const PlaceShoppingBox(filePath: '景點-東京.md', placeName: '淺草寺')),
    ]) {
      testWidgets('$name的代購卡片：點縮圖開全螢幕，不進代購清單', (tester) async {
        await open(tester, home: Scaffold(body: box));
        await tester.tap(find.byKey(const Key('shopping-line-thumb-退熱貼')));
        await settle(tester);
        expect(viewer, findsOneWidget);
        expect(find.byType(ShoppingListScreen), findsNothing);
      });
    }
  });
}

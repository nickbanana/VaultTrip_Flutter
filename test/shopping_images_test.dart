import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/providers/image_picking_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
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

/// 圖片寫不進去
class _NoImageWrite extends SyncVaultStorage {
  const _NoImageWrite(super.rootPath);

  @override
  Future<bool> createBytesIfMissing(String path, Uint8List bytes) async =>
      throw const FileSystemException('空間不足');
}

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
    Override? storage,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storage ?? syncVaultOverride,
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

  group('編輯面板', () {
    const gallery = Key('shopping-images-gallery');
    const save = Key('shopping-save');

    /// 選到的第 n 張內容是 [n]，處理後前面多一個 0xFF
    List<Override> picking(
      int count, {
      Future<Uint8List> Function(Uint8List)? process,
    }) => [
      imagePickingProvider.overrideWithValue(
        ({required bool camera}) async => [
          for (var n = 0; n < count; n++)
            XFile.fromData(Uint8List.fromList([n]), name: '$n.jpg'),
        ],
      ),
      imageProcessingProvider.overrideWithValue(
        process ?? (b) async => Uint8List.fromList([0xFF, ...b]),
      ),
    ];

    Future<void> tapKey(WidgetTester tester, Key key) async {
      await tester.ensureVisible(find.byKey(key));
      await tester.tap(find.byKey(key));
      await settle(tester);
    }

    Future<void> edit(WidgetTester tester, String name) async {
      await tester.tap(find.text(name));
      await settle(tester);
    }

    /// 測試開始後才出現的圖片檔
    List<File> savedImages() => [
      for (final f in Directory('${vault.path}/附件/代購').listSync())
        if (f is File && f.path.endsWith('.jpg')) f,
    ]..sort((a, b) => a.path.length.compareTo(b.path.length));

    testWidgets('加兩張再儲存：存檔並各寫一行，其他行不變', (tester) async {
      await open(tester, overrides: picking(2));
      await edit(tester, '護手霜');
      await tapKey(tester, gallery);
      await tapKey(tester, save);
      final files = savedImages();
      expect(
        [for (final f in files) f.readAsBytesSync()],
        [
          [0xFF, 0],
          [0xFF, 1],
        ],
      );
      final names = [for (final f in files) f.uri.pathSegments.last];
      expect(names.first, startsWith('護手霜-'));
      expect(
        list.readAsStringSync(),
        _list.replaceFirst(
          '- [ ] 護手霜\n',
          '- [ ] 護手霜\n'
              '  - 圖片：![[附件/代購/${names[0]}]]\n'
              '  - 圖片：![[附件/代購/${names[1]}]]\n',
        ),
      );
    });

    testWidgets('拍照走相機', (tester) async {
      final calls = <bool>[];
      await open(
        tester,
        overrides: [
          imagePickingProvider.overrideWithValue(({
            required bool camera,
          }) async {
            calls.add(camera);
            return [];
          }),
        ],
      );
      await edit(tester, '護手霜');
      await tapKey(tester, const Key('shopping-images-camera'));
      await tapKey(tester, gallery);
      expect(calls, [true, false]);
    });

    testWidgets('還沒有代購筆記時新增品項加圖：筆記與圖片都建立', (tester) async {
      list.deleteSync();
      await open(tester, overrides: picking(1));
      await tapKey(tester, const Key('shopping-add'));
      await tester.enterText(nameField, '藥膏');
      await tapKey(tester, gallery);
      await tapKey(tester, save);
      final name = savedImages().single.uri.pathSegments.last;
      expect(
        list.readAsStringSync(),
        endsWith('- [ ] 藥膏\n  - 圖片：![[附件/代購/$name]]\n'),
      );
    });

    testWidgets('「圖片」標題和預計購買日一樣大，不貼著縮圖', (tester) async {
      await open(tester);
      await edit(tester, '退熱貼');

      double sizeOf(Finder text) => tester
          .widget<RichText>(
            find.descendant(of: text, matching: find.byType(RichText)),
          )
          .text
          .style!
          .fontSize!;
      final title = find.text('圖片');
      expect(sizeOf(title), sizeOf(find.text('預計購買日')));
      final gap =
          tester.getTopLeft(find.byKey(const Key('shopping-image-0'))).dy -
          tester.getBottomLeft(title).dy;
      expect(gap, greaterThanOrEqualTo(8));
    });

    testWidgets('移除舊圖：拿掉那一行，檔案留著', (tester) async {
      await open(tester);
      await edit(tester, '退熱貼');
      await tapKey(tester, const Key('shopping-image-remove-0'));
      await tapKey(tester, save);
      expect(
        list.readAsStringSync(),
        _list.replaceFirst('  - 圖片：![[附件/代購/a.png]]\n', ''),
      );
      expect(File('${vault.path}/附件/代購/a.png').existsSync(), isTrue);
    });

    testWidgets('取消：什麼都不寫', (tester) async {
      await open(tester, overrides: picking(1));
      await edit(tester, '護手霜');
      await tapKey(tester, gallery);
      expect(find.byKey(const Key('shopping-image-0')), findsOneWidget);
      await tester.ensureVisible(find.text('取消'));
      await tester.tap(find.text('取消'));
      await settle(tester);
      expect(savedImages(), isEmpty);
      expect(list.readAsStringSync(), _list);
    });

    testWidgets('圖片寫不進去：筆記不變，並提示', (tester) async {
      await open(
        tester,
        overrides: picking(1),
        storage: vaultStorageProvider.overrideWith(
          (ref) async => _NoImageWrite(vault.path),
        ),
      );
      await edit(tester, '護手霜');
      await tapKey(tester, gallery);
      await tapKey(tester, save);
      expect(find.textContaining('圖片沒有存成功，代購項目沒有變更'), findsOneWidget);
      expect(list.readAsStringSync(), _list);
    });

    testWidgets('三張裡有一張讀不出來：其他兩張照樣加入，並提示', (tester) async {
      await open(
        tester,
        overrides: picking(
          3,
          process: (b) async => b.single == 1 ? throw Exception('壞檔') : b,
        ),
      );
      await edit(tester, '護手霜');
      await tapKey(tester, gallery);
      expect(find.byKey(const Key('shopping-image-1')), findsOneWidget);
      expect(find.byKey(const Key('shopping-image-2')), findsNothing);
      expect(find.text('1 張圖片讀不出來，沒有加入'), findsOneWidget);
    });

    testWidgets('處理中不能儲存，處理完可以', (tester) async {
      final done = Completer<Uint8List>();
      await open(tester, overrides: picking(1, process: (_) => done.future));
      await edit(tester, '護手霜');
      await tapKey(tester, gallery);
      bool enabled() =>
          tester.widget<FilledButton>(find.byKey(save)).onPressed != null;
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(enabled(), isFalse);
      done.complete(Uint8List.fromList([1]));
      await settle(tester);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(enabled(), isTrue);
    });

    testWidgets('處理中關掉面板：不出錯，也不寫檔', (tester) async {
      final done = Completer<Uint8List>();
      await open(tester, overrides: picking(1, process: (_) => done.future));
      await edit(tester, '護手霜');
      await tapKey(tester, gallery);
      await tester.ensureVisible(find.text('取消'));
      await tester.tap(find.text('取消'));
      await settle(tester);
      expect(nameField, findsNothing);
      done.complete(Uint8List.fromList([1]));
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect(savedImages(), isEmpty);
      expect(list.readAsStringSync(), _list);
    });

    testWidgets('打不開相簿：提示，面板照常', (tester) async {
      await open(
        tester,
        overrides: [
          imagePickingProvider.overrideWithValue(
            ({required bool camera}) async => throw Exception('沒有相機'),
          ),
        ],
      );
      await edit(tester, '護手霜');
      await tapKey(tester, gallery);
      expect(find.text('無法開啟相簿或相機'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    group('畫面開著時，電腦同步進來一張新圖', () {
      const synced = '  - 圖片：![[附件/代購/電腦加的.png]]\n';

      testWidgets('標記已收款：新圖還在', (tester) async {
        final done = _list.replaceFirst('- [ ] 退熱貼', '- [x] 退熱貼');
        list.writeAsStringSync(done);
        await open(tester);
        final now = done.replaceFirst('b.png]]\n', 'b.png]]\n$synced');
        list.writeAsStringSync(now);
        await tester.tap(
          find.descendant(
            of: row('退熱貼'),
            matching: find.byWidgetPredicate(
              (w) => '${w.key}'.contains('shopping-received-'),
            ),
          ),
        );
        await settle(tester);
        expect(
          list.readAsStringSync(),
          now.replaceFirst(synced, '$synced  - 已收款：是\n'),
        );
      });

      testWidgets('編輯面板移除一張、加一張：新圖還在', (tester) async {
        await open(tester, overrides: picking(1));
        await edit(tester, '退熱貼');
        final now = _list.replaceFirst('b.png]]\n', 'b.png]]\n$synced');
        list.writeAsStringSync(now);
        await tapKey(tester, const Key('shopping-image-remove-0'));
        await tapKey(tester, gallery);
        await tapKey(tester, save);
        final added = savedImages().single.uri.pathSegments.last;
        expect(
          list.readAsStringSync(),
          now
              .replaceFirst('  - 圖片：![[附件/代購/a.png]]\n', '')
              .replaceFirst(synced, '$synced  - 圖片：![[附件/代購/$added]]\n'),
        );
      });
    });

    testWidgets('在清單標記已收款：圖片行不變', (tester) async {
      final done = _list.replaceFirst('- [ ] 退熱貼', '- [x] 退熱貼');
      list.writeAsStringSync(done);
      await open(tester);
      await tester.tap(
        find.descendant(
          of: row('退熱貼'),
          matching: find.byWidgetPredicate(
            (w) => '${w.key}'.contains('shopping-received-'),
          ),
        ),
      );
      await settle(tester);
      expect(
        list.readAsStringSync(),
        done.replaceFirst('b.png]]\n', 'b.png]]\n  - 已收款：是\n'),
      );
    });
  });
}

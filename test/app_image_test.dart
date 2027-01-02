import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/gestures.dart' show DeviceGestureSettings;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/providers/vault_image_provider.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/services/storage/vault_storage.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';
import 'package:vault_trip/widgets/common/app_image.dart';

import 'support/fakes.dart';
import 'support/l10n.dart';
import 'support/sync_vault.dart';

/// 清單回報每個檔案都超過上限；真的去讀就失敗
class _HugeFiles extends SyncVaultStorage {
  const _HugeFiles(super.rootPath);

  @override
  Future<List<VaultEntry>> listFilesRecursive([
    String directory = '',
    bool includeHidden = true,
  ]) async => [
    for (final e in await super.listFilesRecursive(directory, includeHidden))
      VaultEntry(
        path: e.path,
        isDirectory: false,
        modifiedMs: e.modifiedMs,
        size: maxVaultImageBytes + 1,
      ),
  ];

  @override
  Future<Uint8List> readBytes(String path) => fail('不該讀取 $path');
}

void main() {
  late Directory vault;

  setUp(() {
    vault = Directory.systemTemp.createTempSync('vault_trip_app_image');
    addTearDown(() => vault.deleteSync(recursive: true));
    Directory('${vault.path}/附件').createSync();
    for (final name in ['a', 'b', 'c']) {
      File(
        '${vault.path}/附件/$name.png',
      ).writeAsBytesSync(img.encodePng(img.Image(width: 1, height: 1)));
    }
  });

  Future<void> show(
    WidgetTester tester,
    Widget child, {
    Override? storage,
    double? touchSlop,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storage ?? syncVaultOverride,
          settingsProvider.overrideWith(() => FakeSettings(vault.path)),
          builtInSchemaSourceProvider.overrideWith(
            (ref) async => builtInSchemaSource,
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: testLocalizationsDelegates,
          supportedLocales: const [Locale('zh', 'TW')],
          locale: testLocale,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              gestureSettings: DeviceGestureSettings(touchSlop: touchSlop),
            ),
            child: legacyMaterialBridge(context, child),
          ),
          home: Scaffold(body: Center(child: child)),
        ),
      ),
    );
    await settle(tester);
  }

  final broken = find.byKey(const Key('image-broken'));
  List<AppImage> images(List<String> links) => [
    for (final l in links) VaultAppImage(l),
  ];

  testWidgets('只寫檔名也找得到資料夾裡的圖', (tester) async {
    await show(tester, AppImageView(image: VaultAppImage('a.png')));
    expect(find.byType(Image), findsOneWidget);
    expect(broken, findsNothing);
  });

  testWidgets('找不到：縮圖是破圖圖示，全螢幕寫出檔名', (tester) async {
    await show(
      tester,
      ImageThumbnail(images: images(['附件/x.jpg']), title: '退熱貼'),
    );
    expect(broken, findsOneWidget);
    expect(find.text('找不到圖片：x.jpg'), findsNothing);
    await tester.tap(find.byType(ImageThumbnail));
    await settle(tester);
    expect(find.text('找不到圖片：x.jpg'), findsOneWidget);
  });

  testWidgets('太大的檔案不讀，顯示破圖圖示', (tester) async {
    await show(
      tester,
      AppImageView(image: VaultAppImage('a.png')),
      storage: vaultStorageProvider.overrideWith(
        (ref) async => _HugeFiles(vault.path),
      ),
    );
    expect(broken, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('檔案換了內容，重新整理後會重讀', (tester) async {
    await show(tester, AppImageView(image: VaultAppImage('a.png')));
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AppImageView)),
    );
    final next = img.encodePng(img.Image(width: 30, height: 30));
    File('${vault.path}/附件/a.png').writeAsBytesSync(next);
    final done = container.read(parsedNotesProvider.notifier).updateNotes();
    await settle(tester);
    await done;
    expect(
      container.read(vaultImageProvider('附件/a.png')).value,
      isA<VaultFileImage>().having((i) => i.size, 'size', next.length),
    );
  });

  testWidgets('捲走再捲回來：同一張圖不會一直佔新的快取', (tester) async {
    final cache = PaintingBinding.instance.imageCache;
    cache.clear();
    addTearDown(cache.clear);
    for (var round = 0; round < 3; round++) {
      await show(tester, AppImageView(image: VaultAppImage('a.png')));
      // 解碼要用真實時間跑
      for (var i = 0; i < 100 && cache.pendingImageCount > 0; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      expect(cache.currentSize, 1, reason: '第 ${round + 1} 次');
      await show(tester, const SizedBox());
    }
  });

  testWidgets('縮圖：多張才顯示張數', (tester) async {
    await show(
      tester,
      Column(
        children: [
          ImageThumbnail(images: images(['a.png']), title: '一張'),
          ImageThumbnail(
            images: images(['a.png', 'b.png', 'c.png']),
            title: '三張',
          ),
        ],
      ),
    );
    expect(find.text('3'), findsOneWidget);
    expect(find.text('1'), findsNothing);
  });

  testWidgets('全螢幕：標題、左右滑換張、返回', (tester) async {
    await show(
      tester,
      ImageThumbnail(images: images(['a.png', 'b.png', 'c.png']), title: '退熱貼'),
    );
    await tester.tap(find.byType(ImageThumbnail));
    await settle(tester);
    expect(find.text('退熱貼'), findsOneWidget);
    expect(find.text('1／3'), findsOneWidget);
    await tester.fling(find.byType(PageView), const Offset(-400, 0), 1000);
    await settle(tester);
    expect(find.text('2／3'), findsOneWidget);
    await tester.pageBack();
    await settle(tester);
    expect(find.byType(PageView), findsNothing);
  });

  testWidgets('滑得很快（第一下就移動很遠）也會換張', (tester) async {
    await show(
      tester,
      ImageThumbnail(images: images(['a.png', 'b.png']), title: '退熱貼'),
    );
    await tester.tap(find.byType(ImageThumbnail));
    await settle(tester);
    final finger = await tester.startGesture(
      tester.getCenter(find.byType(PageView)),
    );
    // 手機上快速滑動時，第一個移動事件就可能超過縮放手勢的門檻
    await finger.moveBy(
      const Offset(-100, 0),
      timeStamp: const Duration(milliseconds: 16),
    );
    await finger.moveBy(
      const Offset(-200, 0),
      timeStamp: const Duration(milliseconds: 32),
    );
    await finger.up(timeStamp: const Duration(milliseconds: 40));
    await settle(tester);
    expect(find.text('2／2'), findsOneWidget);
  });

  // 真的手指很少兩指同時移動；手機判定拖動的門檻（8）也比測試預設（18）小
  group('多張時兩指撐開會放大，不換張', () {
    const right = Offset(4, 0);
    for (final page in [0, 1]) {
      for (final (name, one, two, early, wait) in [
        ('兩指一起', -right, right, Offset.zero, 1000),
        ('只有一指動', Offset.zero, right, Offset.zero, 1000),
        ('先碰的那指先滑了一點', -right, right, const Offset(-10, 0), 1000),
        ('換張的動畫還沒停', -right, right, Offset.zero, 250),
      ]) {
        testWidgets('第 ${page + 1} 張：$name', (tester) async {
          await show(
            tester,
            ImageThumbnail(images: images(['a.png', 'b.png']), title: '退熱貼'),
            touchSlop: 8,
          );
          await tester.tap(find.byType(ImageThumbnail));
          await settle(tester);
          final pages = find.byType(PageView);
          if (page == 1) {
            await tester.fling(pages, const Offset(-400, 0), 1000);
            for (var ms = 0; ms < wait; ms += 10) {
              await tester.pump(const Duration(milliseconds: 10));
            }
          }

          final center = tester.getCenter(pages);
          final a = await tester.startGesture(center - const Offset(50, 0));
          await a.moveBy(early);
          await tester.pump(const Duration(milliseconds: 16));
          final b = await tester.startGesture(center + const Offset(50, 0));
          for (var i = 0; i < 30; i++) {
            if (one != Offset.zero) await a.moveBy(one);
            await b.moveBy(two);
            await tester.pump(const Duration(milliseconds: 8));
          }
          await a.up();
          await b.up();
          await settle(tester);

          final viewer = tester.widget<InteractiveViewer>(
            find.byType(InteractiveViewer),
          );
          expect(
            viewer.transformationController!.value.getMaxScaleOnAxis(),
            greaterThan(1.5),
          );
          expect(find.text('${page + 1}／2'), findsOneWidget);
        });
      }
    }
  });

  testWidgets('上下滑不換張；往回滑回到上一張', (tester) async {
    await show(
      tester,
      ImageThumbnail(images: images(['a.png', 'b.png']), title: '退熱貼'),
    );
    await tester.tap(find.byType(ImageThumbnail));
    await settle(tester);
    final pages = find.byType(PageView);
    await tester.fling(pages, const Offset(-60, -300), 1500);
    await settle(tester);
    expect(find.text('1／2'), findsOneWidget);
    await tester.fling(pages, const Offset(-300, 0), 1000);
    await settle(tester);
    expect(find.text('2／2'), findsOneWidget);
    await tester.fling(pages, const Offset(300, 0), 1000);
    await settle(tester);
    expect(find.text('1／2'), findsOneWidget);
  });

  testWidgets('放大時拖動不換張', (tester) async {
    await show(
      tester,
      ImageThumbnail(images: images(['a.png', 'b.png']), title: '退熱貼'),
    );
    await tester.tap(find.byType(ImageThumbnail));
    await settle(tester);
    final center = tester.getCenter(find.byType(PageView));
    final one = await tester.startGesture(center - const Offset(20, 0));
    final two = await tester.startGesture(center + const Offset(20, 0));
    await one.moveBy(const Offset(-100, 0));
    await two.moveBy(const Offset(100, 0));
    await one.up();
    await two.up();
    await settle(tester);
    await tester.fling(find.byType(PageView), const Offset(-400, 0), 1000);
    await settle(tester);
    expect(find.text('1／2'), findsOneWidget);
  });
}

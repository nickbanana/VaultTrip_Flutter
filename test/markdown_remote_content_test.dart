// ignore_for_file: depend_on_referenced_packages

import 'support/l10n.dart';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';
import 'package:vault_trip/providers/vault_image_provider.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/services/external_link.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';
import 'package:vault_trip/widgets/common/app_image.dart';
import 'package:vault_trip/widgets/markdown/vault_markdown.dart';
import 'package:visibility_detector/visibility_detector.dart';

import 'support/edit_day.dart';

class _FakeLauncher extends UrlLauncherPlatform
    with MockPlatformInterfaceMixin {
  final opened = <String>[];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    opened.add(url);
    return true;
  }
}

/// 畫面上從網路載入的圖片
Finder get _networkImages => find.byWidgetPredicate(
  (w) => w is Image && (w.image is NetworkImage || w.image is ResizeImage),
);

void main() {
  late _FakeLauncher launcher;

  setUp(() {
    VisibilityDetectorController.instance.updateInterval = Duration.zero;
    launcher = _FakeLauncher();
    final original = UrlLauncherPlatform.instance;
    UrlLauncherPlatform.instance = launcher;
    addTearDown(() => UrlLauncherPlatform.instance = original);
  });

  Future<void> show(
    WidgetTester tester,
    String markdown, {
    bool full = false,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          wikiLinkIndexProvider.overrideWith(
            (ref) => VaultLinkIndex(filePaths: const ['附件/a.png']),
          ),
          vaultImageProvider.overrideWith(
            (ref, path) async => MemoryImage(Uint8List.fromList([1, 2, 3])),
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: testLocalizationsDelegates,
          supportedLocales: const [Locale('zh', 'TW')],
          locale: testLocale,

          builder: legacyMaterialBridge,
          home: Scaffold(
            body: full
                ? VaultMarkdownWidget(data: markdown, sourcePath: 'a.md')
                : VaultMarkdownBlock(data: markdown, sourcePath: 'a.md'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final full in [false, true]) {
    testWidgets('遠端圖片不自動載入，顯示網域；點了才載入（整頁：$full）', (tester) async {
      await show(
        tester,
        '前面 ![示意圖](https://img.example.com/a.png?c=SECRET) 後面',
        full: full,
      );
      expect(_networkImages, findsNothing);
      expect(find.textContaining('示意圖'), findsOneWidget);
      expect(find.textContaining('img.example.com'), findsOneWidget);

      await tester.tap(find.textContaining('img.example.com'));
      await tester.pump();
      expect(_networkImages, findsOneWidget);
      expect(launcher.opened, isEmpty);
    });
  }

  for (final full in [false, true]) {
    testWidgets('資料夾裡的圖片直接顯示，點了開全螢幕（整頁：$full）', (tester) async {
      await show(tester, '前面 ![[a.png|300]] 後面', full: full);
      final view = find.byType(AppImageView);
      expect(view, findsOneWidget);
      expect(tester.getSize(view).height, lessThanOrEqualTo(240));
      await tester.tap(view);
      await tester.pumpAndSettle();
      expect(find.byType(PageView), findsOneWidget);
      expect(launcher.opened, isEmpty);
    });
  }

  testWidgets('資料夾裡找不到的圖片：顯示檔名', (tester) async {
    await show(tester, '![[附件/沒有.png]]');
    expect(find.text('找不到圖片：沒有.png'), findsOneWidget);
  });

  testWidgets('大寫的 HTTPS 也一樣；沒有說明文字時顯示「圖片」', (tester) async {
    await show(tester, '![](HTTPS://Example.com/a.png)');
    expect(_networkImages, findsNothing);
    expect(find.textContaining('圖片'), findsOneWidget);
    expect(find.textContaining('example.com'), findsOneWidget);
  });

  testWidgets('包在連結裡的圖片也不自動載入', (tester) async {
    await show(
      tester,
      '[![店面](https://img.example.com/a.png)](https://shop.example.com)',
    );
    expect(tester.takeException(), isNull);
    expect(_networkImages, findsNothing);
    // 第一下載入圖片，不開連結
    await tester.tap(find.textContaining('img.example.com'));
    await tester.pump();
    expect(_networkImages, findsOneWidget);
    expect(launcher.opened, isEmpty);
  });

  testWidgets('筆記裡的本機圖片路徑：顯示說明文字，不出錯', (tester) async {
    await show(tester, '![地圖](附件/map.png)');
    expect(find.textContaining('地圖'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('一般網址照常開啟', (tester) async {
    await show(tester, '[官網](https://example.com/a)');
    await tester.tapOnText(find.textRange.ofSubstring('官網'));
    await tester.pumpAndSettle();
    expect(launcher.opened, ['https://example.com/a']);
  });

  testWidgets('不允許的協定不開，並說明', (tester) async {
    await show(tester, '[點我](intent://x#Intent;scheme=foo;end)');
    await tester.tapOnText(find.textRange.ofSubstring('點我'));
    await tester.pumpAndSettle();
    expect(launcher.opened, isEmpty);
    expect(find.textContaining('不支援的連結'), findsOneWidget);
  });

  test('允許的協定', () {
    for (final ok in [
      'https://a.com',
      'HTTP://a.com',
      'mailto:a@b.c',
      'tel:+8131234',
      'geo:35,139',
      'obsidian://open?vault=x',
    ]) {
      expect(isAllowedExternalLink(Uri.parse(ok)), isTrue, reason: ok);
    }
    for (final bad in [
      'intent://x',
      'file:///sdcard/a',
      'content://a/b',
      'javascript:alert(1)',
      'market://details?id=x',
      'a.md',
    ]) {
      expect(isAllowedExternalLink(Uri.parse(bad)), isFalse, reason: bad);
    }
  });

  group('行程頁的單日標題', () {
    setUpEditDayVault();

    testWidgets('夾帶的圖片也不自動載入', (tester) async {
      await openDetail(
        tester,
        content:
            '## 📋 行程概要\n\n### 📆 2025/10/18（![x](https://img.example.com/a.png)）\n- 甲\n',
      );
      expect(_networkImages, findsNothing);
      expect(find.textContaining('img.example.com'), findsWidgets);
    });
  });
}

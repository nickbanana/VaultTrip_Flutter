// ignore_for_file: depend_on_referenced_packages

import 'package:vault_trip/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:markdown_widget/markdown_widget.dart';
import 'package:vault_trip/providers/note_provider.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/views/vault_browser/note_viewer_screen.dart';
import 'package:vault_trip/widgets/markdown/scrollable_table.dart';
import 'package:vault_trip/widgets/markdown/vault_markdown.dart';
import 'package:visibility_detector/visibility_detector.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';

const source = 'note.md';

const wideTable = '''
| 航空公司 | 航班編號 | 出發 | 抵達 | 票價 | 行李 | 備註 |
| --- | --- | --- | --- | --- | --- | --- |
| 測試航空 | TEST-00001 | 2099-01-01 | 2099-01-02 | TWD-10000 | 23KG-CARRY | 最右欄 |
| 測試航空 | TEST-00002 | 2099-01-01 | 2099-01-02 | TWD-20000 | 23KG-CARRY | 第二列 |
''';

const narrowTable = '''
| 甲 | 乙 |
| --- | --- |
| 一 | 二 |
''';

Future<void> pumpMarkdown(
  WidgetTester tester,
  String data, {
  required bool asBlock,
  String subpath = '',
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(360, 640);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        wikiLinkIndexProvider.overrideWith(
          (ref) => VaultLinkIndex(filePaths: [source, '目標.md']),
        ),
        noteByPathProvider.overrideWith((ref, path) async => null),
        noteContentProvider.overrideWith((ref, path) async => '目標內容'),
      ],
      child: MaterialApp(
        localizationsDelegates: [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,

        builder: legacyMaterialBridge,
        home: Scaffold(
          body: asBlock
              ? ListView(
                  children: [
                    VaultMarkdownBlock(data: data, sourcePath: source),
                  ],
                )
              : VaultMarkdownWidget(
                  data: data,
                  sourcePath: source,
                  subpath: subpath,
                ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder text(String text) => find.textContaining(text, findRichText: true);

void main() {
  setUp(
    () => VisibilityDetectorController.instance.updateInterval = Duration.zero,
  );

  for (final asBlock in [true, false]) {
    group(asBlock ? 'VaultMarkdownBlock' : 'VaultMarkdownWidget', () {
      testWidgets('寬表格可左右捲動看到最右欄', (tester) async {
        await pumpMarkdown(tester, '開頭段落\n\n$wideTable', asBlock: asBlock);
        expect(text('最右欄').hitTestable(), findsNothing);
        final paragraph = tester.getTopLeft(text('開頭段落'));

        await tester.dragFrom(
          tester.getTopLeft(find.byType(Table)) + const Offset(180, 40),
          const Offset(-2000, 0),
        );
        await tester.pumpAndSettle();

        expect(text('最右欄').hitTestable(), findsOneWidget);
        expect(tester.getRect(text('最右欄')).right, lessThanOrEqualTo(360));
        // 只有表格捲動，頁面其餘內容不動
        expect(tester.getTopLeft(text('開頭段落')), paragraph);
      });

      testWidgets('窄表格外觀與原本相同', (tester) async {
        await pumpMarkdown(tester, '$narrowTable\n\n結尾', asBlock: asBlock);
        final table = tester.getRect(find.byType(Table));
        final end = tester.getTopLeft(text('結尾'));
        final scrollable = tester.state<ScrollableState>(
          find.descendant(
            of: find.byType(ScrollableTable),
            matching: find.byType(Scrollable),
          ),
        );
        expect(scrollable.position.maxScrollExtent, 0);

        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: [
              AppLocalizations.delegate,
              ...GlobalMaterialLocalizations.delegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,

            builder: legacyMaterialBridge,
            home: Scaffold(
              body: ListView(
                children: [MarkdownBlock(data: '$narrowTable\n\n結尾')],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.getRect(find.byType(Table)), table);
        expect(tester.getTopLeft(text('結尾')), end);
      });

      testWidgets('長文字欄限制寬度並換行', (tester) async {
        await pumpMarkdown(
          tester,
          '| 項目 | 班次 | 說明 | 備註 |\n| --- | --- | --- | --- |\n'
          '| ${'甲' * 40} | T-1 | ${'乙' * 100} | 短 |',
          asBlock: asBlock,
        );
        // 儲存格左右 padding 共 16
        for (final cell in ['甲甲', '乙乙']) {
          expect(
            tester.getSize(text(cell)).width,
            lessThanOrEqualTo(tableColumnWidthLimit - 16),
          );
        }
        // 短欄位不因此換行
        expect(
          tester.getSize(text('T-1')).height,
          tester.getSize(text('短')).height,
        );
      });

      testWidgets('放大字體時仍可捲到最右欄', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 1.5;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await pumpMarkdown(tester, wideTable, asBlock: asBlock);
        await tester.dragFrom(const Offset(180, 60), const Offset(-4000, 0));
        await tester.pumpAndSettle();
        expect(text('最右欄').hitTestable(), findsOneWidget);
        expect(tester.getRect(text('最右欄')).right, lessThanOrEqualTo(360));
      });

      testWidgets('捲軸不受系統導覽列安全區影響', (tester) async {
        tester.view.padding = const FakeViewPadding(top: 24, bottom: 48);
        await pumpMarkdown(tester, wideTable, asBlock: asBlock);
        final context = tester.element(
          find.descendant(
            of: find.byType(ScrollableTable),
            matching: find.byType(Scrollbar),
          ),
        );
        expect(MediaQuery.paddingOf(context), EdgeInsets.zero);
      });

      testWidgets('在表格上仍可垂直捲動頁面', (tester) async {
        await pumpMarkdown(
          tester,
          [wideTable, for (var i = 0; i < 40; i++) '段落 $i'].join('\n\n'),
          asBlock: asBlock,
        );
        final before = tester.getTopLeft(find.byType(Table)).dy;
        await tester.dragFrom(const Offset(180, 60), const Offset(0, -50));
        await tester.pumpAndSettle();
        expect(tester.getTopLeft(find.byType(Table)).dy, lessThan(before));
      });

      testWidgets('捲動後儲存格內的連結仍可點', (tester) async {
        await pumpMarkdown(
          tester,
          wideTable.replaceFirst('最右欄', r'[[目標\|連結]]'),
          asBlock: asBlock,
        );
        await tester.dragFrom(const Offset(180, 60), const Offset(-2000, 0));
        await tester.pumpAndSettle();
        await tester.tapOnText(find.textRange.ofSubstring('連結'));
        await tester.pumpAndSettle();
        expect(find.byType(NoteViewerScreen), findsOneWidget);
        expect(find.text('目標.md'), findsOneWidget);
      });

      testWidgets('捲動後儲存格文字仍可長按選取', (tester) async {
        String? copied;
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'Clipboard.setData') {
              copied = (call.arguments as Map)['text'] as String;
            }
            return null;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          ),
        );
        await pumpMarkdown(
          tester,
          wideTable.replaceFirst('最右欄', 'lastcell'),
          asBlock: asBlock,
        );
        await tester.dragFrom(const Offset(180, 60), const Offset(-2000, 0));
        await tester.pumpAndSettle();
        await tester.longPress(text('lastcell'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Copy'));
        await tester.pumpAndSettle();
        expect(copied, 'lastcell');
      });
    });
  }

  testWidgets('標題錨點可捲動到寬表格之後的標題', (tester) async {
    await pumpMarkdown(
      tester,
      [
        for (var i = 0; i < 5; i++) ...['段落 $i', wideTable],
        '## 目標標題',
        for (var i = 0; i < 40; i++) '後段 $i',
      ].join('\n\n'),
      asBlock: false,
      subpath: '#目標標題',
    );
    expect(text('目標標題').hitTestable(), findsOneWidget);
    expect(tester.getTopLeft(text('目標標題')).dy, lessThan(100));
  });
}

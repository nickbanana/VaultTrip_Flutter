// ignore_for_file: depend_on_referenced_packages

import 'support/l10n.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/note_provider.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/views/itinerary/itinerary_detail_screen.dart';
import 'package:vault_trip/views/vault_browser/note_viewer_screen.dart';
import 'package:visibility_detector/visibility_detector.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';

// 筆記路徑一律是相對於旅途資料夾的路徑
const overview = '00_總覽.md';
const hotel = '02_預定資訊/住宿.md';
const day1 = '01_行程/D01.md';

final itinerary = ItineraryNote(
  filePath: day1,
  title: 'D01 標題',
  data: const {'概要': '住 [[預定資訊/住宿|飯店]]'},
);

Future<void> pumpOverview(
  WidgetTester tester,
  String content, {
  bool parseFails = false,
  String hotelContent = '住宿內容',
}) async {
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        wikiLinkIndexProvider.overrideWith(
          (ref) => VaultLinkIndex(
            filePaths: [overview, hotel, day1, '.stversions/松江.md'],
          ),
        ),
        noteByPathProvider.overrideWith((ref, path) async {
          if (parseFails) throw Exception('解析失敗');
          return path == day1 ? itinerary : null;
        }),
        noteContentProvider.overrideWith(
          (ref, path) async => path == overview ? content : hotelContent,
        ),
      ],
      child: MaterialApp(
        localizationsDelegates: testLocalizationsDelegates,
        supportedLocales: const [Locale('zh', 'TW')],
        locale: testLocale,

        builder: legacyMaterialBridge,
        home: NoteViewerScreen(filePath: overview),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.tapOnText(find.textRange.ofSubstring(text));
  await tester.pumpAndSettle();
}

/// 畫面上指定文字實際套用的顏色
Color? colorOf(WidgetTester tester, String text) {
  for (final element in find.byType(RichText).evaluate()) {
    TextStyle? style;
    void visit(InlineSpan span, TextStyle inherited) {
      if (span is! TextSpan) return;
      final merged = inherited.merge(span.style);
      if (span.text == text) style = merged;
      span.children?.forEach((child) => visit(child, merged));
    }

    visit((element.widget as RichText).text, const TextStyle());
    if (style != null) return style!.color;
  }
  return null;
}

void main() {
  // 避免 markdown_widget 內的 VisibilityDetector 留下計時器
  setUp(
    () => VisibilityDetectorController.instance.updateInterval = Duration.zero,
  );

  testWidgets('一般筆記開啟筆記檢視頁', (tester) async {
    await pumpOverview(tester, '住 [[預定資訊/住宿]]');
    await tapText(tester, '預定資訊/住宿');
    expect(find.text('住宿.md'), findsOneWidget);
    expect(find.textContaining('住宿內容', findRichText: true), findsOneWidget);
  });

  testWidgets('行程筆記開啟行程詳細頁，且頁內連結可再跳轉', (tester) async {
    await pumpOverview(tester, '[[D01|第一天]]');
    await tapText(tester, '第一天');
    expect(find.byType(ItineraryDetailScreen), findsOneWidget);
    expect(find.text('D01 標題'), findsOneWidget);

    await tapText(tester, '飯店');
    expect(find.text('住宿.md'), findsOneWidget);
  });

  testWidgets('解析失敗時仍以筆記檢視頁開啟', (tester) async {
    await pumpOverview(tester, '[[D01]]', parseFails: true);
    await tapText(tester, 'D01');
    expect(find.text('D01.md'), findsOneWidget);
  });

  testWidgets('未解析連結顯示提示且不跳轉，隱藏資料夾不列入索引', (tester) async {
    await pumpOverview(tester, '去 [[松江]]');
    await tapText(tester, '松江');
    expect(find.text('找不到筆記：松江'), findsOneWidget);
    expect(find.text('00_總覽.md'), findsOneWidget);
  });

  group('標題錨點', () {
    final hotelContent = [
      '# 住宿',
      for (var i = 0; i < 60; i++) '段落 $i',
      '## 🚆 Sunrise 出雲 臥鋪列車｜備案整理',
      for (var i = 60; i < 120; i++) '段落 $i',
    ].join('\n\n');

    Finder heading() => find.textContaining('備案整理', findRichText: true);

    testWidgets('捲動到指定標題', (tester) async {
      await pumpOverview(
        tester,
        '[[預定資訊/住宿#🚆 Sunrise 出雲 臥鋪列車｜備案整理|備案]]',
        hotelContent: hotelContent,
      );
      await tapText(tester, '備案');
      expect(find.text('住宿.md'), findsOneWidget);
      expect(heading().hitTestable(), findsOneWidget);
      // 捲到畫面頂端附近
      expect(tester.getTopLeft(heading()).dy, lessThan(150));
    });

    testWidgets('標題不存在時停在頁面頂端', (tester) async {
      await pumpOverview(tester, '[[住宿#不存在|備案]]', hotelContent: hotelContent);
      await tapText(tester, '備案');
      expect(find.text('住宿.md'), findsOneWidget);
      expect(heading(), findsNothing);
    });
  });

  testWidgets('筆記頁下拉會重新讀取內容，短內容與讀取失敗時也可下拉', (tester) async {
    String? content = '舊內容';
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          wikiLinkIndexProvider.overrideWith(
            (ref) => VaultLinkIndex(filePaths: [overview]),
          ),
          noteContentProvider.overrideWith(
            (ref, path) async => content ?? (throw Exception('讀不到檔案')),
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: testLocalizationsDelegates,
          supportedLocales: const [Locale('zh', 'TW')],
          locale: testLocale,

          builder: legacyMaterialBridge,
          home: NoteViewerScreen(filePath: overview),
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> pullDown() async {
      await tester.flingFrom(
        const Offset(400, 200),
        const Offset(0, 300),
        1000,
      );
      await tester.pumpAndSettle();
    }

    Finder text(String text) => find.textContaining(text, findRichText: true);

    expect(text('舊內容'), findsOneWidget);

    content = '新內容';
    await pullDown();
    expect(text('新內容'), findsOneWidget);
    expect(text('舊內容'), findsNothing);

    content = null;
    await pullDown();
    expect(text('讀取檔案失敗'), findsWidgets);
    expect(tester.takeException(), isNull);

    content = '恢復內容';
    await pullDown();
    expect(text('恢復內容'), findsOneWidget);
  });

  testWidgets('已解析與未解析連結的顏色', (tester) async {
    await pumpOverview(tester, '[[預定資訊/住宿]] [[松江]]');
    final theme = Theme.of(tester.element(find.byType(NoteViewerScreen)));
    expect(colorOf(tester, '預定資訊/住宿'), theme.colorScheme.primary);
    expect(colorOf(tester, '松江'), theme.disabledColor);
  });
}

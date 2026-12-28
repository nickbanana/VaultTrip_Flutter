import 'support/l10n.dart';
import 'dart:io';

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/timeline_zoom_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';
import 'package:vault_trip/views/itinerary/day_screen.dart';
import 'package:vault_trip/views/itinerary/itinerary_detail_screen.dart';

import 'support/sync_vault.dart';
import 'support/fakes.dart';

const _trip =
    '# 行程\n\n## 📋 行程概要\n\n### 📆 2025/10/18（六）\n'
    '- 09:00-10:00 早餐\n- 11:00 午餐\n\n'
    '### 📆 2025/10/19（日）\n- 14:00-15:00 咖啡\n\n'
    '### 📆 2025/10/20（一）\n\n'
    '## ✅ 待辦事項\n\n- [ ] 訂晚餐 📅 2025-10-18\n\n'
    '## 🚇 交通安排\n\n- 10/18：機場 → 市區\n- 10/19：市區 → 機場\n\n'
    '## 🛏️ 住宿\n\n- 示範旅店\n  - 入住：2025-10-18 15:00\n'
    '  - 退房：2025-10-19 11:00\n  - 地址：台北市 1 號\n'
    '  - 訂房代碼：XYZ789\n  - 取消期限：2025-10-10 18:00\n\n'
    '## 📎 備註\n\n手寫\n';

void main() {
  late Directory vault;
  late File trip;

  setUp(() async {
    vault = await Directory.systemTemp.createTemp('vault_trip_day_screen');
    addTearDown(() => vault.delete(recursive: true));
    trip = File('${vault.path}/trip.md')..writeAsStringSync(_trip);
  });

  ItineraryNote noteOf() =>
      SchemaParser(
            builtInSchema,
          ).parse(filePath: 'trip.md', content: trip.readAsStringSync())
          as ItineraryNote;

  Future<void> pump(
    WidgetTester tester,
    Widget home, {
    List<Override> overrides = const [],
  }) async {
    tester.view.physicalSize = const Size(900, 2400);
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
          builder: legacyMaterialBridge,
          home: home,
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> openDay(WidgetTester tester, int index) =>
      pump(tester, DayScreen(note: noteOf(), section: '📋 行程概要', index: index));

  double gridHeight(WidgetTester tester) =>
      tester.getSize(find.byKey(const Key('timeline-grid')).first).height;

  testWidgets('預設縮放「中」：每小時 80；可切到小（56）、大（112）', (tester) async {
    await openDay(tester, 0);
    // 項目在 09:00–11:30，可新增所以上下各多一小時：08:00–13:00 共 5 小時
    expect(gridHeight(tester), 5 * 80);
    for (final (i, hour) in [(0, 56.0), (2, 112.0), (1, 80.0)]) {
      await tester.tap(find.byKey(const Key('day-zoom')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(Key('day-zoom-$i')));
      await tester.pumpAndSettle();
      expect(gridHeight(tester), 5 * hour);
    }
  });

  testWidgets('單日頁的大小跟著設定（共用 timelineZoomProvider），切換會寫回設定', (tester) async {
    await pump(
      tester,
      DayScreen(note: noteOf(), section: '📋 行程概要', index: 0),
      overrides: [initialTimelineZoomProvider.overrideWithValue(2)],
    );
    expect(gridHeight(tester), 5 * 112);
    await tester.tap(find.byKey(const Key('day-zoom')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('day-zoom-0')));
    await tester.pumpAndSettle();
    expect(gridHeight(tester), 5 * 56);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(DayScreen)),
    );
    expect(container.read(timelineZoomProvider), 0);
  });

  testWidgets('今晚住宿卡片與當天的其他區塊', (tester) async {
    await openDay(tester, 0);
    expect(find.byKey(const Key('day-stay-box')), findsOneWidget);
    String text(String key) =>
        tester.widget<SelectableText>(find.byKey(Key(key))).data!;
    expect(find.text('示範旅店'), findsOneWidget);
    expect(text('day-stay-times-0'), '入住 10/18 15:00　退房 10/19 11:00');
    expect(text('day-stay-address-0'), '台北市 1 號');
    expect(text('day-stay-code-0'), '訂房代碼 XYZ789');
    expect(text('day-stay-cancel-0'), '取消期限 10/10 18:00（已過）');
    // 交通有寫到 10/18：只顯示那一項；其餘區塊收在「其他資訊」
    expect(find.textContaining('機場 → 市區'), findsOneWidget);
    expect(find.textContaining('市區 → 機場'), findsNothing);
    expect(find.byKey(const Key('day-sections-other')), findsOneWidget);
    // 10/19 退房：沒有今晚住宿
    await tester.tap(find.byKey(const Key('day-next')));
    await settle(tester);
    expect(find.byKey(const Key('day-stay-box')), findsNothing);
  });

  testWidgets('出示模式：住宿名稱、地址、訂房代碼用大字列出，點一行全螢幕放大', (tester) async {
    await openDay(tester, 0);
    await tester.tap(find.byKey(const Key('day-show-mode')));
    await settle(tester);
    expect(find.byKey(const Key('show-mode-title')), findsOneWidget);
    expect(find.text('示範旅店'), findsOneWidget);
    expect(find.text('台北市 1 號'), findsOneWidget);
    expect(find.text('XYZ789'), findsOneWidget);
    await tester.tap(find.byKey(const Key('show-entry-0-1')));
    await settle(tester);
    expect(
      tester.widget<Text>(find.byKey(const Key('show-full-text'))).data,
      'XYZ789',
    );
    await tester.tap(find.byKey(const Key('show-full')));
    await settle(tester);
    expect(find.byKey(const Key('show-full-text')), findsNothing);
  });

  testWidgets('出示模式：當天沒有可出示的資料時顯示說明', (tester) async {
    await openDay(tester, 2);
    await tester.tap(find.byKey(const Key('day-show-mode')));
    await settle(tester);
    expect(find.byKey(const Key('show-mode-empty')), findsOneWidget);
  });

  testWidgets('標題與涵蓋當天的待辦；前一天、後一天', (tester) async {
    await openDay(tester, 0);
    expect(find.text('10/18（六）'), findsOneWidget);
    expect(find.byKey(const Key('day-todo-box')), findsOneWidget);
    expect(find.textContaining('訂晚餐'), findsOneWidget);
    // 第一天：沒有前一天
    expect(
      tester.widget<IconButton>(find.byKey(const Key('day-prev'))).onPressed,
      isNull,
    );

    await tester.tap(find.byKey(const Key('day-next')));
    await tester.pumpAndSettle();
    expect(find.text('10/19（日）'), findsOneWidget);
    expect(find.textContaining('咖啡'), findsWidgets);
    // 這一天沒有涵蓋它的待辦
    expect(find.byKey(const Key('day-todo-box')), findsNothing);

    await tester.tap(find.byKey(const Key('day-prev')));
    await tester.pumpAndSettle();
    expect(find.text('10/18（六）'), findsOneWidget);
  });

  testWidgets('手機寬度：標題的日期完整顯示，不被右邊的按鈕擠掉', (tester) async {
    await openDay(tester, 0);
    tester.view.physicalSize = const Size(411, 914);
    await tester.pumpAndSettle();
    final title = find.byKey(const Key('day-screen-title'));
    final paragraph = tester.renderObject<RenderParagraph>(
      find.descendant(of: title, matching: find.byType(RichText)),
    );
    expect(paragraph.text.toPlainText(), '10/18（六）');
    expect(paragraph.didExceedMaxLines, isFalse);
    expect(tester.takeException(), isNull);
    expect(
      tester.getRect(title).right,
      lessThanOrEqualTo(tester.getRect(find.byKey(const Key('day-prev'))).left),
    );
  });

  testWidgets('間隔只有幾分鐘的項目並排，不會疊在一起', (tester) async {
    trip.writeAsStringSync(
      '# 行程\n\n## 📋 行程概要\n\n### 📆 2025/10/18（六）\n'
      '- 09:00-09:02 買票\n- 09:02-09:05 換月台\n- 09:07-09:10 上車\n'
      '- 12:00-12:15 甲\n- 12:15-12:30 乙\n',
    );
    await openDay(tester, 0);
    Rect rect(int i) => tester.getRect(find.byKey(Key('timeline-event-$i')));
    for (var a = 0; a < 3; a++) {
      for (var b = a + 1; b < 3; b++) {
        expect(rect(a).overlaps(rect(b)), isFalse, reason: '$a 和 $b 疊在一起');
      }
    }
    // 頭尾相接的 15 分鐘項目仍然上下排，不並排
    expect(rect(3).left, rect(4).left);
    expect(rect(3).width, rect(4).width);
  });

  testWidgets('左右滑動切換前後一天', (tester) async {
    await openDay(tester, 0);
    await tester.fling(
      find.byKey(const Key('day-page-0')),
      const Offset(-600, 0),
      1500,
    );
    await tester.pumpAndSettle();
    expect(find.text('10/19（日）'), findsOneWidget);
  });

  testWidgets('旅途裡別份行程只有一天：也能左右滑到它', (tester) async {
    File('${vault.path}/trip2.md').writeAsStringSync(
      '# 行程二\n\n## 📋 行程概要\n\n### 📆 2025/10/21（二）\n- 10:00 逛街\n',
    );
    await openDay(tester, 2);
    expect(find.text('10/20（一）'), findsOneWidget);
    expect(
      tester.widget<IconButton>(find.byKey(const Key('day-next'))).onPressed,
      isNotNull,
    );
    await tester.fling(
      find.byKey(const Key('day-page-2')),
      const Offset(-600, 0),
      1500,
    );
    await tester.pumpAndSettle();
    expect(find.text('10/21（二）'), findsOneWidget);
    expect(find.textContaining('逛街'), findsWidgets);
  });

  testWidgets('從第三天進入：標題是那一天，只有前一天、沒有後一天', (tester) async {
    await openDay(tester, 2);
    expect(find.text('10/20（一）'), findsOneWidget);
    expect(
      tester.widget<IconButton>(find.byKey(const Key('day-next'))).onPressed,
      isNull,
    );
  });

  testWidgets('顯示 SnackBar 時「新增項目」會往上讓開，不被蓋住', (tester) async {
    await openDay(tester, 2);
    final before = tester.getRect(find.byKey(const Key('day-add')));
    ScaffoldMessenger.of(
      tester.element(find.byKey(const Key('day-add'))),
    ).showSnackBar(const SnackBar(content: Text('已儲存')));
    await tester.pumpAndSettle();
    final after = tester.getRect(find.byKey(const Key('day-add')));
    final bar = tester.getRect(find.byType(SnackBar));
    expect(after.bottom, lessThanOrEqualTo(bar.top));
    expect(after.top, lessThan(before.top));
  });

  testWidgets('沒有內容的一天：說明，可用「新增項目」從 09:00 開始新增', (tester) async {
    await openDay(tester, 2);
    expect(find.byKey(const Key('day-empty')), findsOneWidget);
    await tester.tap(find.byKey(const Key('day-add')));
    await waitFor(tester, find.byTooltip('儲存'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('item-edit-title')), '散步');
    await tester.pump();
    await tester.tap(find.byTooltip('儲存'));
    await waitForFile(tester, trip, (c) => c != _trip);
    await settle(tester);
    await tester.pumpAndSettle();
    expect(
      trip.readAsStringSync(),
      _trip.replaceFirst(
        '### 📆 2025/10/20（一）\n',
        '### 📆 2025/10/20（一）\n\n- 09:00 散步\n',
      ),
    );
  });

  testWidgets('有時間的一天：「新增項目」接在最後一個時間之後', (tester) async {
    await openDay(tester, 0);
    await tester.tap(find.byKey(const Key('day-add')));
    await waitFor(tester, find.byTooltip('儲存'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('item-edit-title')), '散步');
    await tester.pump();
    await tester.tap(find.byTooltip('儲存'));
    await waitForFile(tester, trip, (c) => c != _trip);
    await settle(tester);
    await tester.pumpAndSettle();
    // 最後是 11:00 午餐（沒有結束時間 → 加一小時）→ 12:00
    expect(
      trip.readAsStringSync(),
      _trip.replaceFirst('- 11:00 午餐\n', '- 11:00 午餐\n- 12:00 散步\n'),
    );
  });

  testWidgets('行程頁：縮小版時間軸點項目開單日頁，不能在縮小版上新增或編輯', (tester) async {
    await pump(tester, ItineraryDetailScreen(note: noteOf()));
    // 縮小版沒有點空白新增
    expect(find.byKey(const Key('timeline-blank')), findsNothing);
    expect(gridHeight(tester), 3 * 56); // 第一天 09:00–12:00
    await tester.tap(find.byKey(const Key('timeline-event-0')).first);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('day-screen-title')), findsOneWidget);
    expect(find.byTooltip('儲存'), findsNothing);
    expect(trip.readAsStringSync(), _trip);
  });

  testWidgets('行程頁：每一天的標題列有「單日頁」按鈕', (tester) async {
    await pump(tester, ItineraryDetailScreen(note: noteOf()));
    await tester.tap(find.byKey(const Key('open-day-1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('day-screen-title')), findsOneWidget);
    expect(find.text('10/19（日）'), findsWidgets);
  });

  testWidgets('備案：方塊標數量，modal 列出各備案，「改用」對調後寫回檔案', (tester) async {
    trip.writeAsStringSync(
      _trip.replaceFirst(
        '- 11:00 午餐\n',
        '- 11:00-12:00 踊り子 58 號\n'
            '  - 備案 12:30-13:30 踊り子 6 號\n',
      ),
    );
    await openDay(tester, 0);
    expect(find.textContaining('1 個備案', findRichText: true), findsOneWidget);

    await tester.tap(find.textContaining('踊り子 58 號', findRichText: true));
    await tester.pumpAndSettle();
    expect(find.text('12:30–13:30'), findsOneWidget);
    // 備案不重複出現在「說明」
    expect(find.byKey(const Key('item-view-details')), findsNothing);

    await tester.tap(find.widgetWithText(TextButton, '改用'));
    // 等畫面換成新的主班次再讀檔：寫入中一直輪詢讀檔，Windows 上會讓改名覆蓋失敗
    await waitFor(
      tester,
      find.textContaining('踊り子 6 號  12:30–13:30  1 個備案', findRichText: true),
    );
    expect(
      trip.readAsStringSync(),
      contains('- 12:30-13:30 踊り子 6 號\n  - 備案 11:00-12:00 踊り子 58 號\n'),
    );
  });
}

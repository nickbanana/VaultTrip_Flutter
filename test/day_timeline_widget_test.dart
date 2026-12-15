import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';
import 'package:vault_trip/widgets/itinerary/day_timeline.dart';
import 'package:vault_trip/widgets/itinerary/itinerary_calendar.dart';

const _timed = '- 10:00-11:00 [[list#淺草寺|淺草寺]]\n  - 排隊很久\n- 全日備註\n- 09:00 早餐\n';

Future<void> _pump(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(900, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        builder: legacyMaterialBridge,
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    ),
  );
}

void main() {
  testWidgets('有時間的項目：預設時間軸，全日在上方；可切換成清單', (tester) async {
    await _pump(tester, const DayContent(content: _timed, sourcePath: null));

    expect(find.byKey(const Key('timeline-grid')), findsOneWidget);
    expect(find.byKey(const Key('timeline-all-day')), findsOneWidget);
    expect(find.text('全日'), findsOneWidget);
    // 事件方塊：名稱與時間；子項目不在方塊上
    expect(find.textContaining('早餐'), findsOneWidget);
    expect(find.textContaining('淺草寺'), findsOneWidget);
    expect(find.textContaining('排隊很久'), findsNothing);
    // 全日內容用 Markdown 顯示
    expect(find.textContaining('全日備註'), findsOneWidget);
    // 時間軸從最早項目 09:00 開始
    expect(find.text('09:00'), findsOneWidget);
    expect(find.text('08:00'), findsNothing);

    await tester.tap(find.byKey(const Key('day-view-toggle')));
    await tester.pump();
    expect(find.byKey(const Key('timeline-grid')), findsNothing);
    expect(find.textContaining('排隊很久'), findsOneWidget);

    await tester.tap(find.byKey(const Key('day-view-toggle')));
    await tester.pump();
    expect(find.byKey(const Key('timeline-grid')), findsOneWidget);
  });

  testWidgets('沒有任何時間：只顯示 Markdown，沒有切換', (tester) async {
    await _pump(
      tester,
      const DayContent(content: '- 晚餐（20:00）\n- 休息\n', sourcePath: null),
    );
    expect(find.byKey(const Key('day-view-toggle')), findsNothing);
    expect(find.byKey(const Key('timeline-grid')), findsNothing);
    expect(find.textContaining('休息'), findsOneWidget);
  });

  testWidgets('只有時間的項目：沒有全日區', (tester) async {
    await _pump(
      tester,
      const DayContent(content: '- 09:00 早餐\n', sourcePath: null),
    );
    expect(find.byKey(const Key('timeline-grid')), findsOneWidget);
    expect(find.byKey(const Key('timeline-all-day')), findsNothing);
  });

  testWidgets('時間重疊的項目並排，各占一半寬', (tester) async {
    await _pump(
      tester,
      const DayContent(
        content: '- 09:00-10:30 甲\n- 10:00-11:00 乙\n- 12:00 丙\n',
        sourcePath: null,
      ),
    );
    final a = find.byKey(const Key('timeline-event-0'));
    final b = find.byKey(const Key('timeline-event-1'));
    final c = find.byKey(const Key('timeline-event-2'));
    expect(tester.getSize(a).width, tester.getSize(b).width);
    expect(tester.getTopLeft(b).dx, greaterThan(tester.getTopLeft(a).dx));
    // 沒有重疊的項目占滿整行
    expect(
      tester.getSize(c).width,
      closeTo(tester.getSize(a).width * 2 + 2, 1),
    );
    // 乙比甲晚開始，位置在下方
    expect(tester.getTopLeft(b).dy, greaterThan(tester.getTopLeft(a).dy));
  });

  testWidgets('沒有結束時間的項目高度是 30 分鐘；有結束的依時長', (tester) async {
    await _pump(
      tester,
      const DayContent(
        content: '- 09:00 甲\n- 11:00-13:00 乙\n',
        sourcePath: null,
      ),
    );
    final short = tester.getSize(find.byKey(const Key('timeline-event-0')));
    final long = tester.getSize(find.byKey(const Key('timeline-event-1')));
    expect(short.height, closeTo(56 / 2 - 2, 0.5));
    expect(long.height, closeTo(56 * 2 - 2, 0.5));
  });

  testWidgets('沒有 onEditItem：點項目開檢視 modal，顯示完整內容（含子項目），沒有鉛筆', (tester) async {
    await _pump(tester, const DayContent(content: _timed, sourcePath: null));
    await tester.tap(find.byKey(const Key('timeline-event-0')));
    await tester.pumpAndSettle();
    expect(find.textContaining('排隊很久'), findsOneWidget);
    expect(find.byKey(const Key('item-view-edit')), findsNothing);
  });

  testWidgets('有 onEditItem：點項目交給它（block index 與原文行），不顯示唯讀內容', (tester) async {
    int? index;
    List<String>? lines;
    await _pump(
      tester,
      DayContent(
        content: _timed,
        sourcePath: null,
        onEditItem: (i, l) async {
          index = i;
          lines = l;
        },
      ),
    );
    // 點項目先開檢視 modal（含子項目），還沒進編輯
    await tester.tap(find.byKey(const Key('timeline-event-0')));
    await tester.pumpAndSettle();
    expect(index, isNull);
    expect(find.byKey(const Key('item-view-dialog')), findsOneWidget);
    expect(find.textContaining('排隊很久'), findsOneWidget);
    // 按鉛筆才交給 onEditItem，modal 關掉
    await tester.tap(find.byKey(const Key('item-view-edit')));
    await tester.pumpAndSettle();
    expect(index, 0);
    expect(lines, ['- 10:00-11:00 [[list#淺草寺|淺草寺]]']);
    expect(find.byKey(const Key('item-view-dialog')), findsNothing);
  });

  testWidgets('檢視 modal：標題是景點名，時間與景點卡片在下面，子項目列在說明（其他景點是連結）', (tester) async {
    await _pump(
      tester,
      DayContent(
        content:
            '- 10:00-11:00 [[list#淺草寺|淺草寺]]\n  - 雷門拍照\n  - 順路去 [[list#上野公園|上野公園]]\n',
        sourcePath: null,
        onEditItem: (i, l) async {},
      ),
    );
    await tester.tap(find.byKey(const Key('timeline-event-0')));
    await tester.pumpAndSettle();

    final title = tester.widget<Text>(find.byKey(const Key('item-view-title')));
    expect(title.data, '淺草寺');
    expect(find.byKey(const Key('item-view-time')), findsOneWidget);
    expect(find.text('10:00–11:00'), findsOneWidget);
    expect(find.text('景點：淺草寺'), findsOneWidget);
    expect(find.byKey(const Key('item-view-directions')), findsOneWidget);
    expect(find.text('說明'), findsOneWidget);
    expect(find.byKey(const Key('item-view-details')), findsOneWidget);
    expect(find.textContaining('雷門拍照'), findsOneWidget);
    // 時間不放在標題，也不重複出現在說明裡
    expect(find.textContaining('10:00-11:00'), findsNothing);
  });

  testWidgets('檢視 modal：純文字項目沒有景點卡片，沒有子項目就沒有說明', (tester) async {
    await _pump(
      tester,
      DayContent(
        content: '- 09:00 早餐\n- 10:00 出發\n',
        sourcePath: null,
        onEditItem: (i, l) async {},
      ),
    );
    await tester.tap(find.byKey(const Key('timeline-event-0')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const Key('item-view-title'))).data,
      '早餐',
    );
    expect(find.byKey(const Key('item-view-place')), findsNothing);
    expect(find.text('說明'), findsNothing);
  });

  testWidgets('有 onAddItem：點空白處回傳點到的時間（取整到 15 分鐘）；點項目先開檢視、按鉛筆才編輯', (
    tester,
  ) async {
    final added = <int>[];
    final edited = <int>[];
    await _pump(
      tester,
      DayContent(
        content: '- 09:00-10:00 甲\n- 全日\n',
        sourcePath: null,
        onAddItem: (m) async => added.add(m),
        onEditItem: (i, _) async => edited.add(i),
      ),
    );
    // 可新增時上下多一小時：格線 08:00–11:00
    final grid = tester.getTopLeft(find.byKey(const Key('timeline-grid')));
    expect(find.text('08:00'), findsOneWidget);
    await tester.tapAt(grid + const Offset(300, 56 * 2.6));
    await tester.tapAt(grid + const Offset(300, 5));
    expect(added, [10 * 60 + 30, 8 * 60]);
    // 點項目不算點空白
    await tester.tap(find.byKey(const Key('timeline-event-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('item-view-edit')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('all-day-item-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('item-view-edit')));
    await tester.pumpAndSettle();
    expect(added, hasLength(2));
    expect(edited, [0, 1]);
  });

  testWidgets('沒有 onAddItem：沒有可點的空白，也不多顯示一小時', (tester) async {
    await _pump(
      tester,
      const DayContent(content: '- 09:00-10:00 甲\n', sourcePath: null),
    );
    expect(find.byKey(const Key('timeline-blank')), findsNothing);
    expect(find.text('08:00'), findsNothing);
  });

  testWidgets('月曆模式：點到有時間的日子，顯示時間軸', (tester) async {
    final schema = SchemaLoader().parse(
      File('assets/schemas/trip_schema_v1.yml').readAsStringSync(),
    );
    final note =
        SchemaParser(schema).parse(
              filePath: 'trip.md',
              content: '## 📋 行程概要\n\n### 📆 2025/10/18（六）\n- 09:00-10:00 早餐\n',
            )
            as ItineraryNote;
    await _pump(
      tester,
      SizedBox(
        height: 1600,
        child: ItineraryCalendar(days: collectCalendarDays([note], schema)),
      ),
    );
    expect(find.byKey(const Key('timeline-grid')), findsOneWidget);
    expect(find.textContaining('早餐'), findsOneWidget);
  });
}

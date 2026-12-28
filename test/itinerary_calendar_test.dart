import 'support/l10n.dart';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';
import 'package:vault_trip/widgets/itinerary/itinerary_calendar.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';

import 'support/fakes.dart';

void main() {
  final schema = builtInSchema;
  final parser = SchemaParser(schema);

  Future<ItineraryNote> sample() async {
    final note = parser.parse(
      filePath: 'itinerary_sample.md',
      content: File(
        'test/fixtures/sample_trip/itinerary_sample.md',
      ).readAsStringSync(),
    );
    return note as ItineraryNote;
  }

  test('從行程筆記收集日期（2025/03/01、2025/03/02）', () async {
    final days = collectCalendarDays([await sample()], schema);
    expect(days.map((d) => d.date), [
      DateTime(2025, 3, 1),
      DateTime(2025, 3, 2),
    ]);
  });

  testWidgets('月曆顯示行程範圍的月份，點日期顯示當天內容，可切換月份', (tester) async {
    final days = collectCalendarDays([await sample()], schema);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          localizationsDelegates: testLocalizationsDelegates,
          supportedLocales: const [Locale('zh', 'TW')],
          locale: testLocale,

          builder: legacyMaterialBridge,
          home: Scaffold(body: ItineraryCalendar(days: days)),
        ),
      ),
    );

    expect(find.text('2025 年 3 月'), findsOneWidget);
    // 預設選在行程的第一天
    expect(find.textContaining('2025/03/01'), findsOneWidget);

    await tester.tap(find.text('2'));
    await tester.pump();
    expect(find.textContaining('2025/03/02'), findsOneWidget);
    expect(find.textContaining('2025/03/01'), findsNothing);

    // 行程只在 2025/3，不能翻到沒有行程的月份
    await tester.tap(find.byTooltip('下個月'));
    await tester.pump();
    expect(find.text('2025 年 3 月'), findsOneWidget);
    expect(
      tester
          .widget<IconButton>(
            find.widgetWithIcon(IconButton, Icons.chevron_right),
          )
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<IconButton>(
            find.widgetWithIcon(IconButton, Icons.chevron_left),
          )
          .onPressed,
      isNull,
    );
  });

  testWidgets('跨月行程：只能在第一個月到最後一個月之間翻動', (tester) async {
    final base = collectCalendarDays([await sample()], schema).first;
    final days = [
      for (final date in [DateTime(2025, 3, 31), DateTime(2025, 5, 2)])
        CalendarDay(date, base.note, base.view),
    ];
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          localizationsDelegates: testLocalizationsDelegates,
          supportedLocales: const [Locale('zh', 'TW')],
          locale: testLocale,

          builder: legacyMaterialBridge,
          home: Scaffold(body: ItineraryCalendar(days: days)),
        ),
      ),
    );
    expect(find.text('2025 年 3 月'), findsOneWidget);

    await tester.tap(find.byTooltip('下個月'));
    await tester.pump();
    await tester.tap(find.byTooltip('下個月'));
    await tester.pump();
    expect(find.text('2025 年 5 月'), findsOneWidget);

    // 已在最後一個月，再往後翻不動；往前仍可
    await tester.tap(find.byTooltip('下個月'));
    await tester.pump();
    expect(find.text('2025 年 5 月'), findsOneWidget);
    await tester.tap(find.byTooltip('上個月'));
    await tester.pump();
    expect(find.text('2025 年 4 月'), findsOneWidget);
  });

  testWidgets('回到今天：今天不在行程範圍時回到行程的第一個月', (tester) async {
    final base = collectCalendarDays([await sample()], schema).first;
    // 行程在過去（2025/3 與 2025/5），今天已超過最後一個月
    final days = [
      for (final date in [DateTime(2025, 3, 31), DateTime(2025, 5, 2)])
        CalendarDay(date, base.note, base.view),
    ];
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          localizationsDelegates: testLocalizationsDelegates,
          supportedLocales: const [Locale('zh', 'TW')],
          locale: testLocale,

          builder: legacyMaterialBridge,
          home: Scaffold(body: ItineraryCalendar(days: days)),
        ),
      ),
    );
    await tester.tap(find.byTooltip('上個月').first, warnIfMissed: false);
    await tester.pump();
    await tester.tap(find.byTooltip('下個月'));
    await tester.pump();
    expect(find.text('2025 年 4 月'), findsOneWidget);

    await tester.tap(find.byTooltip('回到今天'));
    await tester.pump();
    // 今天（晚於 2025/5）→ 回到最後一個行程日所在月份
    expect(find.text('2025 年 5 月'), findsOneWidget);
  });
}

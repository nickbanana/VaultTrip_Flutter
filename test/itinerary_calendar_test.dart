import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/services/markdown_parser_service.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_template_adapter.dart';
import 'package:vault_trip/widgets/itinerary/itinerary_calendar.dart';

void main() {
  final service = MarkdownParserService();
  final schema = SchemaLoader().parse(
    File('assets/schemas/trip_schema_v1.yml').readAsStringSync(),
  );
  final generated = const SchemaTemplateAdapter().toTemplates(schema);
  final blueprints = service.analyzeTemplates(
    itineraryTplContent: generated.itinerary,
    itineraryDayTplContent: generated.itineraryDay,
    locationListTplContent: generated.locationList,
    locationItemTplContent: generated.locationItem,
  );

  Future<ItineraryNote> sample() async {
    final note = await service.parseContent(
      filePath: 'itinerary_sample.md',
      content: File('test/fixtures/sample_trip/itinerary_sample.md')
          .readAsStringSync(),
      allBlueprints: blueprints,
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

    await tester.tap(find.byTooltip('下個月'));
    await tester.pump();
    expect(find.text('2025 年 4 月'), findsOneWidget);
  });
}

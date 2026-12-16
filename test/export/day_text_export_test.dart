import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/models/item_views.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/services/export/day_text_export.dart';
import 'package:vault_trip/services/export/export_options.dart';
import 'package:vault_trip/services/itinerary/day_sections.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';

const _dir = 'docs/sample-trip';
String _read(String p) => File(p).readAsStringSync();

void main() {
  final schema = SchemaLoader().parse(
    _read('assets/schemas/trip_schema_v1.yml'),
  );
  final parser = SchemaParser(schema);
  final itinerary =
      parser.parse(filePath: '行程-東京春遊.md', content: _read('$_dir/行程-東京春遊.md'))
          as ItineraryNote;
  final places =
      parser.parse(filePath: '景點-東京.md', content: _read('$_dir/景點-東京.md'))
          as LocationNote;
  final lookup = buildPlaceLookup(
    notes: [itinerary, places],
    schema: schema,
    index: VaultLinkIndex(filePaths: ['行程-東京春遊.md', '景點-東京.md']),
  );
  final days = (itinerary.data['📋 行程概要'] as List).cast<Map<String, dynamic>>();

  String export(int i, DayExportOptions options) {
    final day = DayItemView(schema.dayItem, days[i]);
    return exportDayText(
      day: day,
      body: DayBody.parse(day.content ?? ''),
      options: options,
      expenseSchema: schema.dayItem.expenses,
      lookup: lookup,
      sections: daySections(itinerary, schema, day.date!),
    );
  }

  group('單日純文字匯出', () {
    test('標題在第一行，沒有 markdown 與 wikilink 語法', () {
      final text = export(0, DayExportOptions.family);
      expect(text.split('\n').first, startsWith('📆 2027/03/12'));
      expect(text, isNot(contains('[[')));
      expect(text, isNot(contains('](')));
      expect(text, contains('・'));
    });

    test('引用景點：只留名稱時沒有地址與連結', () {
      final text = export(
        0,
        DayExportOptions.family.copyWith(
          placeStyle: PlaceExportStyle.nameOnly,
          includeSections: false,
        ),
      );
      expect(text, contains('淺草寺'));
      expect(text, isNot(contains('地圖：')));
      expect(text, isNot(contains('地址：')));
    });

    test('引用景點：附細節時加上地址與地圖連結（有才寫）', () {
      final text = export(0, DayExportOptions.family);
      expect(text, contains('淺草寺（'));
      expect(text, contains('http'));
    });

    test('關掉時間後行首時間不見', () {
      final on = export(0, DayExportOptions.family);
      final off = export(
        0,
        DayExportOptions.family.copyWith(includeTimes: false),
      );
      expect(on, contains('08:30-12:50'));
      expect(off, isNot(contains('08:30-12:50')));
    });

    test('花費預設不輸出，打開才輸出', () {
      expect(export(0, DayExportOptions.family), isNot(contains('花費')));
      expect(
        export(0, DayExportOptions.family.copyWith(includeExpenses: true)),
        contains('花費'),
      );
    });

    test('備案可以關掉', () {
      expect(export(2, DayExportOptions.family), contains('備案'));
      expect(
        export(2, DayExportOptions.family.copyWith(includeAlternatives: false)),
        isNot(contains('備案')),
      );
    });

    test('方案：沒採用時全列出，採用後只剩採用的（加共用項目）', () {
      final all = export(1, DayExportOptions.family);
      expect(all, contains('Plan A（天氣好）：傍晚去台場'));
      expect(all, contains('Plan B（下雨）：改去室內'));
      expect(all, contains('帶好雨具'));

      final day = DayItemView(schema.dayItem, days[1]);
      final body = DayBody.parse(day.content!);
      final adopted = body.adoptPlan(body.plansOf()!.plans.first.index);
      final text = exportDayText(
        day: day,
        body: adopted,
        options: DayExportOptions.family,
        expenseSchema: schema.dayItem.expenses,
        lookup: lookup,
      );
      expect(text, contains('Plan A（天氣好）：傍晚去台場'));
      expect(text, isNot(contains('Plan B')));
      expect(text, contains('帶好雨具'));
      expect(text, isNot(contains('[x]')));
    });

    test('「全部方案」模式標出已採用的', () {
      final day = DayItemView(schema.dayItem, days[1]);
      final body = DayBody.parse(day.content!);
      final adopted = body.adoptPlan(body.plansOf()!.plans.first.index);
      final text = exportDayText(
        day: day,
        body: adopted,
        options: DayExportOptions.family.copyWith(planMode: PlanExportMode.all),
        expenseSchema: schema.dayItem.expenses,
        lookup: lookup,
      );
      expect(text, contains('Plan A（天氣好）：傍晚去台場［已採用］'));
      expect(text, contains('Plan B（下雨）'));
    });

    test('其他區塊可關；訂房代碼預設不輸出', () {
      final withSections = export(0, DayExportOptions.family);
      final without = export(
        0,
        DayExportOptions.family.copyWith(includeSections: false),
      );
      expect(without.length, lessThan(withSections.length));
      final codes = export(
        0,
        DayExportOptions.family.copyWith(includeBookingCodes: true),
      );
      expect(withSections, isNot(contains('訂房代碼')));
      expect(codes.length, greaterThanOrEqualTo(withSections.length));
    });
  });

  group('選項', () {
    test('JSON 來回不變；讀不懂的欄位退回預設', () {
      const o = DayExportOptions(
        includeTimes: false,
        planMode: PlanExportMode.all,
        placeStyle: PlaceExportStyle.nameOnly,
        includeExpenses: true,
      );
      expect(DayExportOptions.fromJson(o.toJson()), o);
      expect(
        DayExportOptions.fromJson({'planMode': 'x', 'includeTimes': 3}),
        DayExportOptions.family,
      );
    });
  });
}

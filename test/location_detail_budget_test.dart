import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/services/markdown_parser_service.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_template_adapter.dart';
import 'package:vault_trip/states/settings_state.dart';
import 'package:vault_trip/views/location/location_detail_screen.dart';

class _FakeSettings extends SettingsNotifier {
  @override
  Future<SettingsState> build() async => const SettingsState(isLoading: false);
}

void main() {
  final service = MarkdownParserService();
  final schemaSource = File('assets/schemas/trip_schema_v1.yml').readAsStringSync();
  final generated = const SchemaTemplateAdapter().toTemplates(
    SchemaLoader().parse(schemaSource),
  );
  final blueprints = service.analyzeTemplates(
    itineraryTplContent: generated.itinerary,
    itineraryDayTplContent: generated.itineraryDay,
    locationListTplContent: generated.locationList,
    locationItemTplContent: generated.locationItem,
  );
  // 示範飯店 12000（已預約）、示範神社（無預算）、舊格式景點（無預算）
  final note = service.parseContent(
    filePath: 'location_list_budget_sample.md',
    content: File('test/fixtures/sample_trip/location_list_budget_sample.md')
        .readAsStringSync(),
    allBlueprints: blueprints,
  ) as LocationNote;

  Future<void> pumpDetail(WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsProvider.overrideWith(() => _FakeSettings()),
          builtInSchemaSourceProvider.overrideWith((ref) async => schemaSource),
        ],
        child: MaterialApp(home: LocationDetailScreen(note: note)),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('顯示預算合計、區塊小計與金額（千分位、單位）', (tester) async {
    await pumpDetail(tester);
    expect(find.textContaining('預算合計 12,000 円'), findsOneWidget);
    expect(find.textContaining('已預約 12,000 円，未預約 0 円'), findsOneWidget);
    expect(find.text('預算 12,000 円'), findsOneWidget); // 住宿區塊小計
    expect(find.textContaining('12,000 円 · 含早餐'), findsOneWidget);
  });

  testWidgets('篩選「未預約」：已預約的項目與空區塊消失，合計跟著變', (tester) async {
    await pumpDetail(tester);
    await tester.tap(find.text('未預約'));
    await tester.pumpAndSettle();
    expect(find.text('示範飯店'), findsNothing);
    expect(find.text('示範神社'), findsOneWidget);
    expect(find.textContaining('預算合計'), findsNothing);
  });

  testWidgets('篩選「已預約」：只剩示範飯店', (tester) async {
    await pumpDetail(tester);
    await tester.tap(find.text('已預約').first);
    await tester.pumpAndSettle();
    expect(find.text('示範飯店'), findsOneWidget);
    expect(find.text('示範神社'), findsNothing);
    expect(find.textContaining('預算合計 12,000 円（已預約 12,000 円，未預約 0 円）'), findsOneWidget);
  });
}

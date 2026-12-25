import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';
import 'package:vault_trip/states/settings_state.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';
import 'package:vault_trip/widgets/itinerary/itinerary_calendar.dart';

import 'support/sync_vault.dart';

class _FakeSettings extends SettingsNotifier {
  final String vaultPath;
  _FakeSettings(this.vaultPath);

  @override
  Future<SettingsState> build() async => SettingsState(vaultPath: vaultPath);
}

const _trip =
    '# 行程\n\n## 📋 行程概要\n\n\n### 📆 2025/10/18（六）\n- 09:00-10:00 早餐\n- 備註\n\n### 📆 2025/10/19（日）\n- 10:00 休息\n\n\n## 📎 備註\n\n手寫\n';

/// 月曆模式的日卡：和行程頁一樣，可在時間軸上編輯、新增、拖曳、調整時長
void main() {
  final schemaSource = File(
    'assets/schemas/trip_schema_v1.yml',
  ).readAsStringSync();
  late Directory vault;
  late File trip;

  setUp(() async {
    vault = await Directory.systemTemp.createTemp('vault_trip_calendar_edit');
    addTearDown(() => vault.delete(recursive: true));
    trip = File('${vault.path}/trip.md')..writeAsStringSync(_trip);
  });

  Future<void> openCalendar(WidgetTester tester, {String? content}) async {
    if (content != null) trip.writeAsStringSync(content);
    tester.view.physicalSize = const Size(900, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final schema = SchemaLoader().parse(schemaSource);
    final note =
        SchemaParser(
              schema,
            ).parse(filePath: 'trip.md', content: trip.readAsStringSync())
            as ItineraryNote;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          syncVaultOverride,
          settingsProvider.overrideWith(() => _FakeSettings(vault.path)),
          builtInSchemaSourceProvider.overrideWith((ref) async => schemaSource),
        ],
        child: MaterialApp(
          builder: legacyMaterialBridge,
          home: Scaffold(
            body: ItineraryCalendar(days: collectCalendarDays([note], schema)),
          ),
        ),
      ),
    );
    await settle(tester);
    // 選到有項目的那一天（進入月曆時預設選今天或最近的行程日）
    await tester.tap(find.text('18').first);
    await tester.pumpAndSettle();
  }

  test('collectCalendarDays：帶上區塊、同區塊的單日項目與序號', () {
    final schema = SchemaLoader().parse(schemaSource);
    final note =
        SchemaParser(schema).parse(filePath: 'trip.md', content: _trip)
            as ItineraryNote;
    final days = collectCalendarDays([note], schema);
    expect(days.map((d) => d.section), everyElement('📋 行程概要'));
    expect(days.map((d) => d.index), [0, 1]);
    expect(days.first.items, hasLength(2));
    expect(days.every((d) => d.editable), isTrue);
  });

  testWidgets('月曆日卡：縮小版點項目只開單日頁，不直接編輯', (tester) async {
    await openCalendar(tester);
    await tester.tap(find.byKey(const Key('timeline-event-0')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('day-screen-title')), findsOneWidget);
    expect(find.byTooltip('儲存'), findsNothing);
    expect(trip.readAsStringSync(), _trip);
  });
}

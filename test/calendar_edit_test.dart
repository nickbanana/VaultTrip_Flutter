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

class _FakeSettings extends SettingsNotifier {
  final String vaultPath;
  _FakeSettings(this.vaultPath);

  @override
  Future<SettingsState> build() async =>
      SettingsState(vaultPath: vaultPath, isLoading: false);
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

  Future<void> settle(WidgetTester tester, [int times = 40]) async {
    for (var i = 0; i < times; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> waitFor(WidgetTester tester, Finder finder) async {
    for (var i = 0; i < 300 && finder.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pump(const Duration(milliseconds: 400));
  }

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

  /// 按儲存，等到編輯畫面真的關閉（寫檔是真實 IO，慢的機器要等比較久）。
  /// 編輯中的輸入框游標會一直閃，不能用 pumpAndSettle 等。
  Future<void> saveAndWait(WidgetTester tester) async {
    await tester.tap(find.byTooltip('儲存'));
    for (
      var i = 0;
      i < 300 && find.byTooltip('儲存').evaluate().isNotEmpty;
      i++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle();
    await settle(tester);
  }

  /// 縮小版時間軸點一下開單日頁；縮放選「小」（每小時 56，方便算拖曳距離）
  Future<void> openDayPage(WidgetTester tester) async {
    await openCalendar(tester);
    await tester.tap(find.byKey(const Key('timeline-event-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('day-zoom')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('day-zoom-0')));
    await tester.pumpAndSettle();
  }

  testWidgets('月曆日卡：縮小版點項目只開單日頁，不直接編輯', (tester) async {
    await openCalendar(tester);
    await tester.tap(find.byKey(const Key('timeline-event-0')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('day-screen-title')), findsOneWidget);
    expect(find.byTooltip('儲存'), findsNothing);
    expect(trip.readAsStringSync(), _trip);
  });

  testWidgets('月曆日卡：點時間軸上的項目改內容，只改那一天的那一行', (tester) async {
    await openDayPage(tester);
    await tester.tap(find.byKey(const Key('timeline-event-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('item-view-edit')));
    await waitFor(tester, find.byTooltip('儲存'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, '早餐'), '早午餐');
    await tester.pump();
    await saveAndWait(tester);
    expect(trip.readAsStringSync(), _trip.replaceFirst('早餐', '早午餐'));
  });

  testWidgets('月曆日卡：長按拖曳換時間', (tester) async {
    await openDayPage(tester);
    final move = await tester.startGesture(
      tester.getCenter(find.byKey(const Key('timeline-event-0'))),
    );
    await tester.pump(const Duration(milliseconds: 700));
    await move.moveBy(const Offset(0, 56));
    await tester.pump();
    await move.up();
    await tester.pumpAndSettle();
    await settle(tester);
    expect(
      trip.readAsStringSync(),
      _trip.replaceFirst('09:00-10:00', '10:00-11:00'),
    );
  });

  testWidgets('月曆日卡：點空白處新增項目，加在這一天最後', (tester) async {
    await openDayPage(tester);
    final grid = tester.getTopLeft(find.byKey(const Key('timeline-grid')));
    // 項目在 09:00–10:00，格線 08:00–11:00；點 10:30 那一格（落在格線外的一小時內）
    await tester.tapAt(grid + const Offset(300, 2.5 * 56));
    await waitFor(tester, find.byTooltip('儲存'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('item-edit-title')), '散步');
    await tester.pump();
    await saveAndWait(tester);
    expect(
      trip.readAsStringSync(),
      _trip.replaceFirst('- 備註\n', '- 備註\n- 10:30 散步\n'),
    );
  });
}

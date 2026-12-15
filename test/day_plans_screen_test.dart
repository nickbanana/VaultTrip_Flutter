import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';
import 'package:vault_trip/states/settings_state.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';
import 'package:vault_trip/views/itinerary/day_screen.dart';
import 'package:vault_trip/widgets/itinerary/day_timeline.dart';

class _FakeSettings extends SettingsNotifier {
  final String vaultPath;
  _FakeSettings(this.vaultPath);

  @override
  Future<SettingsState> build() async =>
      SettingsState(vaultPath: vaultPath, isLoading: false);
}

const _trip =
    '# 行程\n\n## 📋 行程概要\n\n### 📆 2025/10/18（六）\n'
    '- 08:00 早餐\n- Plan A（有抽到票）：看活動\n  - 場次：13:00\n  - 13:00-14:00 入場\n'
    '- Plan B（沒拿到票）：以池袋為基地\n'
    '  - Plan B1（天氣好）：小田原\n  - Plan B2（下雨）：博物館\n'
    '- 住宿 池袋飯店\n\n'
    '### 📆 2025/10/19（日）\n- 14:00-15:00 咖啡\n\n'
    '## 📎 備註\n\n手寫\n';

void main() {
  final schemaSource = File(
    'assets/schemas/trip_schema_v1.yml',
  ).readAsStringSync();
  late Directory vault;
  late File trip;

  setUp(() async {
    vault = await Directory.systemTemp.createTemp('vault_trip_day_plans');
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

  Future<void> waitForFile(
    WidgetTester tester,
    bool Function(String content) done,
  ) async {
    for (var i = 0; i < 500 && !done(trip.readAsStringSync()); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  ItineraryNote noteOf() =>
      SchemaParser(
            SchemaLoader().parse(schemaSource),
          ).parse(filePath: 'trip.md', content: trip.readAsStringSync())
          as ItineraryNote;

  Future<void> openDay(
    WidgetTester tester,
    int index, {
    List<Override> overrides = const [],
  }) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsProvider.overrideWith(() => _FakeSettings(vault.path)),
          builtInSchemaSourceProvider.overrideWith((ref) async => schemaSource),
          ...overrides,
        ],
        child: MaterialApp(
          builder: legacyMaterialBridge,
          home: DayScreen(note: noteOf(), section: '📋 行程概要', index: index),
        ),
      ),
    );
    await settle(tester);
  }

  testWidgets('有方案的天：預設第一個方案、條件、共用項目；切換與子方案', (tester) async {
    await openDay(tester, 0);
    expect(find.byKey(const Key('day-plans')), findsOneWidget);
    expect(find.byKey(const Key('plan-card-A')), findsOneWidget);
    expect(find.text('有抽到票'), findsOneWidget);
    expect(find.textContaining('池袋飯店'), findsOneWidget);
    expect(find.byKey(const Key('plan-folded-B')), findsOneWidget);

    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('plan-switch')),
        matching: find.text('Plan B'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('plan-card-B')), findsOneWidget);
    expect(find.byKey(const Key('plan-folded-A')), findsOneWidget);
    expect(find.byKey(const Key('subplan-B1')), findsOneWidget);

    await tester.tap(find.byKey(const Key('subplan-B2')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('plan-card-B2')), findsOneWidget);
    expect(find.text('下雨'), findsWidgets);
  });

  testWidgets('有方案的天也畫時間軸：共用項目加選到的方案；切換後換內容', (tester) async {
    await openDay(tester, 0);
    expect(find.byKey(const Key('timeline-grid')), findsOneWidget);
    expect(find.textContaining('入場'), findsWidgets);
    expect(find.textContaining('早餐'), findsWidgets);
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('plan-switch')),
        matching: find.text('Plan B'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('入場'), findsNothing);
    expect(find.textContaining('早餐'), findsWidgets);
  });

  testWidgets('勾採用只改那一行，取消後檔案還原', (tester) async {
    await openDay(tester, 0);
    await tester.tap(find.byKey(const Key('plan-adopt-A')));
    await tester.pump();
    await waitForFile(tester, (c) => c.contains('- [x] Plan A'));
    final adopted = trip.readAsStringSync();
    expect(adopted, _trip.replaceFirst('- Plan A', '- [x] Plan A'));
    await settle(tester);

    await tester.tap(find.byKey(const Key('plan-adopt-A')));
    await tester.pump();
    await waitForFile(tester, (c) => !c.contains('[x] Plan A'));
    expect(trip.readAsStringSync(), _trip);
  });

  testWidgets('檔案在畫面之後被改過就不寫入', (tester) async {
    await openDay(tester, 0);
    trip.writeAsStringSync(
      _trip.replaceFirst('- Plan A（有抽到票）：看活動', '- Plan A（有抽到票）：改過'),
    );
    await tester.tap(find.byKey(const Key('plan-adopt-A')));
    await settle(tester);
    expect(trip.readAsStringSync(), isNot(contains('[x]')));
  });

  testWidgets('沒有方案的天仍是時間軸', (tester) async {
    await openDay(tester, 1);
    expect(find.byKey(const Key('day-plans')), findsNothing);
    expect(find.byKey(const Key('timeline-grid')), findsWidgets);
  });

  group('縮小版（行程頁、月曆日卡、首頁共用的 DayContent）', () {
    Future<void> pumpMini(WidgetTester tester, String content) async {
      var opened = 0;
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            builder: legacyMaterialBridge,
            home: Scaffold(
              body: SingleChildScrollView(
                child: DayContent(
                  content: content,
                  sourcePath: null,
                  onOpenDay: () => opened++,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      addTearDown(() => expect(opened, greaterThanOrEqualTo(0)));
    }

    testWidgets('沒有採用：標示「2 個方案」，只列共用項目', (tester) async {
      await pumpMini(tester, '- Plan A：一\n  - 13:00 入場\n- Plan B：二\n- 住宿 池袋飯店');
      expect(find.text('2 個方案'), findsOneWidget);
      expect(find.textContaining('池袋飯店'), findsOneWidget);
      expect(find.textContaining('入場'), findsNothing);
    });

    testWidgets('已採用：標示採用的方案，時間軸只畫共用加採用的方案', (tester) async {
      await pumpMini(
        tester,
        '- 08:00 早餐\n- [x] Plan A（晴）：一\n  - 13:00 入場\n'
        '- Plan B：二\n  - 14:00 博物館\n',
      );
      expect(find.text('Plan A 已採用（晴）'), findsOneWidget);
      expect(find.textContaining('入場'), findsWidgets);
      expect(find.textContaining('博物館'), findsNothing);
      expect(find.byKey(const Key('timeline-grid')), findsOneWidget);
    });

    testWidgets('一般的天沒有方案標示', (tester) async {
      await pumpMini(tester, '- 08:00 早餐\n- Plan A：只有一個');
      expect(find.byKey(const Key('day-plans-badge')), findsNothing);
    });
  });
}

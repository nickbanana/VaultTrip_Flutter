import 'support/l10n.dart';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';
import 'package:vault_trip/views/itinerary/day_screen.dart';
import 'package:vault_trip/views/itinerary/reschedule_actions.dart';

import 'support/fakes.dart';
import 'support/sync_vault.dart';

const _trip =
    '# 行程\n\n## 📋 行程概要\n\n'
    '### 📆 2027/03/13（六）\n\n'
    '- 09:00-10:00 早餐\n'
    '- 12:30-14:00 午餐\n  - 時間暫定\n'
    '- 14:30-18:00 展覽\n  - 備案 15:00 別的\n'
    '- 23:30 看夜景\n  - 時間暫定\n'
    '- 住宿\n\n'
    '### 📆 2027/03/14（日）\n\n- 休息\n\n'
    '### 📆 2027/03/15（一）\n\n'
    '- Plan A：甲\n  - 10:00 甲一\n    - 時間暫定\n'
    '- Plan B：乙\n  - 10:00 乙一\n    - 時間暫定\n\n'
    '## ✅ 待辦事項\n\n'
    '- [ ] 出門：午餐 #出門 📅 2027-03-13 ⏰ 2027-03-13 12:00\n';

void main() {
  late Directory vault;
  late File trip;

  setUp(() async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    vault = await Directory.systemTemp.createTemp('vault_trip_postpone_ui');
    addTearDown(() async {
      try {
        await vault.delete(recursive: true);
      } catch (_) {}
    });
    trip = File('${vault.path}/trip.md')..writeAsStringSync(_trip);
  });

  Future<void> openDay(
    WidgetTester tester, {
    int day = 0,
    DateTime? now,
    Size size = const Size(900, 2400),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final note =
        SchemaParser(builtInSchema).parse(filePath: 'trip.md', content: _trip)
            as ItineraryNote;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          syncVaultOverride,
          settingsProvider.overrideWith(() => FakeSettings(vault.path)),
          builtInSchemaSourceProvider.overrideWith(
            (ref) async => builtInSchemaSource,
          ),
          postponeClockProvider.overrideWithValue(
            () => now ?? DateTime(2027, 1, 1),
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: testLocalizationsDelegates,
          supportedLocales: const [Locale('zh', 'TW')],
          locale: testLocale,

          builder: legacyMaterialBridge,
          home: DayScreen(note: note, section: '📋 行程概要', index: day),
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> tapPostpone(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('day-zoom')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('day-postpone')));
    await settle(tester);
  }

  final confirm = find.byKey(const Key('postpone-confirm'));
  Finder tile(String text) => find.ancestor(
    of: find.text(text),
    matching: find.byType(CheckboxListTile),
  );
  bool checked(WidgetTester tester, String text) =>
      tester.widget<CheckboxListTile>(tile(text)).value!;

  Future<void> tapKey(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle();
  }

  testWidgets('從單日頁：暫定的先勾好，套用後時間與出門提醒一起延', (tester) async {
    await openDay(tester);
    await tapPostpone(tester);
    expect(find.text('順延 3/13（六）'), findsOneWidget);
    expect(find.byType(CheckboxListTile), findsNWidgets(4));
    expect(checked(tester, '12:30-14:00 午餐'), isTrue);
    expect(find.text('→ 13:00-14:30'), findsOneWidget);
    expect(checked(tester, '14:30-18:00 展覽'), isFalse);
    expect(find.text('有備案 15:00'), findsOneWidget);
    // 23:30 延 30 分會到隔天：不能勾，說明原因
    final night = tester.widget<CheckboxListTile>(tile('23:30 看夜景'));
    expect((night.value, night.onChanged), (false, null));
    expect(find.textContaining('延後會超過當天'), findsOneWidget);
    expect(find.text('順延 1 項'), findsOneWidget);

    await tester.tap(confirm);
    await waitFor(tester, find.text('已把 1 項延後 30 分鐘'));
    expect(
      trip.readAsStringSync(),
      _trip
          .replaceFirst('12:30-14:00', '13:00-14:30')
          .replaceFirst('⏰ 2027-03-13 12:00', '⏰ 2027-03-13 12:30'),
    );
  });

  testWidgets('改分鐘數即時更新：重疊、不能延的勾選會回來、自訂', (tester) async {
    await openDay(tester);
    await tapPostpone(tester);
    await tapKey(tester, 'postpone-60');
    expect(find.text('⚠ 和 14:30-18:00 展覽 重疊'), findsOneWidget);
    await tapKey(tester, 'postpone-15');
    expect(find.textContaining('重疊'), findsNothing);
    expect(checked(tester, '23:30 看夜景'), isTrue);
    expect(find.text('順延 2 項'), findsOneWidget);

    await tapKey(tester, 'postpone-custom');
    await tapKey(tester, 'postpone-less');
    await tapKey(tester, 'postpone-less');
    expect(find.text('5 分'), findsOneWidget);
    expect(
      tester
          .widget<IconButton>(find.byKey(const Key('postpone-less')))
          .onPressed,
      isNull,
    );
    expect(find.text('→ 12:35-14:05'), findsOneWidget);

    await tester.tap(tile('12:30-14:00 午餐'));
    await tester.tap(tile('23:30 看夜景'));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
  });

  testWidgets('從項目的「⋮」：從那一項開始', (tester) async {
    await openDay(tester);
    await tester.tap(find.byKey(const Key('timeline-event-1')));
    await tester.pumpAndSettle();
    await tapKey(tester, 'item-view-more');
    await tester.tap(find.byKey(const Key('item-view-postpone')));
    await settle(tester);
    expect(find.text('09:00-10:00 早餐'), findsNothing);
    expect(find.byType(CheckboxListTile), findsNWidgets(3));
  });

  testWidgets('全日項目沒有「順延」', (tester) async {
    await openDay(tester);
    await tester.tap(find.byKey(const Key('all-day-item-7')));
    await tester.pumpAndSettle();
    await tapKey(tester, 'item-view-more');
    expect(find.byKey(const Key('item-view-move-day')), findsOneWidget);
    expect(find.byKey(const Key('item-view-postpone')), findsNothing);
  });

  testWidgets('今天只列還沒開始的；都開始了就說明', (tester) async {
    await openDay(tester, now: DateTime(2027, 3, 13, 13));
    await tapPostpone(tester);
    expect(find.byType(CheckboxListTile), findsNWidgets(2));
    expect(find.text('14:30-18:00 展覽'), findsOneWidget);
  });

  testWidgets('沒有可以延的就說明', (tester) async {
    await openDay(tester, day: 1);
    await tapPostpone(tester);
    expect(find.text('這一天沒有寫時間的項目'), findsOneWidget);
    expect(confirm, findsNothing);
  });

  testWidgets('有方案：只列畫面上選到的，寫回對的那一行', (tester) async {
    await openDay(tester, day: 2);
    await tester.tap(find.text('Plan B').first);
    await tester.pumpAndSettle();
    await tapPostpone(tester);
    expect(tile('10:00 乙一'), findsOneWidget);
    expect(tile('10:00 甲一'), findsNothing);
    await tester.tap(confirm);
    await waitFor(tester, find.byType(SnackBar));
    expect(trip.readAsStringSync(), _trip.replaceFirst('10:00 乙一', '10:30 乙一'));
  });

  testWidgets('面板開著時那天被改過：不寫，重新載入', (tester) async {
    await openDay(tester);
    await tapPostpone(tester);
    final synced = _trip.replaceFirst('09:00-10:00 早餐', '08:00-09:00 早餐');
    trip.writeAsStringSync(synced);
    await tester.tap(confirm);
    await waitFor(tester, find.textContaining('內容剛在別處改過'));
    expect(trip.readAsStringSync(), synced);
  });

  testWidgets('連點兩下只延一次', (tester) async {
    await openDay(tester);
    await tapPostpone(tester);
    final button = tester.widget<FilledButton>(confirm);
    button.onPressed!();
    button.onPressed!();
    await waitFor(tester, find.byType(SnackBar));
    expect(trip.readAsStringSync(), contains('13:00-14:30 午餐'));
  });

  testWidgets('手機寬度、大字體放得下', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await openDay(tester, size: const Size(360, 740));
    await tapPostpone(tester);
    await tapKey(tester, 'postpone-custom');
    expect(tester.takeException(), isNull);
    expect(confirm.hitTestable(), findsOneWidget);
  });
}

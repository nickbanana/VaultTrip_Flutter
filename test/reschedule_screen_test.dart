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

class _FakeSettings extends SettingsNotifier {
  final String vaultPath;
  _FakeSettings(this.vaultPath);

  @override
  Future<SettingsState> build() async =>
      SettingsState(vaultPath: vaultPath, isLoading: false);
}

void main() {
  const sample = 'docs/sample-trip';
  final schemaSource = File(
    'assets/schemas/trip_schema_v1.yml',
  ).readAsStringSync();
  late Directory vault;

  setUp(() async {
    vault = await Directory.systemTemp.createTemp('vault_trip_reschedule_ui');
    addTearDown(() async {
      try {
        await vault.delete(recursive: true);
      } catch (_) {}
    });
    for (final f in Directory(
      sample,
    ).listSync(recursive: true).whereType<File>()) {
      final rel = f.path.substring(sample.length + 1).replaceAll('\\', '/');
      File('${vault.path}/$rel')
        ..createSync(recursive: true)
        ..writeAsStringSync(f.readAsStringSync());
    }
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
    await tester.pump(const Duration(milliseconds: 200));
  }

  Future<void> waitForSnackBar(WidgetTester tester) =>
      waitFor(tester, find.byType(SnackBar));

  Future<void> openDay(WidgetTester tester, {int dayIndex = 0}) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final schema = SchemaLoader().parse(schemaSource);
    final tripFile = File('${vault.path}/行程-東京春遊.md');
    final note =
        SchemaParser(schema).parse(
              filePath: '行程-東京春遊.md',
              content: tripFile.readAsStringSync(),
            )
            as ItineraryNote;
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          settingsProvider.overrideWith(() => _FakeSettings(vault.path)),
          builtInSchemaSourceProvider.overrideWith((ref) async => schemaSource),
        ],
        child: MaterialApp(
          builder: legacyMaterialBridge,
          home: DayScreen(note: note, section: '📋 行程概要', index: dayIndex),
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> openMoveSheetFor(WidgetTester tester, Key itemKey) async {
    await waitFor(tester, find.byKey(itemKey));
    await tester.ensureVisible(find.byKey(itemKey));
    await tester.tap(find.byKey(itemKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('item-view-more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('item-view-move-day')));
    await waitFor(tester, find.byKey(const Key('move-confirm')));
    await tester.pumpAndSettle();
  }

  testWidgets('移到別份筆記：淺草寺連花費與出門提醒一起移到 3/16', (tester) async {
    await openDay(tester, dayIndex: 0);
    await openMoveSheetFor(tester, const Key('timeline-event-2'));

    expect(find.textContaining('會一起搬：'), findsOneWidget);
    expect(find.textContaining('出門提醒'), findsOneWidget);

    await waitFor(tester, find.byKey(const Key('move-day-行程-0316加碼一天-3-16')));
    await tester.tap(find.byKey(const Key('move-day-行程-0316加碼一天-3-16')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('move-confirm')));

    final src = File('${vault.path}/行程-東京春遊.md');
    final dst = File('${vault.path}/行程-0316加碼一天.md');
    await waitForSnackBar(tester);

    final dstText = dst.readAsStringSync();
    expect(dstText, contains('- 15:30-17:30 [[景點-東京#淺草寺]]'));
    expect(dstText, contains('  - 花費：500 御守 #購物'));
    expect(dstText, contains('  - 花費：300 抽籤'));
    expect(dstText, contains('  - 花費：400 人形燒 #餐飲'));
    expect(
      dstText,
      contains('- [ ] 出門：[[景點-東京#淺草寺]] #出門 📅 2027-03-16 ⏰ 2027-03-16 14:30'),
    );

    final srcText = src.readAsStringSync();
    expect(srcText, isNot(contains('15:30-17:30 [[景點-東京#淺草寺]]')));
    expect(srcText, isNot(contains('出門：[[景點-東京#淺草寺]]')));
    expect(find.text('已移到 3/16'), findsOneWidget);
  });

  testWidgets('同一份：晚餐移到 3/15 並關掉保留時間', (tester) async {
    await openDay(tester, dayIndex: 0);
    await openMoveSheetFor(tester, const Key('timeline-event-9'));

    await tester.tap(find.byKey(const Key('move-keep-time')));
    await tester.pumpAndSettle();
    await waitFor(tester, find.byKey(const Key('move-day-行程-東京春遊-3-15')));
    await tester.tap(find.byKey(const Key('move-day-行程-東京春遊-3-15')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('move-confirm')));

    final src = File('${vault.path}/行程-東京春遊.md');
    await waitForSnackBar(tester);

    final text = src.readAsStringSync();
    expect(text, contains('- 晚餐 [[景點-東京#阿美橫町]]'));
    expect(text, isNot(contains('18:30')));
  });

  testWidgets('清單沒有目前這天', (tester) async {
    await openDay(tester, dayIndex: 0);
    await openMoveSheetFor(tester, const Key('timeline-event-2'));

    expect(find.byKey(const Key('move-day-行程-東京春遊-3-12')), findsNothing);
    expect(find.byKey(const Key('move-day-行程-東京春遊-3-13')), findsOneWidget);
  });

  testWidgets('全日項目：有選單、面板沒有保留時間開關', (tester) async {
    await openDay(tester, dayIndex: 0);
    await openMoveSheetFor(tester, const Key('all-day-item-12'));

    expect(find.byKey(const Key('move-keep-time')), findsNothing);
    expect(find.byKey(const Key('move-confirm')), findsOneWidget);
  });

  testWidgets('方案標頭沒有選單：3/13 的 Plan B 裡，Plan B1 打開沒有 item-view-more', (
    tester,
  ) async {
    await openDay(tester, dayIndex: 1);
    await waitFor(tester, find.byKey(const Key('plan-switch')));
    await tester.tap(find.text('Plan B'));
    await tester.pumpAndSettle();

    final b1 = find.textContaining('Plan B1');
    await waitFor(tester, b1);
    await tester.ensureVisible(b1.first);
    await tester.tap(b1.first);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('item-view-dialog')), findsOneWidget);
    expect(find.byKey(const Key('item-view-more')), findsNothing);
  });

  testWidgets('確認鈕連點兩下：目標只多一份', (tester) async {
    await openDay(tester, dayIndex: 0);
    await openMoveSheetFor(tester, const Key('timeline-event-2'));

    await waitFor(tester, find.byKey(const Key('move-day-行程-0316加碼一天-3-16')));
    await tester.tap(find.byKey(const Key('move-day-行程-0316加碼一天-3-16')));
    await tester.pumpAndSettle();
    final confirm = find.byKey(const Key('move-confirm'));
    await tester.tap(confirm);
    await tester.tap(confirm, warnIfMissed: false);

    final dst = File('${vault.path}/行程-0316加碼一天.md');
    await waitForSnackBar(tester);

    final matches = RegExp(
      r'15:30-17:30 \[\[景點-東京#淺草寺\]\]',
    ).allMatches(dst.readAsStringSync());
    expect(matches, hasLength(1));
  });
}

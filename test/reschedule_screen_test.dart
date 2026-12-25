import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/providers/wishlist_provider.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';
import 'package:vault_trip/states/settings_state.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';
import 'package:vault_trip/views/itinerary/day_screen.dart';
import 'package:vault_trip/views/itinerary/wishlist_screen.dart';

import 'support/sync_vault.dart';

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
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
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
          syncVaultOverride,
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

  Future<void> openReturnSheetFor(WidgetTester tester, Finder item) async {
    await waitFor(tester, item);
    await tester.ensureVisible(item.first);
    await tester.tap(item.first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('item-view-more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('item-view-return-wishlist')));
    await waitFor(tester, find.byKey(const Key('return-confirm')));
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

  testWidgets('全日項目的出門提醒跟著改日期（面板說會一起搬）', (tester) async {
    final trip = File('${vault.path}/行程-東京春遊.md');
    final title = RegExp(
      r'^- (住宿：.*)$',
      multiLine: true,
    ).firstMatch(trip.readAsStringSync())!.group(1)!;
    trip.writeAsStringSync(
      trip.readAsStringSync().replaceFirst(
        '- [ ] 買伴手禮',
        '- [ ] 出門：$title #出門 📅 2027-03-12 ⏰ 2027-03-12 20:00\n- [ ] 買伴手禮',
      ),
    );
    await openDay(tester, dayIndex: 0);
    await openMoveSheetFor(tester, const Key('all-day-item-12'));
    expect(find.textContaining('會一起搬：'), findsOneWidget);
    await tester.tap(find.byKey(const Key('move-day-行程-東京春遊-3-15')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('move-confirm')));
    await waitForSnackBar(tester);
    expect(
      trip.readAsStringSync(),
      contains('- [ ] 出門：$title #出門 📅 2027-03-15 ⏰ 2027-03-15 20:00'),
    );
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

  group('退回待選', () {
    testWidgets('退回既有檔案：3/12 晚餐預設選谷根千散步、有花費提醒、原檔逐字是新檔開頭', (tester) async {
      final yanakaFile = File('${vault.path}/待選行程/谷根千散步.md');
      final original = yanakaFile.readAsStringSync();
      await openDay(tester, dayIndex: 0);
      await openReturnSheetFor(
        tester,
        find.byKey(const Key('timeline-event-9')),
      );

      expect(find.byKey(const Key('return-existing-谷根千散步')), findsOneWidget);
      expect(find.textContaining('有 1 筆花費，退回後不算進旅途合計'), findsOneWidget);
      expect(find.byKey(const Key('return-details')), findsOneWidget);

      await tester.tap(find.byKey(const Key('return-confirm')));
      await waitForSnackBar(tester);

      final updatedYanaka = yanakaFile.readAsStringSync();
      expect(updatedYanaka.startsWith(original), isTrue);
      expect(updatedYanaka, contains('2027/03/12 退回時的說明'));
      expect(updatedYanaka, contains('河童橋道具街附近的拉麵'));
      final tripText = File('${vault.path}/行程-東京春遊.md').readAsStringSync();
      expect(tripText, isNot(contains('晚餐 [[景點-東京#阿美橫町]]')));
      expect(find.textContaining('已退回待選：谷根千散步'), findsOneWidget);
    });

    testWidgets('建立新檔案：3/13 的 teamLab 建檔後在待選頁未分區看得到', (tester) async {
      await openDay(tester, dayIndex: 1);
      await openReturnSheetFor(tester, find.textContaining('teamLab 預約入場'));

      expect(find.textContaining('建立新檔案：待選行程/teamLab 預約入場.md'), findsOneWidget);
      await tester.tap(find.byKey(const Key('return-confirm')));
      await waitForSnackBar(tester);

      final created = File('${vault.path}/待選行程/teamLab 預約入場.md');
      expect(created.existsSync(), isTrue);
      expect(created.readAsStringSync(), contains('- **teamLab 預約入場**'));

      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            syncVaultOverride,
            settingsProvider.overrideWith(() => _FakeSettings(vault.path)),
            builtInSchemaSourceProvider.overrideWith(
              (ref) async => schemaSource,
            ),
          ],
          child: MaterialApp(
            builder: legacyMaterialBridge,
            home: const WishlistScreen(),
          ),
        ),
      );
      await settle(tester);
      expect(find.byKey(const Key('wishlist-region-未分區')), findsOneWidget);
      expect(
        find.byKey(const Key('wishlist-trip-teamLab 預約入場')),
        findsOneWidget,
      );
    });

    testWidgets('沒有待選資料夾：面板顯示完整預設路徑，確認後建立', (tester) async {
      Directory('${vault.path}/待選行程').deleteSync(recursive: true);
      await openDay(tester, dayIndex: 1);
      await openReturnSheetFor(tester, find.textContaining('teamLab 預約入場'));

      expect(find.textContaining('建立新檔案：待選行程/teamLab 預約入場.md'), findsOneWidget);
      await tester.tap(find.byKey(const Key('return-confirm')));
      await waitForSnackBar(tester);

      expect(File('${vault.path}/待選行程/teamLab 預約入場.md').existsSync(), isTrue);
    });

    testWidgets('換資料夾：路徑跟著變，且 wishlistFolderProvider 存成新的值', (tester) async {
      File('${vault.path}/候選清單/備忘.md')
        ..createSync(recursive: true)
        ..writeAsStringSync('# 備忘\n');
      await openDay(tester, dayIndex: 1);
      await openReturnSheetFor(tester, find.textContaining('teamLab 預約入場'));

      await tester.tap(find.byKey(const Key('return-pick-folder')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('wishlist-folder-候選清單')));
      await tester.pumpAndSettle();

      expect(find.textContaining('建立新檔案：候選清單/teamLab 預約入場.md'), findsOneWidget);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(DayScreen)),
      );
      expect(container.read(wishlistFolderProvider).value, '候選清單');
    });
  });
}

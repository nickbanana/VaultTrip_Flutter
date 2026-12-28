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

import 'support/fakes.dart';
import 'support/sync_vault.dart';

const _tripPath = '行程-東京春遊.md';
const _extraPath = '行程-0316加碼一天.md';

void main() {
  const sample = 'docs/sample-trip';
  late Directory vault;

  File file(String path) => File('${vault.path}/$path');

  setUp(() async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    vault = await Directory.systemTemp.createTemp('vault_trip_pick_one_ui');
    addTearDown(() => vault.delete(recursive: true));
    for (final f in Directory(sample).listSync().whereType<File>()) {
      f.copySync('${vault.path}/${f.uri.pathSegments.last}');
    }
  });

  /// 開 3/14（[day] 是在東京春遊裡的第幾天）
  Future<void> openDay(WidgetTester tester, {int day = 2}) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final note =
        SchemaParser(builtInSchema).parse(
              filePath: _tripPath,
              content: file(_tripPath).readAsStringSync(),
            )
            as ItineraryNote;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          syncVaultOverride,
          settingsProvider.overrideWith(() => FakeSettings(vault.path)),
          builtInSchemaSourceProvider.overrideWith(
            (ref) async => builtInSchemaSource,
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

  Future<void> openMenu(WidgetTester tester, String key) async {
    await waitFor(tester, find.byKey(Key(key)));
    await tester.ensureVisible(find.byKey(Key(key)));
    await tester.tap(find.byKey(Key(key)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('item-view-more')));
    await tester.pumpAndSettle();
  }

  Future<void> openSheet(WidgetTester tester) async {
    await openDay(tester);
    await openMenu(tester, 'timeline-event-0');
    await tester.tap(find.byKey(const Key('item-view-pick-one')));
    await waitFor(tester, find.byKey(const Key('pick-one-confirm')));
    await tester.pumpAndSettle();
  }

  bool checked(WidgetTester tester, int i) =>
      tester.widget<CheckboxListTile>(find.byKey(Key('pick-one-$i'))).value!;

  testWidgets('選 3/14 的築地：3/16 那份筆記的拿掉，3/14 不動', (tester) async {
    final trip = file(_tripPath).readAsStringSync();
    final extra = file(_extraPath).readAsStringSync();
    await openSheet(tester);
    expect(find.text('就選這天：築地場外市場'), findsOneWidget);
    expect(find.textContaining('留下：3/14（日）'), findsOneWidget);
    expect(find.text('3/16（二） 10:00-11:30'), findsOneWidget);
    expect(checked(tester, 0), isTrue);

    final confirm = tester.widget<FilledButton>(
      find.byKey(const Key('pick-one-confirm')),
    );
    confirm.onPressed!();
    confirm.onPressed!();
    await waitFor(tester, find.byType(SnackBar));
    expect(find.text('已從 3/16 拿掉'), findsOneWidget);
    expect(file(_tripPath).readAsStringSync(), trip);
    final after = file(_extraPath).readAsStringSync();
    expect(after, isNot(contains('築地')));
    expect(after, contains('- 13:00 午餐，順路逛街'));
    expect(extra, contains('築地'));
    expect(Directory('${vault.path}/.vault_trip/backups').existsSync(), isTrue);
  });

  testWidgets('沒寫擇一的項目沒有這個選項', (tester) async {
    await openDay(tester);
    await openMenu(tester, 'timeline-event-3');
    expect(find.byKey(const Key('item-view-move-day')), findsOneWidget);
    expect(find.byKey(const Key('item-view-pick-one')), findsNothing);
  });

  testWidgets('別天的已經拿掉：沒有這個選項', (tester) async {
    final f = file(_extraPath);
    f.writeAsStringSync(f.readAsStringSync().replaceAll('擇一', ''));
    await openDay(tester);
    await openMenu(tester, 'timeline-event-0');
    expect(find.byKey(const Key('item-view-pick-one')), findsNothing);
  });

  testWidgets('有花費的預設不勾並提醒；全部沒勾不能按', (tester) async {
    final f = file(_extraPath);
    f.writeAsStringSync(
      f.readAsStringSync().replaceFirst('起不起得來', '起不起得來\n  - 花費：900 海鮮丼'),
    );
    await openSheet(tester);
    expect(checked(tester, 0), isFalse);
    expect(find.textContaining('有 1 筆花費'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('pick-one-confirm')))
          .onPressed,
      isNull,
    );
    await tester.tap(find.byKey(const Key('pick-one-0')));
    await tester.pumpAndSettle();
    expect(find.text('拿掉其他天的 1 項'), findsOneWidget);
  });

  testWidgets('面板開著時，要留的那天在別處被改掉：別天的不刪', (tester) async {
    final extra = file(_extraPath).readAsStringSync();
    await openSheet(tester);
    final f = file(_tripPath);
    f.writeAsStringSync(
      f.readAsStringSync().replaceFirst('[[景點-東京#築地場外市場]]', '睡到自然醒'),
    );
    await tester.tap(find.byKey(const Key('pick-one-confirm')));
    await waitFor(tester, find.byType(SnackBar));
    expect(find.textContaining('已重新載入'), findsOneWidget);
    expect(file(_extraPath).readAsStringSync(), extra);
  });

  testWidgets('全日項目也有「就選這天」', (tester) async {
    for (final path in [_tripPath, _extraPath]) {
      final f = file(path);
      f.writeAsStringSync(
        f
            .readAsStringSync()
            .replaceFirst('9:30–11:00 [[景點-東京#築', '[[景點-東京#築')
            .replaceFirst('10:00-11:30 [[景點-東京#築', '[[景點-東京#築'),
      );
    }
    await openDay(tester);
    // 點左邊緣：標題是連結，點到會開景點
    await waitFor(tester, find.byKey(const Key('all-day-item-0')));
    final box = tester.getRect(find.byKey(const Key('all-day-item-0')));
    await tester.tapAt(box.bottomRight - const Offset(4, 4));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('item-view-more')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('item-view-pick-one')), findsOneWidget);
  });
}

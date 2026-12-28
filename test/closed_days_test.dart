import 'support/l10n.dart';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/services/itinerary/closed_days.dart';
import 'package:vault_trip/services/itinerary/day_places.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';
import 'package:vault_trip/views/itinerary/day_screen.dart';

import 'support/fakes.dart';
import 'support/sync_vault.dart';

/// 公休日提醒：範例的築地場外市場寫了 `公休：週日`
void main() {
  const sample = 'docs/sample-trip';
  final schema = builtInSchema;
  final parser = SchemaParser(schema);

  group('parseClosedWeekdays', () {
    test('各種寫法', () {
      expect(parseClosedWeekdays('週一'), {1});
      expect(parseClosedWeekdays('每週一'), {1});
      expect(parseClosedWeekdays('周日'), {7});
      expect(parseClosedWeekdays('星期二、星期四'), {2, 4});
      expect(parseClosedWeekdays('週一、四'), {1, 4});
      expect(parseClosedWeekdays('週一,週四'), {1, 4});
      expect(parseClosedWeekdays('週六日'), {6, 7});
      expect(parseClosedWeekdays('禮拜天'), {7});
      expect(parseClosedWeekdays('週末'), {6, 7});
    });

    test('認不得的不報', () {
      expect(parseClosedWeekdays(null), isEmpty);
      expect(parseClosedWeekdays(''), isEmpty);
      expect(parseClosedWeekdays('不定休'), isEmpty);
      expect(parseClosedWeekdays('過年'), isEmpty);
    });
  });

  test('範例：築地場外市場 3/14（日）公休、3/16（二）不會', () {
    final itinerary =
        parser.parse(
              filePath: '行程-東京春遊.md',
              content: File('$sample/行程-東京春遊.md').readAsStringSync(),
            )
            as ItineraryNote;
    final places = parser.parse(
      filePath: '景點-東京.md',
      content: File('$sample/景點-東京.md').readAsStringSync(),
    );
    final index = VaultLinkIndex(filePaths: ['景點-東京.md', '行程-東京春遊.md']);
    final days = (itinerary.data['📋 行程概要'] as List)
        .cast<Map<String, dynamic>>();
    final onDay = placesOnDay(
      body: DayBody.parse(days[2][SchemaParser.itemContentKey] as String),
      notes: [places, itinerary],
      schema: schema,
      index: index,
    );
    expect(closedPlacesOn(DateTime(2027, 3, 14), onDay).map((p) => p.name), [
      '築地場外市場',
    ]);
    expect(closedPlacesOn(DateTime(2027, 3, 16), onDay), isEmpty);
    expect(closedPlacesOn(DateTime(2027, 3, 13), onDay), isEmpty);
  });

  group('單日頁', () {
    late Directory vault;

    setUp(() async {
      vault = await Directory.systemTemp.createTemp('vault_trip_closed');
      addTearDown(() => vault.delete(recursive: true));
      for (final f in Directory(sample).listSync().whereType<File>()) {
        f.copySync('${vault.path}/${f.uri.pathSegments.last}');
      }
    });

    Future<void> openDay(WidgetTester tester, int index) async {
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final note = parser.parse(
        filePath: '行程-東京春遊.md',
        content: File('${vault.path}/行程-東京春遊.md').readAsStringSync(),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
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
            home: DayScreen(
              note: note as ItineraryNote,
              section: '📋 行程概要',
              index: index,
            ),
          ),
        ),
      );
      await settle(tester);
    }

    testWidgets('3/14（日）警告築地場外市場週日公休', (tester) async {
      await openDay(tester, 2);
      expect(find.byKey(const Key('day-closed-box')), findsOneWidget);
      expect(find.text('築地場外市場週日公休'), findsOneWidget);
      // 排在最上面：住宿、交通卡片之前
      expect(
        tester.getRect(find.byKey(const Key('day-closed-box'))).bottom,
        lessThanOrEqualTo(
          tester.getRect(find.byKey(const Key('day-stay-box'))).top,
        ),
      );
    });

    testWidgets('3/12 沒有公休的景點，不顯示', (tester) async {
      await openDay(tester, 0);
      expect(find.byKey(const Key('day-closed-box')), findsNothing);
    });
  });
}

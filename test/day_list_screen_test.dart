import 'support/l10n.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';
import 'package:vault_trip/views/itinerary/day_screen.dart';
import 'package:vault_trip/views/itinerary/itinerary_detail_screen.dart';
import 'package:vault_trip/views/itinerary/itinerary_list_screen.dart';
import 'package:vault_trip/views/itinerary/reschedule_actions.dart';
import 'package:vault_trip/views/itinerary/shopping_list_screen.dart';
import 'package:vault_trip/views/itinerary/show_mode_screen.dart';
import 'package:vault_trip/views/location/location_detail_screen.dart';

import 'regressions/screen_harness.dart';
import 'support/fakes.dart';
import 'support/sync_vault.dart';

String _trip(List<int> days, {String item = '早餐', String extra = ''}) =>
    '## 📋 行程概要\n\n'
    '${[for (final d in days) '### 📆 2027/02/${'$d'.padLeft(2, '0')}（日）\n\n- 09:00 $item$d\n'].join('\n')}'
    '\n$extra';

const _stay = '## 🛏️ 住宿\n\n- 箱根飯店\n  - 入住：2027-02-21\n  - 退房：2027-02-23\n';
const _todo = '## ✅ 待辦事項\n\n- [ ] 買票 📅 2027-02-22\n';

void main() {
  late Vault vault;
  setUp(() => vault = Vault.create());

  Key row(String path, [int i = 0]) => Key('day-list-$path-📋 行程概要-$i');

  String dayTitle(WidgetTester tester) =>
      tester.widget<Text>(find.byKey(const Key('day-screen-title'))).data!;

  testWidgets('點一次就到單日頁；多天的標題進整份', (tester) async {
    vault.write('一天.md', _trip([20]));
    vault.write('箱根.md', _trip([21, 22]));
    await vault.pump(tester, const ItineraryListScreen());
    expect(find.text('早餐20'), findsOneWidget);
    expect(find.byKey(const Key('day-list-note-一天.md')), findsNothing);
    expect(find.text('共 2 天行程'), findsOneWidget);

    await tester.tap(find.byKey(row('箱根.md', 1)));
    await settle(tester);
    expect(find.byType(DayScreen), findsOneWidget);
    expect(dayTitle(tester), startsWith('2/22'));

    // 單日頁也能進整份
    await tester.tap(find.byKey(const Key('day-zoom')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('day-whole-note')));
    await settle(tester);
    expect(find.byType(ItineraryDetailScreen), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    await tester.binding.handlePopRoute();
    await settle(tester);

    await tester.tap(find.byKey(const Key('day-list-note-箱根.md')));
    await settle(tester);
    expect(find.byType(ItineraryDetailScreen), findsOneWidget);
  });

  testWidgets('一天一份的筆記名稱在日期下面、項目上面，不會被截斷', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    const name = 'Day3 淺草寺與上野公園一日散步加晴空塔看夜景';
    vault.write('$name.md', _trip([20]));
    vault.write('箱根.md', _trip([21, 22]));
    await vault.pump(tester, const ItineraryListScreen());

    final title = find.text(name);
    expect(title, findsOneWidget);
    expect(
      tester.renderObject<RenderParagraph>(title).didExceedMaxLines,
      isFalse,
    );
    final date = find.textContaining('2/20', findRichText: true);
    expect(
      tester.getTopLeft(title).dy,
      greaterThanOrEqualTo(tester.getBottomLeft(date).dy),
    );
    expect(
      tester.getTopLeft(find.text('早餐20')).dy,
      greaterThanOrEqualTo(tester.getBottomLeft(title).dy),
    );
    // 寫了好幾天的筆記，名稱只在自己的標題
    expect(find.text('箱根'), findsOneWidget);
  });

  testWidgets('認不出日期的筆記仍進得去；旅途花費在清單最上面', (tester) async {
    vault.write('壞的.md', _trip([31]));
    vault.write(
      '一天.md',
      _trip([
        20,
      ]).replaceFirst('- 09:00 早餐20\n', '- 09:00 早餐20\n  - 花費：500 飯糰\n'),
    );
    await vault.pump(tester, const ItineraryListScreen());
    expect(find.byKey(const Key('trip-expense-card')), findsOneWidget);
    expect(find.text('認不出日期的行程'), findsOneWidget);
    await tester.tap(find.byKey(const Key('day-list-note-壞的.md')));
    await settle(tester);
    expect(find.byType(ItineraryDetailScreen), findsOneWidget);
    expect(find.byKey(const Key('trip-expense-card')), findsNothing);
  });

  testWidgets('旅途期間捲到今天並標示', (tester) async {
    tester.view.physicalSize = const Size(400, 600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    for (var d = 1; d <= 28; d++) {
      vault.write('${'$d'.padLeft(2, '0')}.md', _trip([d]));
    }
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...vault.overrides,
          postponeClockProvider.overrideWithValue(
            () => DateTime(2027, 2, 20, 9),
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: testLocalizationsDelegates,
          supportedLocales: const [Locale('zh', 'TW')],
          locale: testLocale,

          builder: legacyMaterialBridge,
          home: const ItineraryListScreen(),
        ),
      ),
    );
    await settle(tester);
    final today = find.textContaining('今天', findRichText: true);
    expect(today, findsOneWidget);
    final y = tester.getCenter(today).dy;
    expect(y, inInclusiveRange(56, 600));

    // 自己捲開之後重新載入：停在原本的位置，不再跳回今天
    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, 3000),
    );
    await tester.pumpAndSettle();
    expect(find.text('早餐1').hitTestable(), findsOneWidget);
    containerOf(
      tester,
      ItineraryListScreen,
    ).read(parsedNotesProvider.notifier).updateNotes();
    await settle(tester, 10);
    expect(find.text('早餐1').hitTestable(), findsOneWidget);
  });

  testWidgets('住宿與待辦寫在別份筆記：單日頁看得到，勾選寫回那一份', (tester) async {
    vault.write('21.md', _trip([21], extra: '$_todo\n$_stay'));
    vault.write('22.md', _trip([22]));
    await vault.pump(
      tester,
      DayScreen(
        note: itineraryOf(_trip([22]), '22.md'),
        section: '📋 行程概要',
        index: 0,
      ),
    );
    expect(find.byKey(const Key('day-stay-name-0')), findsOneWidget);
    await tester.tap(find.byKey(const Key('day-todo-check-0')));
    await settle(tester, 10);
    expect(vault.read('21.md'), contains('- [x] 買票'));
    expect(vault.read('22.md'), _trip([22]));
  });

  testWidgets('代購選整個區域：地點寫成連到清單的連結', (tester) async {
    vault.write('代購清單.md', '## 🛍️ 購物/代購事項\n');
    vault.write('景點-箱根.md', '## 🏨 住宿\n\n### 甲\n- 備註：\n');
    await vault.pump(tester, const ShoppingListScreen());
    await tester.tap(find.byKey(const Key('shopping-add')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('shopping-name')), '馬克杯');
    await tester.ensureVisible(find.byKey(const Key('shopping-pick-place')));
    await tester.tap(find.byKey(const Key('shopping-pick-place')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('place-list-景點-箱根')));
    await settle(tester);
    await tester.ensureVisible(find.byKey(const Key('shopping-save')));
    await tester.tap(find.byKey(const Key('shopping-save')));
    await settle(tester, 10);
    expect(vault.read('代購清單.md'), contains('  - 地點：[[景點-箱根]]'));
  });

  testWidgets('單日頁「其他資訊」展開後，短的內容靠左', (tester) async {
    final content = _trip([22], extra: '## 🛍️ 購物/代購事項\n\n- [ ] 筆\n');
    vault.write('22.md', content);
    await vault.pump(
      tester,
      DayScreen(
        note: itineraryOf(content, '22.md'),
        section: '📋 行程概要',
        index: 0,
      ),
    );
    await tester.tap(find.text('其他資訊'));
    await tester.pumpAndSettle();
    final title = tester.getTopLeft(find.text('其他資訊')).dx;
    final section = find.byKey(const Key('day-section-other-0'));
    final heading = find.descendant(
      of: section,
      matching: find.text('🛍️ 購物/代購事項'),
    );
    expect(tester.getTopLeft(heading).dx, closeTo(title, 1));
  });

  testWidgets('今晚住宿：名稱、地址與說明裡的連結顯示名稱、點得開', (tester) async {
    useFakeGoogleMaps();
    final content = _trip(
      [22],
      extra:
          '## 🛏️ 住宿\n\n- [[景點-箱根#甲]]（含早餐）\n  - 入住：2027-02-22\n'
          '  - 地址：[[景點-箱根#甲|甲的地址]]\n  - 附近有 [[景點-箱根#乙]]\n'
          '  - 櫃檯 24 小時\n',
    );
    vault.write('22.md', content);
    vault.write('景點-箱根.md', '## 🏨 住宿\n\n### 甲\n- 備註：\n\n### 乙\n- 備註：\n');
    await vault.pump(
      tester,
      DayScreen(
        note: itineraryOf(content, '22.md'),
        section: '📋 行程概要',
        index: 0,
      ),
    );
    final box = find.byKey(const Key('day-stay-box'));
    expect(
      find.descendant(
        of: box,
        matching: find.textContaining('[[', findRichText: true),
      ),
      findsNothing,
    );
    expect(find.text('櫃檯 24 小時'), findsWidgets);
    for (final text in ['甲的地址', '乙']) {
      await tester.tapOnText(
        find.textRange.ofSubstring(text, descendentOf: box),
      );
      await settle(tester);
      expect(find.byType(LocationDetailScreen), findsOneWidget, reason: text);
      await tester.binding.handlePopRoute();
      await settle(tester);
    }
    await tester.tapOnText(
      find.textRange.ofSubstring(
        '甲',
        descendentOf: find.byKey(const Key('day-stay-name-0')),
      ),
    );
    await settle(tester);
    expect(find.byType(LocationDetailScreen), findsOneWidget);
  });

  testWidgets('出示模式：沒有地址的景點，點名稱也能全螢幕放大', (tester) async {
    const content = '## 📋 行程概要\n\n### 📆 2027/02/22（一）\n\n- [[景點-箱根#甲]]\n';
    vault.write('22.md', content);
    vault.write('景點-箱根.md', '## 🏨 住宿\n\n### 甲\n- 備註：\n');
    final note = itineraryOf(content, '22.md');
    await vault.pump(
      tester,
      ShowModeScreen(
        note: note,
        schema: builtInSchema,
        dayItem: (note.data['📋 行程概要'] as List).single as Map<String, dynamic>,
      ),
    );
    // 點在名稱右邊的空白也可以
    final title = tester.getRect(find.byKey(const Key('show-title-0')));
    await tester.tapAt(title.centerRight - const Offset(8, 0));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const Key('show-full-text'))).data,
      '甲',
    );
    await tester.tap(find.byKey(const Key('show-full')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('show-title-0')), findsOneWidget);
  });
}

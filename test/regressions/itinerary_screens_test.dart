import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/item_views.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/search_provider.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/services/itinerary/expenses.dart';
import 'package:vault_trip/services/itinerary/note_shopping.dart';
import 'package:vault_trip/services/itinerary/note_stays.dart';
import 'package:vault_trip/services/itinerary/place_reference.dart';
import 'package:vault_trip/services/itinerary/shopping_migration.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';
import 'package:vault_trip/services/wikilink/wikilink_resolver.dart';
import 'package:vault_trip/views/itinerary/day_screen.dart';
import 'package:vault_trip/views/itinerary/itinerary_detail_screen.dart';
import 'package:vault_trip/views/itinerary/itinerary_list_screen.dart';
import 'package:vault_trip/views/itinerary/shopping_list_screen.dart';
import 'package:vault_trip/views/location/location_detail_screen.dart';
import 'package:vault_trip/views/location/location_list_screen.dart';
import 'package:vault_trip/views/search/search_screen.dart';
import 'package:vault_trip/widgets/itinerary/day_shopping_box.dart';
import 'package:vault_trip/widgets/itinerary/day_stay_box.dart';
import 'package:vault_trip/widgets/itinerary/day_timeline.dart';
import 'package:vault_trip/widgets/itinerary/shopping_migration_sheet.dart';
import 'package:vault_trip/widgets/itinerary/todo_edit_sheet.dart';
import 'package:vault_trip/widgets/itinerary/trip_expense_card.dart';
import 'package:vault_trip/widgets/map/location_map_widget.dart';
import 'package:vault_trip/widgets/markdown/open_wikilink.dart';

import '../support/fakes.dart';
import '../support/sync_vault.dart';
import 'screen_harness.dart';

void main() {
  const section = '📋 行程概要';
  const day = '# 行程\n\n## 📋 行程概要\n\n### 📆 2099/10/18（日）\n- 09:00-10:00 早餐\n';
  late Vault vault;
  late List<String> launched;

  setUp(() {
    vault = Vault.create();
    launched = [];
    final messenger = TestWidgetsFlutterBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/url_launcher'),
      (call) async {
        if (call.method == 'launch') {
          launched.add((call.arguments as Map)['url'] as String);
        }
        return true;
      },
    );
    messenger.setMockMethodCallHandler(
      SystemChannels.platform_views,
      (call) async => call.method == 'create' ? 0 : null,
    );
    for (var i = 0; i < 10; i++) {
      messenger.setMockMethodCallHandler(
        MethodChannel('plugins.flutter.io/google_maps_$i'),
        (call) async => null,
      );
    }
  });

  group('單日頁', () {
    String title(WidgetTester tester) =>
        tester.widget<Text>(find.byKey(const Key('day-screen-title'))).data!;

    testWidgets('同步進來較早的一天、或少了一天，仍停在原本那天', (tester) async {
      const head = '# 行程\n\n## 📋 行程概要\n\n';
      String d(int n, String w) => '### 📆 2025/10/$n（$w）\n- 09:00 $n 日\n\n';
      final (d17, d18, d19, d20) = (
        d(17, '五'),
        d(18, '六'),
        d(19, '日'),
        d(20, '一'),
      );
      vault.write('trip.md', '$head$d18$d19$d20');
      await vault.pump(
        tester,
        DayScreen(
          note: itineraryOf('$head$d18$d19$d20'),
          section: section,
          index: 1,
        ),
      );
      expect(title(tester), contains('10/19'));
      for (final next in ['$head$d17$d18$d19$d20', '$head$d19$d20']) {
        vault.write('trip.md', next);
        unawaited(
          containerOf(
            tester,
            DayScreen,
          ).read(parsedNotesProvider.notifier).updateNotes(),
        );
        await settle(tester);
        expect(title(tester), contains('10/19'));
        expect(find.textContaining('19 日'), findsWidgets);
      }
      // 之後仍然可以換天
      await tester.tap(find.byKey(const Key('day-next')));
      await settle(tester);
      expect(title(tester), contains('10/20'));
    });

    testWidgets('儲存中按返回，寫好後畫面仍會更新', (tester) async {
      vault.write('trip.md', day);
      await vault.pump(
        tester,
        DayScreen(note: itineraryOf(day), section: section, index: 0),
      );
      await tester.tap(find.byKey(const Key('timeline-event-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('item-view-edit')));
      await settle(tester);
      await tester.enterText(find.byKey(const Key('item-edit-title')), '早餐吃飯糰');
      await tester.pump();
      vault.storage.writeGate = Completer();
      await tester.tap(find.byTooltip('儲存'));
      await settle(tester);
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.byKey(const Key('item-edit-title')), findsNothing);
      vault.storage.writeGate!.complete();
      await settle(tester, 10);
      expect(vault.read('trip.md'), contains('早餐吃飯糰'));
      expect(find.textContaining('早餐吃飯糰'), findsWidgets);
    });

    testWidgets('出門提醒寫入失敗時說失敗，不說已加入', (tester) async {
      vault.write('trip.md', day);
      await vault.pump(
        tester,
        DayScreen(note: itineraryOf(day), section: section, index: 0),
      );
      await tester.tap(find.byKey(const Key('timeline-event-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('item-view-add-departure')));
      await settle(tester);
      vault.storage.failWrite = true;
      await tester.tap(find.byKey(const Key('departure-lead-30')));
      await settle(tester, 10);
      expect(find.text('已加入出門提醒待辦'), findsNothing);
      expect(find.textContaining('儲存失敗'), findsOneWidget);
    });
  });

  testWidgets('編輯空的航班區塊，說明文字不提「這一天」', (tester) async {
    const content = '$day\n## ✈️ 航班資訊\n\n## 📎 備註\n\n手寫\n';
    vault.write('trip.md', content);
    await vault.pump(tester, ItineraryDetailScreen(note: itineraryOf(content)));
    await tester.tap(find.byTooltip('編輯 ✈️ 航班資訊'));
    await settle(tester);
    expect(find.textContaining('這一天'), findsNothing);
    expect(find.textContaining('這個區塊還沒有內容'), findsOneWidget);
  });

  testWidgets('採用了子方案，行程頁只畫那個子方案', (tester) async {
    const content =
        '- Plan A：x\n- [x] Plan B：y\n  - [x] Plan B1：z\n    - 10:00 甲\n'
        '  - Plan B2：w\n    - 14:00 乙\n';
    await vault.pump(
      tester,
      const Scaffold(
        body: SingleChildScrollView(
          child: DayContent(content: content, sourcePath: 'trip.md'),
        ),
      ),
    );
    expect(find.byKey(const Key('timeline-grid')), findsOneWidget);
    expect(find.textContaining('乙', findRichText: true), findsNothing);
  });

  group('清單頁沒有對應的筆記時說明原因', () {
    testWidgets('只有景點清單：行程導覽', (tester) async {
      vault.write('景點.md', '# 清單\n\n## 🏨 住宿\n\n### 甲\n- 備註：\n');
      await vault.pump(tester, const ItineraryListScreen());
      expect(find.textContaining('沒有找到行程筆記'), findsOneWidget);
    });

    testWidgets('只有行程：景點導覽', (tester) async {
      vault.write('trip.md', day);
      await vault.pump(tester, const LocationListScreen());
      expect(find.textContaining('沒有找到景點筆記'), findsOneWidget);
    });
  });

  testWidgets('自訂 schema 把日子分在兩個區塊：天數全部加總', (tester) async {
    final custom = builtInSchemaSource.replaceFirst(
      '      - heading: "✅ 待辦事項"',
      '      - heading: "大阪"\n        items: day_item\n'
          '      - heading: "✅ 待辦事項"',
    );
    expect(custom, isNot(builtInSchemaSource));
    vault.write('schema.yml', custom);
    String d(int n) => '### 📆 2099/10/$n（日）\n- 早餐\n\n';
    vault.write(
      'trip.md',
      '# 行程\n\n## $section\n\n${d(1)}${d(2)}${d(3)}## 大阪\n\n${d(4)}${d(5)}',
    );
    await vault.pump(tester, const ItineraryListScreen());
    expect(find.textContaining('5 天'), findsOneWidget);
  });

  testWidgets('從代購面板新增景點後，自動連到那個景點', (tester) async {
    vault.write('代購清單.md', '# 代購清單\n\n## 🛍️ 購物/代購事項\n');
    vault.write('景點.md', '# 景點\n\n## 🏨 住宿\n\n### 甲\n- 備註：\n\n## 📝 備註\n');
    await vault.pump(tester, const ShoppingListScreen());
    await tester.tap(find.byKey(const Key('shopping-add')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('shopping-name')), '人形燒');
    await tester.ensureVisible(find.byKey(const Key('shopping-add-place')));
    await tester.tap(find.byKey(const Key('shopping-add-place')));
    await settle(tester);
    await tester.enterText(find.widgetWithText(TextField, '名稱（必填）'), '新店');
    final save = find.widgetWithText(FilledButton, '儲存').last;
    await tester.ensureVisible(save);
    await tester.tap(save);
    await settle(tester, 15);
    expect(vault.read('景點.md'), contains('### 新店'));
    expect(find.byKey(const Key('shopping-place-chip-新店')), findsOneWidget);
  });

  testWidgets('Markdown 連結的網址含括號時完整開啟', (tester) async {
    const url = 'https://ja.wikipedia.org/wiki/A_(B)';
    const content = '# 景點\n\n## 🏨 住宿\n\n### 甲\n- 網址：[wiki]($url)\n- 備註：\n';
    vault.write('景點.md', content);
    await vault.pump(
      tester,
      LocationDetailScreen(
        note:
            SchemaParser(
                  builtInSchema,
                ).parse(filePath: '景點.md', content: content)
                as LocationNote,
      ),
    );
    await tester.tap(find.byTooltip('開啟網址'));
    await settle(tester);
    expect(launched, [url]);
  });

  testWidgets('打字後很快清除，不會留下舊的搜尋結果', (tester) async {
    await vault.pump(
      tester,
      const SearchScreen(),
      extra: [searchIndexProvider.overrideWith((ref) async => const [])],
    );
    await tester.enterText(find.byType(TextField), 'abc');
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.byTooltip('清除'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('沒有找到符合的內容'), findsNothing);
  });

  testWidgets('一筆代購有兩個當天會經過的候選景點：只算一筆', (tester) async {
    vault.write('trip.md', day);
    vault.write('景點.md', '# 景點\n\n## 🏨 住宿\n\n### 甲\n- 備註：\n\n### 乙\n- 備註：\n');
    vault.write(
      '代購清單.md',
      '# 代購清單\n\n## 🛍️ 購物/代購事項\n- [ ] 鉛筆\n'
          '  - 地點：[[景點#甲]]、[[景點#乙]]\n',
    );
    await vault.pump(
      tester,
      Scaffold(
        body: DayShoppingBox(
          body: DayBody.parse('- 09:00 [[景點#甲]]\n- 11:00 [[景點#乙]]\n'),
        ),
      ),
    );
    expect(find.textContaining('（1）'), findsOneWidget);
    expect(find.textContaining('鉛筆'), findsOneWidget);
    expect(find.textContaining('甲、乙'), findsOneWidget);
  });

  testWidgets('取消期限依標明的時區判斷過了沒', (tester) async {
    final stays = collectStays([
      itineraryOf(
        '$day\n## 🛏️ 住宿\n- 旅店\n  - 入住：2027-03-12 15:00\n'
        '  - 取消期限：2027-03-10 18:00 JST\n',
      ),
    ], builtInSchema).toList();
    // 18:00 JST = 09:00 UTC，與執行測試的電腦時區無關
    for (final (minute, closed) in [(59, false), (0, true)]) {
      await vault.pump(
        tester,
        Scaffold(
          key: ValueKey(minute),
          body: DayStayBox(
            stays: stays,
            now: DateTime.utc(2027, 3, 10, closed ? 9 : 8, minute).toLocal(),
          ),
        ),
      );
      final text = tester
          .widget<SelectableText>(find.byKey(const Key('day-stay-cancel-0')))
          .data;
      expect(text!.contains('（已過）'), closed);
    }
  });

  testWidgets('兩份行程標題相同，搬代購的面板每筆只列一次', (tester) async {
    ItineraryNote note(String path, String item) =>
        itineraryOf('$day\n## 🛍️ 購物/代購事項\n- [ ] $item\n', path);
    final candidates = findMovableShopping(
      collectShopping([
        note('a/行程.md', '甲物'),
        note('b/行程.md', '乙物'),
      ], builtInSchema),
    );
    await vault.pump(
      tester,
      launcher(
        (context, _) => showShoppingMigrationSheet(
          context,
          candidates: candidates,
          targetLabel: '代購',
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.byType(CheckboxListTile), findsNWidgets(2));
    await tester.tap(find.byKey(const Key('shopping-migrate-all-0')));
    await tester.pump();
    expect(find.text('搬入（1）'), findsOneWidget);
  });

  testWidgets('換提醒的時區後，拿掉「已加到手機鬧鐘」的訊息', (tester) async {
    await vault.pump(
      tester,
      launcher(
        (context, _) => showTodoEditSheet(
          context,
          text: 'x',
          reminder: DateTime.now().add(const Duration(hours: 5)),
          onPhoneAlarm: (_, _, _) async => '已送出',
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('todo-reminder-alarm')));
    await tester.pumpAndSettle();
    expect(find.text('已送出'), findsOneWidget);
    await tester.tap(find.byKey(const Key('todo-reminder-zone-JST')));
    await tester.pumpAndSettle();
    expect(find.text('已送出'), findsNothing);
  });

  testWidgets('整趟只有 0 元的分類花費，展開卡片不會出錯', (tester) async {
    final days = tripExpenses([
      itineraryOf('$day- 花費：0 午餐 #餐飲\n'),
    ], builtInSchema);
    await vault.pump(
      tester,
      Scaffold(
        body: TripExpenseCard(
          days: days,
          schema: builtInSchema.dayItem.expenses,
        ),
      ),
    );
    await tester.tap(find.byType(ExpansionTile));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('名稱含冒號的景點：導航與地圖對準都找得到', (tester) async {
    const name = 'Cafe: Tokyo';
    const content =
        '# 景點\n\n## 🏨 住宿\n\n### 甲\n- 經緯度：35.0, 139.0\n- 備註：\n\n'
        '### $name\n- 經緯度：35.5, 139.5\n- 備註：\n';
    vault.write('景點.md', content);
    final link = buildPlaceWikilink(
      filePath: '景點.md',
      name: name,
      index: VaultLinkIndex(filePaths: ['景點.md']),
    );
    final target = parseLinktext(link.substring(2, link.length - 2));
    await vault.pump(
      tester,
      launcher(
        (context, _) => openPlaceDirections(context, target, sourcePath: null),
      ),
    );
    await tester.tap(find.text('go'));
    await settle(tester);
    expect(launched.single, contains('35.5'));

    final note =
        SchemaParser(builtInSchema).parse(filePath: '景點.md', content: content)
            as LocationNote;
    await vault.pump(
      tester,
      Scaffold(
        key: UniqueKey(),
        body: LocationListMapWidget(
          items: [
            for (final data in note.data['🏨 住宿'] as List)
              PlaceItemView(
                builtInSchema.placeItem,
                data as Map<String, dynamic>,
              ),
          ],
          regionName: 'x',
          focusName: placeFocusName(target.subpath),
        ),
      ),
    );
    final camera = tester
        .widget<GoogleMap>(find.byType(GoogleMap))
        .initialCameraPosition;
    expect(camera.target.latitude, 35.5);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 15));
  });
}

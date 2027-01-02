import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/views/itinerary/day_screen.dart';
import 'package:vault_trip/views/location/location_detail_screen.dart';
import 'package:vault_trip/widgets/map/day_route_map.dart';

import 'regressions/screen_harness.dart';
import 'support/fakes.dart';
import 'support/map_view.dart';
import 'support/sync_vault.dart';

const _trip = '行程-東京春遊.md';

Iterable<String> _cameraMoves() => mapCalls
    .where((c) => c.method == 'camera#animate')
    .map((c) => '${c.arguments}');

void main() {
  late Vault vault;
  setUp(() {
    useFakeGoogleMaps();
    vault = sampleVault();
  });

  Future<void> reload(WidgetTester tester) async {
    await containerOf(
      tester,
      DayScreen,
    ).read(parsedNotesProvider.notifier).updateNotes();
    await settle(tester);
  }

  testWidgets('3/12：照時間編號、連線，沒排的上野公園另外標', (tester) async {
    await openMapView(tester, vault, 0);
    expect(pinLabels(tester), {'示範飯店': '1', '淺草寺': '2', '阿美橫町': '3'});
    // 今晚的飯店已經是第 1 站：不另外標，線繞回去
    expect(routeMap(tester).line, hasLength(4));
    expect(routeMap(tester).line.last, routeMap(tester).line.first);
    expect(routeMap(tester).hotels, isEmpty);
    expect(
      [for (final p in routeMap(tester).unscheduled) p.name],
      ['示範青年旅館', '上野公園'],
    );
    expect(statusText(tester), '3 站');
  });

  testWidgets('3/15 換飯店：起點與終點是不同間；點飯店開詳情', (tester) async {
    await openMapView(tester, vault, 3);
    final map = routeMap(tester);
    expect([for (final p in map.hotels) p.name], ['示範飯店', '示範青年旅館']);
    expect(map.line, [for (final p in map.hotels) p.position]);
    expect([for (final p in map.unscheduled) p.name], ['上野公園']);
    expect(statusText(tester), '0 站');
    map.hotels.first.onTap();
    await settle(tester);
    expect(find.byType(LocationDetailScreen), findsOneWidget);
  });

  testWidgets('飯店也連在全日項目：只標飯店，點了選取項目', (tester) async {
    vault.write(
      _trip,
      vault
          .read(_trip)
          .replaceFirst('- 13:30 取行李，前往機場', '- 取行李 [[景點-東京#示範飯店]]'),
    );
    await openMapView(tester, vault, 2);
    final map = routeMap(tester);
    expect([for (final p in map.hotels) p.name], ['示範飯店']);
    expect(map.loose, isEmpty);
    map.hotels.single.onTap();
    await tester.pumpAndSettle();
    expect(routeMap(tester).focus, [map.hotels.single.position]);
  });

  testWidgets('從切換鈕進地圖檢視，再切回時間軸', (tester) async {
    await vault.pump(
      tester,
      DayScreen(
        note: itineraryOf(vault.read(_trip), _trip),
        section: '📋 行程概要',
        index: 0,
      ),
    );
    expect(find.byType(DayRouteMap), findsNothing);
    await tester.tap(find.text('地圖'));
    await tester.pumpAndSettle();
    expect(find.byType(DayRouteMap), findsOneWidget);
    await tester.tap(find.text('時間軸'));
    await tester.pumpAndSettle();
    expect(find.byType(DayRouteMap), findsNothing);
    expect(find.byKey(const Key('day-stay-box')), findsOneWidget);
  });

  testWidgets('換天時是同一張地圖，點換成那一天的', (tester) async {
    await openMapView(tester, vault, 0);
    final before = tester.state(find.byType(DayRouteMap));
    mapCalls.clear();
    await tester.tap(find.byKey(const Key('day-next')));
    await tester.pumpAndSettle();
    expect(tester.state(find.byType(DayRouteMap)), same(before));
    expect(pinLabels(tester).keys, contains('東京晴空塔'));
    expect(_cameraMoves(), isNotEmpty);
  });

  testWidgets('只有時間軸，沒有待辦、住宿、當天地圖、花費卡片', (tester) async {
    await openMapView(tester, vault, 0);
    expect(find.byKey(const Key('timeline-grid')), findsOneWidget);
    for (final key in ['day-todo-box', 'day-stay-box', 'day-map-box']) {
      expect(find.byKey(Key(key)), findsNothing);
    }
    expect(find.text('記一筆'), findsNothing);
  });

  testWidgets('點標記選取對應項目並捲到看得見；點項目讓地圖對準', (tester) async {
    await openMapView(tester, vault, 0);
    tester.view.physicalSize = const Size(411, 700);
    await tester.pumpAndSettle();
    final dinner = routeMap(tester).pins.last;
    dinner.onTap();
    await tester.pumpAndSettle();
    expect(routeMap(tester).focus, [dinner.position]);
    final item = find.textContaining('晚餐');
    final pages = tester.getRect(find.byType(PageView));
    expect(pages.contains(tester.getCenter(item)), isTrue);

    mapCalls.clear();
    dinner.onTap();
    await tester.pumpAndSettle();
    expect(_cameraMoves(), hasLength(1), reason: '再點一次重新對準');
  });

  testWidgets('點項目：第一下對準地圖，不開視窗', (tester) async {
    await openMapView(tester, vault, 0);
    mapCalls.clear();
    await tester.tap(find.textContaining('淺草寺').first);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('item-view-dialog')), findsNothing);
    expect(routeMap(tester).focus, [routeMap(tester).pins[1].position]);
    expect(_cameraMoves(), hasLength(1));
  });

  testWidgets('同一景點去兩次：一個標記寫 1·3，輪流選', (tester) async {
    vault.write(
      _trip,
      '## 📋 行程概要\n\n### 📆 2027/03/12（五）\n'
      '- 09:00-10:00 甲 [[景點-東京#示範飯店]]\n'
      '- 11:00-12:00 乙 [[景點-東京#淺草寺]]\n'
      '- 13:00-14:00 丙 [[景點-東京#示範飯店]]\n',
    );
    await openMapView(tester, vault, 0);
    expect(pinLabels(tester), {'示範飯店': '1·3', '淺草寺': '2'});
    expect(routeMap(tester).line, hasLength(3));
    bool selected(int i) =>
        tester
            .getSemantics(find.byKey(Key('timeline-event-$i')))
            .flagsCollection
            .isSelected
            .toBoolOrNull() ??
        false;
    final handle = tester.ensureSemantics();
    routeMap(tester).pins.first.onTap();
    await tester.pumpAndSettle();
    expect([selected(0), selected(2)], [true, false]);
    routeMap(tester).pins.first.onTap();
    await tester.pumpAndSettle();
    expect([selected(0), selected(2)], [false, true]);
    handle.dispose();
  });

  testWidgets('一個項目來回同一景點，之後又去：每一個項目都輪得到', (tester) async {
    vault.write(
      _trip,
      '## 📋 行程概要\n\n### 📆 2027/03/12（五）\n'
      '- 09:00-10:00 來回\n  - [[景點-東京#示範飯店]]\n'
      '  - [[景點-東京#淺草寺]]\n  - [[景點-東京#示範飯店]]\n'
      '- 11:00 乙 [[景點-東京#淺草寺]]\n- 13:00 丙 [[景點-東京#示範飯店]]\n',
    );
    await openMapView(tester, vault, 0);
    expect(pinLabels(tester)['示範飯店'], '1·3·5');
    routeMap(tester).pins.first.onTap();
    await tester.pumpAndSettle();
    expect(routeMap(tester).focus, hasLength(3));
    routeMap(tester).pins.first.onTap();
    await tester.pumpAndSettle();
    expect(routeMap(tester).focus, hasLength(1), reason: '換到 13:00 那一項');
  });

  testWidgets('拖曳換時間存檔後編號重排，鏡頭不動', (tester) async {
    await openMapView(tester, vault, 0);
    mapCalls.clear();
    // 示範飯店 14:30 → 19:30（每小時 80）
    final hotel = find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('timeline-event-'),
    );
    final drag = await tester.startGesture(tester.getCenter(hotel.at(1)));
    await tester.pump(const Duration(milliseconds: 600));
    await drag.moveBy(const Offset(0, 400));
    await tester.pump();
    await drag.up();
    await settle(tester);
    expect(vault.read(_trip), contains('19:30-20:00 [[景點-東京#示範飯店]]'));
    expect(pinLabels(tester), {'淺草寺': '1', '阿美橫町': '2', '示範飯店': '3'});
    expect(_cameraMoves(), isEmpty);
  });

  testWidgets('加進當天：檔案多一行 wikilink，變成不編號的點', (tester) async {
    await openMapView(tester, vault, 0);
    mapCalls.clear();
    routeMap(tester).unscheduled.last.onTap();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('unscheduled-add')));
    await settle(tester);
    expect(vault.read(_trip), contains('- [[景點-東京#上野公園|上野公園]]'));
    expect([for (final p in routeMap(tester).loose) p.name], ['上野公園']);
    expect([for (final p in routeMap(tester).unscheduled) p.name], ['示範青年旅館']);
    expect(_cameraMoves(), isNotEmpty, reason: '點增加了，重新縮放');
    // 不編號的點：選取對應的全日項目
    routeMap(tester).loose.single.onTap();
    await tester.pumpAndSettle();
    expect(routeMap(tester).focus, hasLength(1));
  });

  testWidgets('沒排的景點可以看詳情', (tester) async {
    await openMapView(tester, vault, 0);
    routeMap(tester).unscheduled.last.onTap();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('unscheduled-details')));
    await settle(tester);
    expect(find.byType(LocationDetailScreen), findsOneWidget);
  });

  testWidgets('切換方案，地圖的點跟著換', (tester) async {
    await openMapView(tester, vault, 1);
    List<String> loose() => [for (final p in routeMap(tester).loose) p.name];
    expect(loose(), isEmpty);
    await tester.tap(find.text('Plan B'));
    await tester.pumpAndSettle();
    expect(loose(), ['阿美橫町']);
    // 選到子方案後標題不在內容裡，標題的景點仍要標
    await tester.tap(find.byKey(const Key('subplan-B1')));
    await tester.pumpAndSettle();
    expect(loose(), ['阿美橫町']);
    routeMap(tester).loose.single.onTap();
    await settle(tester);
    expect(find.byType(LocationDetailScreen), findsOneWidget);
  });

  testWidgets('選取的項目被刪掉：選取清除，不會選到遞補的項目', (tester) async {
    await openMapView(tester, vault, 0);
    routeMap(tester).pins[1].onTap();
    await tester.pumpAndSettle();
    expect(routeMap(tester).focus, isNotEmpty);
    final text = vault.read(_trip);
    final from = text.indexOf('- 15:30-17:30');
    vault.write(_trip, text.replaceRange(from, text.indexOf('- 18:30 晚餐'), ''));
    await reload(tester);
    expect(pinLabels(tester), {'示範飯店': '1', '阿美橫町': '2'});
    expect(routeMap(tester).focus, isEmpty);
  });

  testWidgets('換天清除選取', (tester) async {
    await openMapView(tester, vault, 0);
    routeMap(tester).pins.first.onTap();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('day-next')));
    await tester.pumpAndSettle();
    expect(routeMap(tester).focus, isEmpty);
  });

  testWidgets('3/14：缺座標的築地佔號、不連線，狀態列可以列出來補', (tester) async {
    await openMapView(tester, vault, 2);
    expect(pinLabels(tester), {'東京車站': '2'});
    await tester.tap(find.byKey(const Key('day-status-missing')));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListTile, '築地場外市場'), findsOneWidget);
    expect(find.text('選點'), findsOneWidget);
  });

  testWidgets('當天沒有景點：地圖還在，時間軸照常', (tester) async {
    await openMapView(tester, vault, 3);
    expect(find.byType(DayRouteMap), findsOneWidget);
    expect(routeMap(tester).pins, isEmpty);
    expect(find.byKey(const Key('timeline-grid')), findsOneWidget);
  });

  testWidgets('360x640、字級 2.0：沒有溢出', (tester) async {
    await openMapView(tester, vault, 2);
    tester.view.physicalSize = const Size(360, 640);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('整個旅途沒有座標：顯示提示，時間軸照常', (tester) async {
    vault.write('景點-東京.md', '## 🗺️ 周邊地點\n\n### 淺草寺\n\n- 經緯度：\n');
    await openMapView(tester, vault, 0);
    expect(find.byType(DayRouteMap), findsNothing);
    expect(find.byKey(const Key('day-map-empty')), findsOneWidget);
    expect(find.byKey(const Key('timeline-grid')), findsOneWidget);
  });

  testWidgets('沒有項目的一天：說明照常，可以新增', (tester) async {
    vault.write(_trip, '## 📋 行程概要\n\n### 📆 2027/03/12（五）\n\n');
    await openMapView(tester, vault, 0);
    expect(find.byKey(const Key('day-empty')), findsOneWidget);
    expect(find.byKey(const Key('day-add')), findsOneWidget);
  });
}

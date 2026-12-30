# 單日頁「地圖＋時間軸」 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 單日頁多一種檢視：上半共用一張地圖（當天的點照時間連線、沒排的景點收成 cluster），下半是時間軸，並照行程時間推算現在在哪、該不該出發。

**Architecture:** 兩個純函式負責判斷（`day_route.dart` 排出站、`day_progress.dart` 推算位置），`DayRouteMap` 只負責畫，`DayScreen` 持有共用地圖、選取與計時。時間軸透過一個選填參數 `TimelineMapLink` 接上編號、選取與現在時間線；不帶就和現在一樣。

**Tech Stack:** Flutter、Riverpod、`material_ui`、`google_maps_flutter` 2.20（內建 `ClusterManager`）。不新增套件。

**Spec:** `docs/superpowers/specs/2026-12-31-day-map-timeline-design.md`

## Global Constraints

- 不加定位權限、不改 schema 與檔案格式、不新增套件。
- 清單與時間軸檢視的卡片、內容、編輯手勢不變；行程詳細頁的縮小版維持原本的切換鈕。
- 地圖高度：可用高度的 40%，最少 180、最多 360。
- 出發前提示與移動時間 30 分鐘；沒寫結束的項目當 30 分鐘（用 `TimelineEvent.endMinutes`）；流動效果一輪 2.5 秒；紅點換位置 400 毫秒；每 30 秒重算。
- 落在兩種情況的交界時，算後面那一種。
- 介面文字加進 `app_zh.arb` 與 `app_en.arb` 後跑 `flutter gen-l10n`。`搭`、`→` 用來解析筆記，留在 `lib/services` 當常數。
- 畫面 import `package:material_ui/material_ui.dart`；widget 測試的 `MaterialApp` 掛 `builder: legacyMaterialBridge` 與 `test/support/l10n.dart`，開地圖前呼叫 `useFakeGoogleMaps()`。
- 流動動畫不會停，播放中的測試用 `pump(Duration)`，不用 `pumpAndSettle`。
- 每個 task 結束時 `dart format lib test`、`flutter analyze` 無問題、相關測試通過。Task 5、9 跑完整 `flutter test`。commit 訊息用中文，不 push。

## Review Focus

1. 選取的項目被 Syncthing 或編輯刪掉：選取清除，不會選到遞補同一個序號的別的項目。（Task 5）
2. 當天所有點座標相同：固定縮放 15，不會放大到極限。（Task 3）
3. 地圖還沒建立完就離開或快速換天：不對已釋放的 controller 移動鏡頭。（Task 3）
4. 畫面開著跨過午夜：昨天的紅點與現在時間線消失，今天那頁開始推算。（Task 7）
5. 窄手機加系統大字級：三選一與狀態列不溢出。（Task 5、7）

## 檔案

| 檔案 | 責任 |
| --- | --- |
| `lib/services/itinerary/day_route.dart`（新） | 單日內容 → 站、編號、全日的點、缺座標的點 |
| `lib/services/itinerary/day_progress.dart`（新） | 站＋現在時間 → 紅點位置與狀態 |
| `lib/services/itinerary/nearby_places.dart`（改） | 抽出 `unscheduledPlaces` |
| `lib/providers/day_view_mode_provider.dart`（新） | 記住三選一 |
| `lib/providers/clock_provider.dart`（新） | 可在測試換掉的現在時間 |
| `lib/widgets/map/day_route_map.dart`（新） | 畫點、線、cluster、紅點、鏡頭 |
| `lib/widgets/map/numbered_marker.dart`（新） | 編號標記與紅點的圖，附快取 |
| `lib/widgets/itinerary/day_status_bar.dart`（新） | 狀態列與它的文字 |
| `lib/widgets/itinerary/day_timeline.dart`（改） | `DayContent.view`、`TimelineMapLink` |
| `lib/views/itinerary/day_item_actions.dart`（改） | 把上面兩個參數傳下去 |
| `lib/views/itinerary/day_map_page.dart`（新） | 地圖檢視下半的一頁 |
| `lib/views/itinerary/day_screen.dart`（改） | 三選一、共用地圖、選取、計時 |

---

# 第 1 個 PR：版面與關聯

### Task 1: 站與編號

**Files:** Create `lib/services/itinerary/day_route.dart`；Modify `nearby_places.dart`；Test `test/day_route_test.dart`（新）、`test/day_nearby_test.dart`

**Interfaces — Produces:**

```dart
class RouteStop {
  final int number;             // 從 1 起，缺座標的也佔號
  final List<int> blockIndexes; // 合併相鄰同景點時會有好幾個，指向傳入的 body
  final int? start, end;        // 午夜起算分鐘；整天沒有時間時為 null
  final ListedPlace place;
}
class DayRoute {
  final List<RouteStop> stops;
  final List<ListedPlace> loose;  // 不編號的點，同景點只留一個，不含已經是站的
  final Map<int, List<ListedPlace>> placesByBlock; // 最上層項目 → 它的景點（含全日）
  bool get timed;                 // 有任何站帶時間
  List<RouteStop> get located;    // place.point != null
  List<ListedPlace> get missing;  // 沒座標，同景點只留一個，含 loose
  String? labelOf(int blockIndex); // '2' 或 '2–4'；沒有站為 null
}
DayRoute buildDayRoute({
  required DayBody body, required PlaceLookup lookup,
  String? sourcePath, List<String> headings = const [],
});
List<({ListedPlace place, String wikilink})> unscheduledPlaces({
  required List<ParsedNote> notes, required VaultSchema schema, required VaultLinkIndex index,
}); // 有座標、不在 placesUsedAnywhere；nearbyPlaces 改用它
```

`headings` 是選到的方案與子方案標題：`planView` 不含標頭那一行，標題裡的景點要從這裡進 `loose`。

- [ ] **Step 1: 寫失敗的測試**。用假的 `PlaceLookup`（甲乙丙有座標、缺沒有）。

```dart
test('照時間排，不照檔案順序', () {
  final r = route('- 14:00 [[P#乙]]\n- 09:00 [[P#甲]]');
  expect(names(r), ['甲', '乙']);
  expect([r.labelOf(0), r.labelOf(1)], ['2', '1']);
});
test('同時間照檔案順序');                     // 10:00 乙、10:00 甲 → 乙、甲
test('子項目的景點依序各算一站，備案的不算', () {
  final r = route('- 09:00 散步\n  - [[P#甲]]\n  - [[P#乙]]\n  - 備案 10:00 [[P#丙]]');
  expect(names(r), ['甲', '乙']);
  expect(r.labelOf(0), '1–2');
});
test('相鄰同景點合併，隔了別站的不合併', () {
  final r = route('- 09:00-10:00 [[P#甲]]\n- 11:00-12:00 [[P#甲]]\n- 13:00 [[P#乙]]\n- 15:00 [[P#甲]]');
  expect(names(r), ['甲', '乙', '甲']);
  expect(r.stops.first.blockIndexes, [0, 1]);
  expect((r.stops.first.start, r.stops.first.end), (540, 720));
});
test('有時間的日子：全日的景點不編號', () {
  final r = route('- 09:00 [[P#甲]]\n- 住宿 [[P#乙]]\n- 再看 [[P#甲]]');
  expect(names(r), ['甲']);
  expect([for (final p in r.loose) p.name], ['乙']);
});
test('整天沒有時間：照檔案順序編號，timed 為 false');
test('缺座標的佔號，但不在 located');            // 甲、缺、乙 → 號碼 1,2,3；located 1,3
test('方案標題裡的景點進 loose');               // headings: ['逛街 [[P#丙]]']
test('unscheduledPlaces 不限距離、不含已排與沒座標的'); // 範例旅途：只有上野公園
```

- [ ] **Step 2:** `flutter test test/day_route_test.dart`，預期編譯失敗。
- [ ] **Step 3: 實作**。逐一走 `body.topLevelStarts`，單位範圍用 `unitEnd`，跳過 `alternativesOf` 的範圍；連結用現有的 `wikilinkPattern`、`parseLinktext`。
- [ ] **Step 4:** `flutter test test/day_route_test.dart test/day_nearby_test.dart`，預期通過。
- [ ] **Step 5:** Commit `feat: 依時間排出當天的站與編號`

### Task 2: 三種檢視的切換

**Files:** Create `lib/providers/day_view_mode_provider.dart`；Modify `lib/main.dart`、`day_timeline.dart`、`day_item_actions.dart`、`day_screen.dart`、兩份 `.arb`；Test `test/day_view_mode_test.dart`（新）、`test/day_screen_test.dart`

**Interfaces — Produces:**
- `enum DayViewMode { list, timeline, map }`，存成 `day_view_mode` 的 `name`；`loadSavedDayViewMode()`、`initialDayViewModeProvider`、`dayViewModeProvider`（方法 `select(DayViewMode)`），寫法比照 `timeline_zoom_provider.dart`。
- `DayContent` 加 `DayViewMode? view`。null 時維持自己的切換鈕；有給就不顯示切換鈕：`list` 畫 Markdown、`timeline` 照現在（沒有時間的日子畫 Markdown）、`map` 一定畫 `DayTimeline`。
- `DayItemActions.buildContent`、`buildPlans` 加同名選填參數 `view`。
- 單日頁最上方的 `SegmentedButton<DayViewMode>`，key `day-view-mode`，文字「清單／時間軸／地圖」（List／Timeline／Map），沿用 `timelineList`、`timelineTimeline`，新增 `dayViewMap`。

這個 task 先只放「清單／時間軸」兩個選項，「地圖」在 Task 5 有畫面時才加；存了 `map` 時先當時間軸。

- [ ] **Step 1: 寫失敗的測試**

```dart
test('預設時間軸；啟動帶入的值是初始值；select 會更新');
testWidgets('單日頁切到清單，換天後仍是清單', (tester) async {
  await openDay(tester, 0);
  expect(find.byKey(const Key('day-view-toggle')), findsNothing);
  await tester.tap(find.descendant(
    of: find.byKey(const Key('day-view-mode')), matching: find.text('清單')));
  await tester.pumpAndSettle();
  expect(find.byKey(const Key('timeline-grid')), findsNothing);
  await tester.tap(find.byKey(const Key('day-next')));
  await tester.pumpAndSettle();
  expect(find.byKey(const Key('timeline-grid')), findsNothing);
});
testWidgets('行程詳細頁仍有自己的切換鈕');   // day-view-toggle findsOneWidget
```

- [ ] **Step 2:** `flutter test test/day_view_mode_test.dart test/day_screen_test.dart`，預期新測試失敗。
- [ ] **Step 3: 實作**。`DayScreen` 的 body 改成 `Column[切換列, Expanded(PageView)]`。`PageView` 掛 `GlobalKey`，之後中間插入地圖時才不會重建。
- [ ] **Step 4:** 同一個指令加 `test/edit_day_timeline_test.dart test/day_timeline_widget_test.dart test/day_plans_screen_test.dart`，預期通過。
- [ ] **Step 5:** Commit `feat: 單日頁最上方切換清單與時間軸，並記住選擇`

### Task 3: 共用地圖元件

**Files:** Create `lib/widgets/map/day_route_map.dart`、`lib/widgets/map/numbered_marker.dart`；Test `test/day_route_map_test.dart`（新）

**Interfaces — Produces:**

```dart
typedef RoutePin = ({String id, String label, String name, LatLng position, VoidCallback onTap});
typedef LoosePin = ({String id, String name, LatLng position, VoidCallback onTap});
class DayRouteMap extends StatefulWidget {
  final String dayKey;                // 換天就重新縮放
  final List<RoutePin> pins;          // 同一景點只有一個，label 是 '1·4'
  final List<LatLng> line;            // 依站序，可重複經過
  final List<LoosePin> loose;         // 當天、不編號
  final List<LoosePin> unscheduled;   // 進 cluster
  final List<LatLng> focus;           // 選取的點；空的表示沒有選取
  final int focusToken;               // 遞增表示要再對準一次
}
enum CameraMove { none, fit, focus }
CameraMove cameraMoveFor(DayRouteMap? old, DayRouteMap now);
List<LatLng> fitTargets(DayRouteMap map); // pins + loose；都沒有才用 unscheduled
class NumberedMarkerCache { Future<BitmapDescriptor> of(String label, {required bool dark, required bool selected}); }
```

- [ ] **Step 1: 寫失敗的測試**

```dart
test('鏡頭：首次、換天、點有增減才縮放；順序改變不動；選取才對準', () {
  expect(cameraMoveFor(null, m([a, b])), CameraMove.fit);
  expect(cameraMoveFor(m([a, b]), m([b, a])), CameraMove.none);
  expect(cameraMoveFor(m([a, b]), m([a, b, c])), CameraMove.fit);
  expect(cameraMoveFor(m([a]), m([a], dayKey: 'x')), CameraMove.fit);
  expect(cameraMoveFor(m([a, b]), m([a, b], focus: [a], token: 1)), CameraMove.focus);
  // 取消選取、只有 unscheduled 改變 → none
});
testWidgets('沒排的景點都掛同一個 cluster，當天的不掛', (tester) async {
  final map = theMap(tester);
  expect(map.clusterManagers, hasLength(1));
  expect(markersWith(map, 'unscheduled_').every((m) => m.clusterManagerId != null), isTrue);
  expect(markersWith(map, 'stop_').every((m) => m.clusterManagerId == null), isTrue);
});
testWidgets('連線照站序、可以重複經過同一點');  // line [a,b,a] → polyline.points 相同
testWidgets('所有點座標相同：zoom 15，不用範圍');
testWidgets('地圖建立完成前移除元件：不丟例外');
```

- [ ] **Step 2:** `flutter test test/day_route_map_test.dart`，預期編譯失敗。
- [ ] **Step 3: 實作**。
  - 標記 id 前綴 `stop_`、`loose_`、`unscheduled_`。點標記走 `onTap` 並設 `consumeTapEvents: true`，不開氣泡。
  - 線用現在 `DayMapWidget` 的虛線樣式與顏色、`darkMapStyle`、`EagerGestureRecognizer`。
  - 點 cluster 用 `cluster.bounds` 放大，邊界 48；範圍內座標全相同時改成該點 zoom 17。
  - 選取的站標記放大，並用主題的強調色。編號圖用 `PictureRecorder` 畫、`BitmapDescriptor.bytes` 載入，依裝置像素比；畫好前先用 `defaultMarkerWithHue`，元件已移除就丟掉結果。
- [ ] **Step 4:** 同一個指令，預期通過。
- [ ] **Step 5:** Commit `feat: 當天路線地圖元件（編號、連線、cluster）`

### Task 4: 時間軸的編號與選取

**Files:** Modify `day_timeline.dart`、`day_item_actions.dart`；Test `test/day_timeline_link_test.dart`（新）

**Interfaces — Produces:**

```dart
class TimelineMapLink {
  final Map<int, String> labels;    // block index → 編號文字
  final Set<int> mapped;            // 在地圖上有點的項目（含全日）
  final int? selected;
  final void Function(int index) onSelect;
  final int? nowMinutes;            // null 就不畫現在時間線
  final Key Function(int index) itemKey; // 捲動定位用
  final Key? nowKey;
}
```

`DayContent`、`DayTimeline` 加選填 `mapLink`；`buildContent` 加 `mapLink`；`buildPlans` 加 `TimelineMapLink Function(PlanView view)? mapLinkOf`。index 一律是**目前檢視**的 block index，和 `labels` 來自同一份 body。寫檔的回呼仍由 `PlanView.origin` 換回原檔。

- [ ] **Step 1: 寫失敗的測試**

```dart
testWidgets('有點的項目：第一下選取，已選取再點才開視窗', (tester) async {
  await tester.tap(find.byKey(const Key('timeline-event-0')));
  await tester.pumpAndSettle();
  expect(selected, 0);
  expect(find.byKey(const Key('item-view-dialog')), findsNothing);
  await tester.tap(find.byKey(const Key('timeline-event-0')));
  await tester.pumpAndSettle();
  expect(find.byKey(const Key('item-view-dialog')), findsOneWidget);
});
testWidgets('沒有點的項目：點一下就開視窗');
testWidgets('全日項目也一樣先選取再開視窗');       // all-day-item-N
testWidgets('顯示編號');                          // Key('timeline-label-0')，文字 '2–4'
testWidgets('現在時間線畫在對的高度；超出格線範圍時不畫'); // Key('timeline-now')
testWidgets('接上地圖後，長按拖曳與調時長仍會呼叫回呼');
testWidgets('不帶 mapLink：點一下就開視窗、沒有編號與現在線');
```

- [ ] **Step 2:** `flutter test test/day_timeline_link_test.dart`，預期編譯失敗。
- [ ] **Step 3: 實作**。編號是標題前的小標籤；選取用 2px 外框，並設 `Semantics(selected:)`。現在線用 `IgnorePointer`，不擋點擊。
- [ ] **Step 4:** 加上 `test/day_timeline_widget_test.dart test/edit_day_timeline_test.dart test/edit_day_item_test.dart`，預期通過。
- [ ] **Step 5:** Commit `feat: 時間軸可以接上地圖的編號與選取`

### Task 5: 組成地圖檢視

**Files:** Create `lib/views/itinerary/day_map_page.dart`、`lib/widgets/itinerary/day_status_bar.dart`；Modify `day_screen.dart`、兩份 `.arb`、`docs/sample-trip.md`、`docs/device-verification.md`、`roadmap.md`；Test `test/day_map_view_test.dart`（新）、`test/sample_trip_test.dart`

**Interfaces — Consumes:** Task 1–4。
**Produces:**
- `DayStatusBar({required String text, VoidCallback? onDirections, int missingCount = 0, VoidCallback? onMissing})`，key `day-status`、`day-status-directions`、`day-status-missing`。
- `DayMapPage`：下半一頁，`SingleChildScrollView` 包 `Column`（公休提醒、方案切換、時間軸），整頁都建立，`Scrollable.ensureVisible` 才找得到項目。

行為：
- 地圖內容用 `selectedDayPlan` 選到的方案（不是 `_mapBody` 的已採用方案），`headings` 傳方案與子方案的 `title`。
- 選取存 `(block index, 該行文字)`。內容重新載入後，同 index 的 `body`（去掉時間的文字）不同就清除；換天、換方案也清除。
- 點「1·4」標記：在該景點的站之間輪流選下一個，並捲到該項目。
- 點沒排的景點：底部面板顯示名稱、「詳情」（`LocationDetailScreen`、`focusName`）、「加進當天」（`actions.addLinkToDay`）。點當天的 `loose`：選取並捲到對應的全日項目；來自方案標題、沒有項目的就開詳情。
- 狀態列這時顯示「今天 3 站」的站數文字（`dayMapStops`，「{count} 站」）。缺座標時多一個「1 個景點沒有座標」，點了列出景點，選一個用 `pickAndSaveCoordinates` 補上；`canWriteCoordinates` 為 false 時只列出。
- 整個旅途都沒有座標時，用 `MapPlaceholder` 取代地圖。

- [ ] **Step 1: 寫失敗的測試**（範例旅途複製到暫存資料夾，做法同 `day_map_test.dart`）

```dart
testWidgets('換天時是同一張地圖', (tester) async {
  await openMapView(tester, 0);
  final before = tester.state(find.byType(DayRouteMap));
  await tester.tap(find.byKey(const Key('day-next')));
  await tester.pumpAndSettle();
  expect(tester.state(find.byType(DayRouteMap)), same(before));
});
testWidgets('只有時間軸與公休提醒，沒有待辦、住宿、花費卡片');
testWidgets('點標記選取對應項目並捲到看得見；點項目讓地圖對準');
testWidgets('改時間存檔後編號重排，鏡頭不動');     // cameraMoveFor 的輸入：dayKey、點集合不變
testWidgets('加進當天：檔案多一行 wikilink，變成不編號的點');
testWidgets('切換方案，地圖的點跟著換');           // 3/13 Plan A → B1：多阿美橫町
testWidgets('選取的項目被刪掉：選取清除');
testWidgets('360x640、字級 2.0：沒有溢出');
testWidgets('整個旅途沒有座標：顯示提示，時間軸照常');
```

- [ ] **Step 2:** `flutter test test/day_map_view_test.dart`，預期失敗。
- [ ] **Step 3: 實作**，並把「地圖」加進 Task 2 的三選一。地圖外層與 `PageView` 是兄弟，換天只換 `DayRouteMap` 的參數。
- [ ] **Step 4: 文件**。`sample-trip.md` 加「地圖檢視」一列（3/12 三站、3/13 切換方案）；`sample_trip_test.dart` 檢查 3/12 的站是示範飯店、淺草寺、阿美橫町；`device-verification.md` 加第 63 節（畫面、cluster、換天閃白、較矮時間軸的拖曳），註明只有測試驗證過、要用有地圖金鑰的版本；`roadmap.md` 的已完成表補一列。
- [ ] **Step 5:** `dart format --set-exit-if-changed lib test && flutter analyze && flutter test`，預期全部通過。
- [ ] **Step 6:** Commit `feat: 單日頁的地圖檢視`

**到這裡可以開第 1 個 PR。** 開之前先問 Nick。

---

# 第 2 個 PR：時間推算

### Task 6: 推算位置

**Files:** Create `lib/services/itinerary/day_progress.dart`；Modify `docs/sample-trip/行程-東京春遊.md`；Test `test/day_progress_test.dart`（新）、`test/sample_trip_test.dart`

**Interfaces — Produces:**

```dart
enum DayPhase { untimed, beforeFirst, atStop, free, heading, rideSoon, riding, busy, upcoming, done }
class DayProgress {
  final DayPhase phase;
  final RouteStop? next;          // 下一個還沒開始的站，缺座標的也算
  final int? minutesLeft;         // 到 next；rideSoon、upcoming 是到 item
  final int? item;                // 進行中或即將開始的 block index
  final int? itemEnd;
  final ({RouteStop from, RouteStop to, double fraction})? dot; // 只有有座標的站
  final bool flowing;
}
DayProgress dayProgress({
  required DayRoute route, required DayBody body,
  required int nowMinutes, Set<int> departures = const {},
});
Set<int> departureMinutesOn(DateTime day, Iterable<Transport> transports);
bool isRide(String body, int start, Set<int> departures); // 「搭」開頭、含 →，或 start 在 departures
```

**判斷順序**（先符合先算；「進行中」是 `start ≤ now < end` 裡最晚開始的）：
1. 沒有任何有時間的項目 → `untimed`
2. 進行中是車程 → `riding`
3. 下一個有時間的項目是車程，30 分鐘內開始 → `rideSoon`（還在景點裡也是）
4. 進行中的項目有站 → `atStop`；沒有站 → `busy`
5. 還有 `next`：一站都還沒開始 → `beforeFirst`；30 分鐘內 → `heading`；其餘 → `free`
6. 後面還有不含景點的項目 → `upcoming`
7. `done`

**紅點**（A 是最晚開始過的有座標站，C 是之後第一個有座標站）：
- 沒有 A → null。沒有 C → 停在 A。
- A 那個項目有好幾站時，進行中停在第一站，結束後從最後一站出發。
- 兩站之間有車程：從第一段開始到最後一段結束（最晚到 C 開始）等速移動，之後停在 C。
- 沒有車程：從 `max(C 開始 − 30, A 結束, 中間各項目結束)` 移動到 C 開始；沒有剩餘時間就在 C 開始時直接到。
- `flowing`：`phase` 是 `rideSoon`、`riding`、`heading`，A、C 都有，而且 `fraction < 1`。

- [ ] **Step 1: 寫失敗的測試**

```dart
// day = '- 09:00-10:00 [[P#甲]]\n- 12:00-13:00 [[P#乙]]'
test('沒有車程', () {
  expect(at('08:59').phase, DayPhase.beforeFirst); expect(at('08:59').dot, isNull);
  expect(at('09:00').phase, DayPhase.atStop);
  expect(at('10:00').phase, DayPhase.free);        expect(at('10:00').minutesLeft, 120);
  expect(at('11:30').phase, DayPhase.heading);     expect(at('11:30').dot!.fraction, 0);
  expect(at('11:45').dot!.fraction, 0.5);          expect(at('11:45').flowing, isTrue);
  expect(at('12:00').dot!.fraction, 0);            expect(at('12:00').dot!.from.place.name, '乙');
  expect(at('13:00').phase, DayPhase.done);
});
// 甲 09:00-10:00、10:30-11:00 搭地鐵、乙 12:00
test('有車程', () {
  expect(at('09:59').phase, DayPhase.atStop);
  expect(at('10:00').phase, DayPhase.rideSoon);    expect(at('10:00').minutesLeft, 30);
  expect(at('10:00').dot!.fraction, 0);            expect(at('10:00').flowing, isTrue);
  expect(at('10:45').phase, DayPhase.riding);      expect(at('10:45').dot!.fraction, 0.5);
  expect(at('11:15').dot!.fraction, 1);            expect(at('11:15').flowing, isFalse);
});
test('兩段車程一路移動');                 // 10:00-10:30、11:00-11:30 → 10:45 fraction 0.5
test('中間有午餐：busy，結束後才移動');    // 午餐 11:00-11:50、乙 12:00 → 11:55 fraction 0.5
test('上一站結束得晚：從結束開始');        // 甲到 11:50 → 11:55 fraction 0.5
test('重疊：以較晚開始的為準');            // 甲 09:00-12:00、乙 11:00 → 11:00 在乙
test('沒寫結束當 30 分鐘；跨午夜到 24:00');
test('搭飛機沒有前一站：riding、dot null、不流動；最後一站後的班機是 upcoming');
test('缺座標的下一站算倒數，紅點不動');
test('改晚一小時：fraction 回到 0');       // 11:45 時乙改 13:00
test('isRide：搭、→、出發時間相同；「搭配午餐」不算車程');
test('一個項目三站：進行中在第一站，結束後從第三站出發');
```

`isRide` 的「搭」後面接 `配`、`檔`、`訕`、`話` 時不算。

- [ ] **Step 2:** `flutter test test/day_progress_test.dart`，預期編譯失敗。
- [ ] **Step 3: 實作**。
- [ ] **Step 4: 範例旅途**。3/12 的淺草寺與晚餐之間加 `- 18:00-18:20 搭銀座線到上野`；`sample_trip_test.dart` 檢查 18:10 是 `riding`、淺草寺 → 阿美橫町、`fraction` 0.5，並修正因為多一項而改變的既有數字。
- [ ] **Step 5:** `flutter test test/day_progress_test.dart test/sample_trip_test.dart test/day_map_test.dart test/reschedule_screen_test.dart`，預期通過。
- [ ] **Step 6:** Commit `feat: 依行程時間推算目前位置`

### Task 7: 狀態列、現在時間線與計時

**Files:** Create `lib/providers/clock_provider.dart`；Modify `day_status_bar.dart`、`day_screen.dart`、`day_map_page.dart`、兩份 `.arb`；Test `test/day_status_test.dart`（新）

**Interfaces — Produces:** `final clockProvider = Provider<DateTime Function()>((_) => DateTime.now);`、`String dayStatusText(AppLocalizations l, DayProgress p, DayBody body)`。項目名稱用 `plainEventTitle`。

| phase | 中文 | English |
| --- | --- | --- |
| `beforeFirst` | 下一站：{name}，還有 {time} | Next: {name} in {time} |
| `atStop`（有 next） | 在{here}，{hhmm} 到{name} | At {here}. {name} at {hhmm} |
| `atStop`（沒有 next） | 在{here} | At {here} |
| `free` | 空檔，離{name}還有 {time} | Free time. {name} in {time} |
| `heading` | 往{name}，還有 {time} | Heading to {name}, {time} left |
| `rideSoon` | 再 {time}：{item} | In {time}: {item} |
| `riding` | {item}，{hhmm} 抵達 | {item}, arriving {hhmm} |
| `busy`（有 next） | {item}中，{hhmm} 到{name} | {item}. {name} at {hhmm} |
| `busy`（沒有 next） | {item}中 | {item} |
| `upcoming` | 下一個：{item}，還有 {time} | Next: {item} in {time} |
| `done` | 今天的行程結束了 | Nothing left today |
| `untimed`、不是今天 | {count} 站 | {count} stops |

`{time}`：不到 60 分鐘是「40 分鐘」，以上是「1 小時 20 分」，整點是「2 小時」（40 min／1 h 20 min／2 h）。

- [ ] **Step 1: 寫失敗的測試**

```dart
test('每一種 phase 的中英文字');          // 逐列比對上表
testWidgets('今天才有現在時間線與倒數；其他天是站數');
testWidgets('30 秒後時間改變，狀態跟著更新', (tester) async {
  now = DateTime(2027, 3, 12, 18, 9); await tester.pump(const Duration(seconds: 30));
  expect(statusText(tester), '搭銀座線到上野，18:20 抵達');
});
testWidgets('回到前景立刻重算');
testWidgets('App 在背景、切到別的分頁時不計時');
testWidgets('跨過午夜：原本那頁變成站數，隔天那頁開始推算');
testWidgets('打開時捲到現在；存檔後保留捲動位置');
testWidgets('🚆 用下一站的 directionsUri；沒有下一站就不顯示');
testWidgets('360 寬、字級 2.0：長站名在狀態列省略，不溢出');
```

- [ ] **Step 2:** `flutter test test/day_status_test.dart`，預期失敗。
- [ ] **Step 3: 實作**。只在地圖檢視、顯示的是今天、`TickerMode` 啟用、App 在前景時跑 30 秒的 `Timer.periodic`，`dispose` 取消。自動捲動只在進入頁面與切到地圖檢視時做一次；沒有現在線時（現在超出格線）捲到最近的一端。交通來自 `collectTransports(trip, schema)`。
- [ ] **Step 4:** 同一個指令加 `test/day_map_view_test.dart test/i18n_coverage_test.dart`，預期通過。
- [ ] **Step 5:** Commit `feat: 地圖檢視顯示現在的狀態與倒數`

### Task 8: 紅點與流動效果

**Files:** Modify `day_route_map.dart`、`numbered_marker.dart`、`day_screen.dart`；Test `test/day_route_map_test.dart`

**Interfaces — Produces:** `DayRouteMap` 加 `({LatLng from, LatLng to, double fraction})? dot` 與 `bool flowing`；`LatLng pointAlong(LatLng a, LatLng b, double t)`（經緯度線性內插，和直線一致）。

- [ ] **Step 1: 寫失敗的測試**

```dart
test('pointAlong 頭尾與中點');
testWidgets('dot 為 null 時沒有紅點');
testWidgets('位置改變：400 毫秒滑到新位置，倒退也一樣', (tester) async {
  await pumpDot(tester, 0.5); await pumpDot(tester, 0);
  await tester.pump(const Duration(milliseconds: 200));
  expect(dotOf(tester).longitude, allOf(greaterThan(a.longitude), lessThan(mid.longitude)));
  await tester.pump(const Duration(milliseconds: 200));
  expect(dotOf(tester), a);
});
testWidgets('換天：紅點直接出現在新位置，不從前一天滑過來');
testWidgets('流動時亮點從紅點往下一站前進，2.5 秒一輪');
testWidgets('不流動、TickerMode 關閉時沒有排程中的畫面'); // tester.binding.hasScheduledFrame false
testWidgets('系統關閉動畫：沒有亮點，這段線加粗');       // MediaQuery disableAnimations
testWidgets('動畫不會移動鏡頭');
```

- [ ] **Step 2:** `flutter test test/day_route_map_test.dart`，預期新測試失敗。
- [ ] **Step 3: 實作**。標記 id 是 `now`、`flow`，錨點置中，`zIndexInt` 高於站的標記，`consumeTapEvents` 且點了沒有反應。每次更新標記都要送到原生端，所以最多每 100 毫秒更新一次。加粗的線是另一條 polyline `segment`，寬 6。
- [ ] **Step 4:** 加上 `test/day_map_view_test.dart test/day_status_test.dart`，預期通過。
- [ ] **Step 5:** Commit `feat: 地圖上的紅點與往下一站的流動效果`

### Task 9: 文件與完整檢查

**Files:** Modify `docs/sample-trip.md`、`docs/device-verification.md`、`roadmap.md`、spec 的狀態列

- [ ] **Step 1:** `sample-trip.md` 的地圖檢視一列補上時間推算，說明要把範例日期平移到今天，3/12 18:00–18:20 看得到移動。
- [ ] **Step 2:** `device-verification.md` 第 63 節補：每種狀態的文字、紅點移動與倒退、流動效果是否順暢、開著 30 分鐘的耗電、背景回來立刻更新、關閉系統動畫。
- [ ] **Step 3:** `roadmap.md` 的「單日頁自動捲到『現在』」註明地圖檢視已有；加上之後可做：拖拉地圖高度、時間軸檢視的現在時間線。
- [ ] **Step 4:** `dart format --set-exit-if-changed lib test && flutter analyze && flutter test`，預期全部通過。
- [ ] **Step 5:** Commit `docs: 地圖檢視的範例、驗證項目與 roadmap`

**開第 2 個 PR 前先問 Nick**，回報時說明哪些沒有實機驗證。

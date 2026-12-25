# 改期第 1 次交付：移到別天、退回待選 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 在手機上把一個行程項目（連同說明、備案、花費、出門提醒）移到別天，或退回待選行程。

**Architecture:** 純函式負責「原文 → 新全文」（`DayBody` 的單位操作 → `reschedule.dart`／`wishlist_return.dart`）；`reschedule_files.dart` 負責試算、備份與寫入順序，只依賴 `VaultStorage`，失敗情境可以直接測；畫面層只收集選擇並顯示結果。

**Tech Stack:** Flutter、Riverpod、`material_ui`、既有的 `VaultStorage`。不新增套件。

**Spec:** `docs/superpowers/specs/2026-12-25-reschedule-design.md`（這份只做「移到別天」「退回待選」與兩者的「出門提醒」；順延、就選這天是之後的交付）

## Global Constraints

- **開工前提**：PR #56（待選行程「區域：」）已合併到 master；從最新的 `origin/master` 開 `feat/reschedule-move`。
- 項目不能遺失：跨檔案一律先試算 → 備份 → 寫目標 → 刪來源。同一個檔案一次寫完、不備份。
- 沒動到的文字逐字不變；沿用原檔換行字元（LF／CRLF）；寫入都走 `editTextFile`（衝突丟 `VaultEditConflict`）。
- 「時間暫定」寫成常數，不放進 schema。
- 畫面 import `package:material_ui/material_ui.dart`；widget 測試的 `MaterialApp` 掛 `builder: legacyMaterialBridge`。
- 測試等寫檔要「等到條件成立」（最多約 6 秒），不要固定等一段時間；比對路徑用 `/` 前先把 `\` 換掉。
- 介面文字用繁體中文。每個 task 結束時 `dart format lib test`、`flutter analyze` 無問題、相關測試通過；最後一個 task 跑完整測試。commit 訊息用中文，不 push。

## Review Focus

1. 項目底下有縮排的續行文字（不是 `- ` 開頭）：要跟著項目走，不能留在原本那天。（Task 1）
2. 來源用 Tab 縮排、目標用空白：文字逐字不變，目標那天其他項目仍是最上層。（Task 1）
3. 面板開著時 Syncthing 改了來源或目標：兩個檔案都不改，提示重新整理。（Task 4）
4. 確認鈕連點兩下：只搬一次。（Task 5）
5. 項目標題含 `/`、`?`、`#`、連結，或全是不能當檔名的字：仍產生可用的檔名，不會跑到別的資料夾。（Task 6）

## 檔案

| 檔案 | 責任 |
| --- | --- |
| `lib/services/schema/day_body.dart`（改） | 取出、移除、插入一個單位 |
| `lib/services/schema/day_patcher.dart`（改） | `locateDayAt`（從 `_loadDay` 抽出） |
| `lib/services/itinerary/departure_todo.dart`（新） | 出門提醒的常數、比對、改日期 |
| `lib/services/itinerary/reschedule.dart`（新） | 移動的試算與摘要 |
| `lib/services/itinerary/wishlist_return.dart`（新） | 退回待選的目標、檔名、內容 |
| `lib/services/storage/reschedule_files.dart`（新） | 備份與寫入順序 |
| `lib/widgets/itinerary/day_picker_list.dart`（新） | 選日子清單（從 `wishlist_schedule_sheet.dart` 抽出） |
| `lib/widgets/itinerary/wishlist_folder_sheet.dart`（新） | 選資料夾（從 `wishlist_screen.dart` 抽出） |
| `lib/widgets/itinerary/move_day_sheet.dart`、`wishlist_return_sheet.dart`（新） | 兩個面板 |
| `lib/views/itinerary/reschedule_actions.dart`（新） | 定位、開面板、呼叫寫入、訊息 |
| `lib/widgets/itinerary/day_timeline.dart`、`lib/views/itinerary/day_item_actions.dart`（改） | 「⋮」選單與回呼 |

---

### Task 1: DayBody 的單位操作

**Files:** Modify `lib/services/schema/day_body.dart`；Test `test/schema/day_body_unit_test.dart`（新）

**Interfaces — Produces（`DayBody` 的方法）:**
- `int attachedEnd(int index)`：`unitEnd` 再加上緊接（中間沒有空行）、每一行都縮排得比項目深的原文 block，以及它後面更深的子項目。只有項目有意義。
- `List<String> unitLines(int index)`：`[index, attachedEnd)` 的原文行，含單位中間的空行、不含結尾空行；開頭與 `blocks[index].indent` 相同的縮排拿掉，其餘逐字。
- `DayBody removeUnit(int index)`：同 `deleteUnit`，但範圍到 `attachedEnd`。`deleteUnit` 本身不改。
- `DayBody insertUnit(int at, List<String> lines)`：在 block 位置 `at`（0 到 `blocks.length`）插入；前一個 block 後面的空行改接在新單位後面，和 `insertItemAfter` 一致。
- `int insertionIndex(TimeRange? time)`：見下方測試。
- `bool isPlanLine(int index)`：該行的寫法是方案標頭（`_planAt(index) != null`）。

- [ ] **Step 1: 寫失敗的測試**

```dart
DayBody b(String s) => DayBody.parse(s);

test('續行文字跟著項目', () {
  final x = b('- 09:00 甲\n  續行\n  - 說明\n- 10:00 乙');
  expect(x.unitLines(0), ['- 09:00 甲', '  續行', '  - 說明']);
  expect(x.removeUnit(0).toText(), '- 10:00 乙');
});
test('沒縮排的原文、隔一個空行的原文不跟著走', () {
  expect(b('- 甲\n段落').unitLines(0), ['- 甲']);
  expect(b('- 甲\n\n  段落').unitLines(0), ['- 甲']);
});
test('方案底下的項目：拿掉外層縮排', () {
  final x = b('- Plan A：晴\n  - 09:00 甲\n    - 說明\n- Plan B：雨');
  expect(x.unitLines(1), ['- 09:00 甲', '  - 說明']);
});
test('插入位置', () {
  const day = '- 09:00 甲\n- 12:00-13:00 乙\n  - 說明\n- 住宿 [[丙]]';
  int at(int h) => b(day).insertionIndex(TimeRange(ClockTime.hm(h, 0)));
  expect(at(8), 0);
  expect(at(9), 1);  // 同時間：放在後面
  expect(at(10), 1);
  expect(at(14), 3); // 乙的說明之後、住宿之前
  expect(b(day).insertionIndex(null), 4);
  expect(b('- 住宿').insertionIndex(TimeRange(ClockTime.hm(9, 0))), 1);
  expect(b('').insertionIndex(null), 0);
});
test('插入：空行與其他文字不變', () {
  expect(b('- 甲\n\n- 乙').insertUnit(1, ['- 丙', '  - 丁']).toText(),
      '- 甲\n- 丙\n  - 丁\n\n- 乙');
  expect(b('').insertUnit(0, ['- 丙']).toText(), '- 丙');
});
test('Tab 單位插進空白縮排的一天：時間軸仍認得所有最上層項目', () {
  final x = b('- 09:00 甲\n  - 說明\n- 11:00 乙')
      .insertUnit(2, ['- 10:00 丙', '\t- 說明']);
  expect(timelineEventsOf(x).map((e) => e.index), [0, 2, 4]);
});
test('取出再插回原位逐字相同', () { /* 對範例旅途每一天、每個最上層項目：
  removeUnit(i).insertUnit(i, unitLines(i)) 的非空行序列等於原本的 */ });
```

`TimeRange` 的建構方式以 `day_time.dart` 為準。

- [ ] **Step 2:** `flutter test test/schema/day_body_unit_test.dart`，預期編譯失敗（方法不存在）
- [ ] **Step 3: 實作**。`insertUnit` 用 `DayBody.parse(lines.join('\n'))` 取得 block，再從 `_nextId` 重編 `id`。
- [ ] **Step 4:** 同一個指令加上 `test/schema/day_body_test.dart`，預期全過
- [ ] **Step 5:** Commit `feat: DayBody 可取出與插入一整個單位`

---

### Task 2: 出門提醒的比對

**Files:** Create `lib/services/itinerary/departure_todo.dart`；Modify `lib/views/itinerary/todo_actions.dart`（常數改從新檔 import，`addDeparture` 用 `departureTodoText`）；Test `test/departure_todo_test.dart`

**Interfaces — Produces:**
- `const departureTodoPrefix = '出門：'`、`const departureTag = '#出門'`、`String departureTodoText(String title)` → `'出門：$title #出門'`
- `({Todo? match, bool unmatched}) findDeparture(DayBody todos, {required String title, required DateTime? date})`：`title` 是 `draftFromItem(body, i).bodyText`
- `DayBody moveDeparture(DayBody todos, int index, {required DateTime from, required DateTime to})`：截止日與提醒加上相差的天數，時刻、時區、子項目、開始日不變

- [ ] **Step 1: 寫失敗的測試**

```dart
const line = '- [ ] 出門：甲 #出門 📅 2027-03-12 ⏰ 2027-03-12 14:30 JST';
// 完全對得上 → match 是那一筆、unmatched false
// 下列都是 match null：已完成、截止日不同、沒有提醒、標題不同、同樣的有兩筆
// unmatched：那一天有任何未完成且含 #出門 的待辦但沒 match → true；沒有 → false；date 為 null → (null, false)
test('改日期：提前時間不變，跨日的提醒也一樣', () {
  final moved = moveDeparture(DayBody.parse(line), 0,
      from: DateTime(2027, 3, 12), to: DateTime(2027, 3, 14));
  expect(moved.toText(),
      '- [ ] 出門：甲 #出門 📅 2027-03-14 ⏰ 2027-03-14 14:30 JST');
  // ⏰ 2027-03-11 23:30（前一晚）→ 2027-03-13 23:30
});
```

- [ ] **Step 2:** `flutter test test/departure_todo_test.dart`，預期 FAIL
- [ ] **Step 3: 實作**，沿用 `todosOf`、`setTodoDates`、`setTodoReminder`。相差天數用 `DateTime.utc` 計算，避免日光節約時間誤差。
- [ ] **Step 4:** 加上 `test/todo_screen_test.dart`、`test/edit_day_screen_test.dart` 一起跑，預期全過
- [ ] **Step 5:** Commit `refactor: 出門提醒的常數與比對移到 services`

---

### Task 3: 移到別天的試算

**Files:** Create `lib/services/itinerary/reschedule.dart`；Modify `lib/services/schema/day_patcher.dart`、`lib/views/itinerary/day_item_actions.dart`（`_loadDay` 改用 `locateDayAt`）；Test `test/reschedule_test.dart`

**Interfaces:**
- Consumes: Task 1、Task 2
- Produces:

```dart
// day_patcher.dart：等同 _loadDay 目前的 locateDay 呼叫（occurrence 由 items 算出）
DayRef? locateDayAt({required String content, required VaultSchema schema,
    required String section, required List<Map<String, dynamic>> items, required int index});

// reschedule.dart
class UnitRef { final DayRef day; final int index; final DateTime? date; }

/// 面板要顯示的摘要
class UnitSummary {
  final String title;          // plainEventTitle(項目內容)
  final TimeRange? time;
  final int detailCount;       // 底下的行數，不含 expenseCount
  final int expenseCount;      // expensesOfBody 計入合計的筆數
  final Todo? departure;
  final bool unmatchedDeparture;
}
UnitSummary summarizeUnit({required String content, required VaultSchema schema, required UnitRef source});

/// 取出的單位；[departure] 是已改好日期的待辦原文行，沒有為 null
class TakenUnit { final List<String> lines; final List<String>? departure; }

/// 從來源拿掉。[departureTo] 為 null 時，對得上的出門提醒直接刪除（TakenUnit.departure 為 null）；
/// [keepTime] 為 false 時 lines 的行首時間拿掉，提醒一律刪除
({String content, TakenUnit unit}) takeUnit({required String content, required VaultSchema schema,
    required UnitRef source, bool keepTime = true, DateTime? departureTo});

/// 放進目標那天（位置用 insertionIndex），並把提醒加進待辦區塊（沒有就建立）
String putUnit({required String content, required VaultSchema schema,
    required DayRef day, required TakenUnit unit});

/// 同一個檔案：提醒在原位置改日期，不搬動
String moveUnitInFile({required String content, required VaultSchema schema,
    required UnitRef source, required DayRef target, required DateTime targetDate, bool keepTime = true});
```

段落找不到時都丟既有的 `DayNotFoundException`。schema 沒有待辦區塊、或檔案裡沒有／有多個待辦區塊時，來源視為沒有出門提醒。

- [ ] **Step 1: 寫失敗的測試**（schema 用內建的；`day(m, d)` 產生 `### 📆 2027/03/12（五）` 這種標題）
  - `同檔`：3/12 的 `- 10:00-11:00 甲\n  - 說明\n  - 備案 12:00 乙\n  - 花費：500 丙` 移到有 `- 09:00 早\n- 12:00 午\n- 住宿` 的 3/13 → 整段逐字出現在「早」「午」之間；3/12 沒有它；其他區塊逐字不變；提醒的 📅⏰ 變成 3/13 且仍在原本那一行。
  - `同檔往前移`：3/13 → 3/12 也成立（兩段的位移互不影響）。
  - `跨檔`：`takeUnit(...).unit` 餵給 `putUnit`；來源的提醒消失、目標待辦區塊最後多一筆已改日期的（含子項目）；目標沒有待辦區塊時建立。
  - `不保留時間`：`- 甲` 放在最後，提醒刪除。
  - `CRLF`：兩個檔案都是 `\r\n` 時，結果沒有單獨的 `\n`。
  - `空的一天`：目標只有標題 → 標題、空行、項目。
  - `有方案的目標`：項目在最上層、縮排 0，`plansOf()` 的方案數不變。
  - `來源在 Plan A 底下`：移出後是最上層，其他方案內容不變。
  - `summarizeUnit`：上面的「甲」→ detailCount 2、expenseCount 1、departure 非 null。
  - `目標那天已不存在` → `throwsA(isA<DayNotFoundException>())`。
- [ ] **Step 2:** `flutter test test/reschedule_test.dart`，預期 FAIL
- [ ] **Step 3: 實作**。`moveUnitInFile` 先在原始全文找出兩個 `DayBlock`，用 `replaceBodyAfterHeader` 從後面的那一段開始換，避免位移跑掉；最後才改待辦區塊。
- [ ] **Step 4:** 加上 `test/calendar_edit_test.dart`、`test/edit_day_screen_test.dart`，預期全過
- [ ] **Step 5:** Commit `feat: 移到別天的試算`

---

### Task 4: 寫入順序與備份

**Files:** Create `lib/services/storage/reschedule_files.dart`；Test `test/storage/reschedule_files_test.dart`

**Interfaces — Produces:**

```dart
/// 目標已寫入、來源沒刪成功：現在兩邊都有
class SourceNotRemovedException implements Exception { final Object cause; }

Future<void> moveUnitToDay({required VaultStorage storage, required VaultSchema schema,
    required String sourcePath, required UnitRef source,
    required String targetPath, required DayRef target, required DateTime targetDate,
    required bool keepTime});

/// 跨檔案共用的骨架：備份 [backup] → [writeTarget] → 從來源刪除。Task 6 也用
Future<void> writeThenRemove({required VaultStorage storage, required List<String> backup,
    required Future<void> Function() writeTarget,
    required String sourcePath, required String Function(String) removeFromSource});
```

- [ ] **Step 1: 寫失敗的測試**（`IoVaultStorage` 加上會失敗或記錄的子類別，寫法參考 `test/storage/place_editor_test.dart`）
  - `跨檔成功`：兩檔內容正確；`.vault_trip/backups/` 底下剛好一個資料夾，兩個原檔都在、內容是改之前的。
  - `同檔`：只寫一次、沒有備份資料夾。
  - `來源那天在開面板後被改過`、`目標那天被改過`（各一個測試）：丟 `DayNotFoundException`，兩個檔案逐字不變，沒有備份。
  - `寫目標時失敗`：來源逐字不變。
  - `目標寫完、來源寫入失敗`：丟 `SourceNotRemovedException`，目標有、來源也還有。
- [ ] **Step 2:** `flutter test test/storage/reschedule_files_test.dart`，預期 FAIL
- [ ] **Step 3: 實作**。跨檔先讀兩邊並試算 `takeUnit`＋`putUnit`，都成功才備份；實際寫入仍透過 `editTextFile` 對最新內容重算。
- [ ] **Step 4:** 同一個指令，預期全過
- [ ] **Step 5:** Commit `feat: 移到別天的備份與寫入順序`

---

### Task 5: 「⋮」選單與移到別天面板

**Files:** Create `day_picker_list.dart`、`move_day_sheet.dart`、`reschedule_actions.dart`；Modify `day_timeline.dart`、`day_item_actions.dart`、`wishlist_schedule_sheet.dart`；Test `test/reschedule_screen_test.dart`

**Interfaces — Produces:**
- `DayContent`、`DayTimeline`、`_AllDay` 等沿途 widget 與 `showItemViewDialog` 加 `onMoveToDay`、`onReturnToWishlist`（前者型別 `EditItemCallback?`，dialog 是 `VoidCallback?`）。都是 null，或 `body.isPlanLine(index)` 時不顯示選單。全日區的項目也要有。
- Key：`item-view-more`、`item-view-move-day`、`item-view-return-wishlist`；`move-keep-time`、`move-confirm`
- `DayPickerList({required CalendarDay? selected, required ValueChanged<CalendarDay?> onChanged, bool Function(CalendarDay)? exclude, String keyPrefix = 'wishlist'})`；列的 key 是 `'$keyPrefix-day-<筆記標題>-<月>-<日>'`，待選面板既有的 key 不變；移動面板用 `move`
- `Future<({CalendarDay day, bool keepTime})?> showMoveDaySheet(BuildContext, {required UnitSummary summary, required DateTime? date, required bool Function(CalendarDay) isCurrent})`
- `RescheduleActions({ref, note, section, items, index, schema})`，方法 `moveToDay(BuildContext, int blockIndex, List<String> lines)`；這個 task 先不接 `onReturnToWishlist`
- `showDayEditError` 增加一個分支：`SourceNotRemovedException` 用 `toString()`

**文案：** 選單「移到別天」；標題「移到別天：<標題>」；副標「原本：3/13（六）14:30-16:00」；「保留時間 14:30-16:00」（沒時間不顯示）；「會一起搬：說明 1 行、花費 1 筆、出門提醒」（只列有的，都沒有就不顯示；關掉保留時間時改成另一行「出門提醒會刪除」）；按鈕「移到 3/14」，沒選日子時停用；完成「已移到 3/14」；`unmatchedDeparture` 時完成訊息加「，出門提醒沒有跟著改，請自己確認」；來源沒刪成功「已加進 3/14，但 3/13 的那一份沒拿掉，現在兩天都有」。`SourceNotRemovedException` 的日期文字由 `RescheduleActions` 接住後組出。

- [ ] **Step 1: 寫失敗的 widget 測試**（範例旅途複製到暫存資料夾，寫法參考 `test/wishlist_screen_test.dart`，從 3/12 的單日頁開始）
  - `移到別份筆記`：淺草寺 → 選單 → 移到別天 → 3/16 → 確認；`行程-0316加碼一天.md` 有完整單位（含三筆花費）與改成 3/16 的出門提醒，`行程-東京春遊.md` 兩者都沒有；顯示「已移到 3/16」。
  - `同一份`：晚餐移到 3/15，關掉保留時間 → 3/15 有 `- 晚餐 [[景點-東京#阿美橫町]]`，沒有 `18:30`。
  - `清單沒有目前這天`：找不到 `move-day-…-3-12`。
  - `全日項目`：3/12 的「住宿」有選單、面板沒有保留時間開關。
  - `方案標頭沒有選單`：3/13 的 Plan B 裡，Plan B1 那行打開沒有 `item-view-more`。
  - `確認鈕連點兩下`：目標只多一份。
- [ ] **Step 2:** `flutter test test/reschedule_screen_test.dart`，預期 FAIL
- [ ] **Step 3: 實作**。`_planContent` 的回呼要和 `onEditItem` 一樣把 index 換回原本的（`at(i)`、`lines(i)`）。開面板前沿用 `_loadDay`＋`_sameItem` 的檢查，不符就顯示 `dayNotEditableMessage`。
- [ ] **Step 4:** 加上 `test/wishlist_screen_test.dart`、`test/day_timeline_widget_test.dart`、`test/day_plans_screen_test.dart`、`test/day_screen_test.dart`，預期全過
- [ ] **Step 5:** Commit `feat: 行程項目可移到別天`

---

### Task 6: 退回待選的試算與寫入

**Files:** Create `lib/services/itinerary/wishlist_return.dart`；Modify `reschedule_files.dart`；Test `test/wishlist_return_test.dart`、`test/storage/reschedule_files_test.dart`

**Interfaces — Produces:**

```dart
const String tentativeMark = '時間暫定';
const String defaultWishlistFolder = '待選行程';

/// 可以退回的既有檔案。[linked] 為 true：項目本身連到它（只會有一個，不提供建立新檔案）
({List<WishlistTrip> trips, bool linked}) findReturnTrips({required DayBody body, required int index,
    required List<WishlistTrip> trips, required List<PlaceCandidate> places,
    required VaultLinkIndex linkIndex, required String sourcePath});

/// 說明裡值得帶走的行（外層縮排已拿掉）：去掉只寫「時間暫定」的行，與 [existing] 已經有的點
List<String> returnDetails(List<String> unitLines, {WishlistTrip? existing});

String returnFileStem(String itemBody);
String newWishlistContent({required List<String> unitLines, required TimeRange? time,
    required DateTime? date, required bool hasPlace});
String appendReturnDetails(String content, {required DateTime? date, required List<String> details});

// reschedule_files.dart；回傳實際的待選檔案路徑
Future<String> returnUnitToWishlist({required VaultStorage storage, required VaultSchema schema,
    required String sourcePath, required UnitRef source,
    required String? existingPath, required List<String> details,   // existingPath 非 null 時補上，空的就不動它
    required String folder, required String stem, required String newContent});
```

規則：
- 只看項目那一行的連結。先比對待選檔案（`linkIndex.resolve`），再比對景點（`findPlaceCandidate(...).wikilink` 等於某個 `WishlistPoint.wikilink`）。
- 「只寫時間暫定」＝去掉括號與句號後整行就是「時間暫定」；`時間暫定，訂位後再調` 這種保留。「已經有的點」＝整行等於該點的 `text` 或 `name`，而且它底下沒有子項目。
- 檔名：`plainEventTitle(split.title)`，空的就用景點名稱；`\ / : * ? " < > | # ^ [ ]` 與控制字元換成空格，合併空白，去掉頭尾的 `.` 與空白，最多 60 字；變成空字串時用「退回的行程」。

- [ ] **Step 1: 寫失敗的測試**

```dart
expect(newWishlistContent(
  unitLines: ['- 09:30-11:00 [[景點-東京#築地場外市場]]', '  - 時間暫定', '  - 先抽號碼牌'],
  time: /* 09:30-11:00 */, date: DateTime(2027, 3, 14), hasPlace: true),
 '## 說明\n\n原本排在 2027/03/14 09:30-11:00。\n\n## 路線\n\n'
 '- [[景點-東京#築地場外市場]]\n  - 先抽號碼牌\n');
// hasPlace false：'- 14:30 下午茶' → 路線那行是 '- **下午茶**'
// 沒有時間：'原本排在 2027/03/14。'；沒有日期：整個「## 說明」不寫
expect(appendReturnDetails('## 路線\n- 甲\n', date: DateTime(2027, 3, 14), details: ['  - 先抽號碼牌']),
 '## 路線\n- 甲\n- 2027/03/14 退回時的說明\n  - 先抽號碼牌\n');
// 原本最後是段落：中間空一行；沒有結尾換行、CRLF 都正確
expect(returnFileStem('A/B? [[景點-東京#築地|築地]]'), 'A B');
expect(returnFileStem('[[景點-東京#築地場外市場]]'), '築地場外市場');
expect(returnFileStem('../..'), '退回的行程');
```

  - 建出的新檔經 `collectWishlist` 讀回：有連結的有該景點，沒有連結的有「下午茶」這個點、區域是「未分區」。
  - `findReturnTrips`（範例旅途）：3/12 的晚餐 `[[景點-東京#阿美橫町]]` → 谷根千散步、linked false；`- [[谷根千散步]]` → linked true；「住宿：示範飯店…」→ 空的。
  - 寫入：同名檔案存在 → 建立 `<名稱>2.md`，原檔逐字不變；既有檔案沒有要補的 → 只改來源、有備份；既有檔案寫入失敗 → 來源不變；來源刪除失敗 → `SourceNotRemovedException`；出門提醒刪除。
- [ ] **Step 2:** `flutter test test/wishlist_return_test.dart test/storage/reschedule_files_test.dart`，預期 FAIL
- [ ] **Step 3: 實作**，新檔用 `createIfMissing`，回傳 false 就試下一個編號（2 到 99）。先試算 `takeUnit`，再走 `writeThenRemove`。
- [ ] **Step 4:** 同一個指令，預期全過
- [ ] **Step 5:** Commit `feat: 退回待選的試算與寫入`

---

### Task 7: 退回待選面板

**Files:** Create `wishlist_folder_sheet.dart`、`wishlist_return_sheet.dart`；Modify `wishlist_screen.dart`、`reschedule_actions.dart`、`day_item_actions.dart`；Test `test/reschedule_screen_test.dart`

**Interfaces — Produces:**
- `Future<String?> showWishlistFolderSheet(BuildContext, {required List<String> directories, required String? current})`：從 `_pickFolder` 抽出，key 不變
- `RescheduleActions.returnToWishlist(BuildContext, int blockIndex, List<String> lines)`，接到 `onReturnToWishlist`
- Key：`return-existing-<檔名>`、`return-new`、`return-pick-folder`、`return-details`、`return-confirm`

**文案與行為：**
- 選項「已經有：<完整路徑>」「建立新檔案：<完整路徑>」；預設選第一個既有檔案。`linked` 時不列「建立新檔案」。新檔案的路徑要先避開已存在的檔名。
- 選既有檔案且 `returnDetails` 不是空的才顯示「把說明補到檔案最後（N 行）」，預設勾；取消勾選時顯示「這 N 行會跟著刪掉（原檔有備份）」。
- 「有 N 筆花費，退回後不算進旅途合計」「會一併刪除出門提醒」：有才顯示。
- 換資料夾會存成待選資料夾設定（`wishlistFolderProvider`），否則退回的檔案在待選頁看不到；換完重新列出既有檔案。
- 完成「已退回待選：<檔名>」；失敗訊息同 Task 5，改成「已加進 <檔名>，但 3/14 的那一份沒拿掉，現在兩邊都有」。

- [ ] **Step 1: 寫失敗的 widget 測試**
  - `退回既有檔案`：3/12 晚餐 → 預設選谷根千散步、有花費提醒；確認後檔案最後多「2027/03/12 退回時的說明」與「河童橋…」，原本內容逐字是新內容的開頭；3/12 沒有晚餐。
  - `建立新檔案`：3/13 的 teamLab → `待選行程/teamLab 預約入場.md`；開待選頁看得到它、在「未分區」。
  - `沒有待選資料夾`：先刪掉 `待選行程/` → 面板顯示 `待選行程/…` 完整路徑，確認後建立。
  - `換資料夾`：路徑跟著變，`wishlistFolderProvider` 是新的值。
- [ ] **Step 2:** `flutter test test/reschedule_screen_test.dart`，預期 FAIL
- [ ] **Step 3: 實作**
- [ ] **Step 4:** 加上 `test/wishlist_screen_test.dart`，預期全過
- [ ] **Step 5:** Commit `feat: 行程項目可退回待選`

---

### Task 8: 範例、文件、實際筆記試跑

**Files:** Modify `docs/sample-trip/行程-東京春遊.md`、`docs/sample-trip.md`、`test/sample_trip_test.dart`、`docs/writing-guide.md`、`docs/device-verification.md`、`README.md`、`roadmap.md`、`pubspec.yaml`

- [ ] **Step 1: 範例的失敗測試**：3/13「午餐」底下有「時間暫定」；用範例跑 `moveUnitInFile`（淺草寺 → 3/15，出門提醒一起改）與 `findReturnTrips`（晚餐 → 谷根千散步）。
- [ ] **Step 2: 改範例**：3/13 午餐底下加 `  - 時間暫定`；`docs/sample-trip.md` 加「移到別天」「退回待選」兩列。`schema.yml` 不變。跑 `flutter test test/sample_trip_test.dart test/expenses_test.dart`，預期全過。
- [ ] **Step 3: 文件**
  - 寫作指南：退回待選時只寫「時間暫定」的行會拿掉。
  - `docs/device-verification.md` 新增一節（接在最後一節之後）：跨檔案移動、同檔移動、方案底下的項目、出門提醒的通知時間、退回既有／新檔案、換資料夾、SAF 上的備份、面板開著時從電腦改檔後的提示、小螢幕上的「⋮」。開頭註明只在測試裡驗證過。
  - roadmap 的「改期」標第 1 次交付已完成、附驗證節號；README 功能清單加一行；版本 `0.20.0+50`（若 master 已經更高就再往上加）。
- [ ] **Step 4: 實際筆記試跑**：把 `G:\Obsidian\2027_Japan_Travel` 的 `01_行程/`、`05_候選地點與彈性安排/`、景點筆記與 `schema.yml` 複製到暫存資料夾（**原始資料夾只讀**），用不進版控的測試把每天每個最上層項目移到下一天、再對原始複本退回待選一次。每次檢查：兩個檔案合起來的非空行只差行首時間、提醒日期與待選檔案新增的行；沒有任何一行遺失。跑完刪掉該測試與複本；發現的問題寫成用虛構內容的測試。
- [ ] **Step 5: 全部檢查**：`dart format --output=none --set-exit-if-changed lib test`、`flutter analyze`、完整 `flutter test`（測試檔分兩半、在兩份獨立副本同時跑）。Windows 本機既有的失敗要和 master 的結果逐筆比對，不能直接略過。
- [ ] **Step 6:** Commit `docs: 改期第 1 次交付的範例、指南與驗證清單，升 0.20.0+50`

## 和設計文件的差異（寫計畫時補的）

- 縮排的續行文字會跟著項目走，設計只提到子項目。
- 「時間暫定」只有整行就是它才拿掉，避免刪掉同一行的其他資訊。
- 退回時換資料夾會改掉待選資料夾的設定。
- 不補說明時，面板會說明那幾行會被刪掉。

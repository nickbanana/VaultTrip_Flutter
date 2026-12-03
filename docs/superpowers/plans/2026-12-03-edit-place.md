# 編輯既有景點 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 在手機上修改景點欄位、在同一份清單內換區塊、刪除景點。

**Architecture:** 純 Dart 核心在原文上定位景點段落，只替換有變動的片段；比對規則與 `SchemaParser` 共用。編輯服務沿用 `addPlace` 的讀寫前後比對；新增表單擴充為新增／編輯共用。

**Tech Stack:** Flutter、Material 3（`material_ui`）、Riverpod、flutter_test。不加新套件。

**Spec:** `docs/superpowers/specs/2026-12-03-edit-place-design.md`

## Global Constraints

- 沒改到的字元一律原樣保留；沿用原檔換行字元（LF／CRLF）。
- 只驗證使用者改過的欄位。
- 空行版面：項目之間一行；H2 後、H2 前兩行。
- 所有欄位透過 schema 與角色取得，不寫死 key。
- 在新分支 `claude/edit-place` 上作業（不直接 commit 到 `master`）；第一個 commit 包含 spec 與本計畫。
- commit 訊息用繁體中文，格式 `編輯景點：…`，結尾加 session 指定的 `Co-Authored-By` 行。
- 每個 task 結束時 `flutter analyze` 與 `flutter test` 全過。

## Review Focus

1. 同一景點有兩行 `- 備註：` 或兩行同一欄位：解析器取後者，改寫也要改後者（Task 2）。
2. 有縮排的欄位行：改值後縮排保留（Task 2）。
3. 只在欄位前後多打空白就儲存：視為沒變更，不寫檔（Task 5）。
4. CRLF 檔的多行備註：表單看到 `\n`，寫回是 `\r\n`，不混用（Task 2）。
5. 儲存失敗或衝突：表單內容保留，檔案不變（Task 5）。

---

### Task 1: 共用比對規則與定位

**Files:**
- Create: `lib/services/schema/line_patterns.dart`、`lib/services/schema/place_locator.dart`
- Modify: `lib/services/schema/schema_parser.dart`（改用共用規則，行為不變）
- Test: `test/schema/place_locator_test.dart`

**Interfaces — Produces:**

```dart
// line_patterns.dart：從 schema_parser.dart 的 _h2、_lineRegex、_Field.compile 搬出
final RegExp h2Pattern;
RegExp itemHeaderPattern(ItemSchema item);
RegExp fieldLinePattern(FieldSchema field); // 捕獲組依序對應 field.keys

// place_locator.dart
class PlaceBlock {
  final String section;
  final int start, end; // content 的位移；end 是最後一個非空白行的結尾（不含換行）
  final String raw;     // content.substring(start, end)
  final Map<String, dynamic> data; // 把「## section\n$raw」交給 SchemaParser 解析
}
class PlaceRef {
  final String section;
  final String raw;
  final int occurrence; // 同區塊中 raw 相同者的第幾個，從 0 起
}
List<PlaceBlock> findPlaceBlocks(String content, VaultSchema schema);
PlaceRef? locatePlace({required String content, required VaultSchema schema,
    required String section, required Map<String, dynamic> data, int occurrence = 0});
PlaceBlock? resolvePlace(String content, VaultSchema schema, PlaceRef ref);
```

`locatePlace` 的 `occurrence` 是「同區塊中 data 相同者的第幾個」。只找 `hasItems` 的區塊；同名區塊出現多次時依檔案順序一起計算。

- [ ] **Step 1: 寫失敗的測試**（schema 用 `assets/schemas/trip_schema_v1.yml`）

```dart
const two = '## 🏨 住宿\n\n\n### 甲\n- 備註：a\n手寫\n\n---\n\n### 乙\n- 備註：\n\n\n## 📝 備註\n### 不是景點\n';

test('段落到下一個景點或 H2 之前，不含結尾空行', () {
  final blocks = findPlaceBlocks(two, schema);
  expect(blocks.map((b) => b.raw), ['### 甲\n- 備註：a\n手寫\n\n---', '### 乙\n- 備註：']);
  expect(blocks.map((b) => b.section), ['🏨 住宿', '🏨 住宿']);
});
test('每一段的 data 與整份解析結果相同', ...); // LF 與 CRLF 版的 two 各驗一次
test('完全相同的兩段：occurrence 指到第二段', ...); // resolvePlace(...).start 等於第二段
test('合併顯示的景點找不到', ...); // 兩個「## 🏨 住宿」各有同 地圖ID 的景點，用解析器合併後的 data → null
test('原文被改過：resolvePlace 回傳 null', ...);
```

- [ ] **Step 2:** `flutter test test/schema/place_locator_test.dart`，預期編譯失敗。
- [ ] **Step 3: 實作。** data 用 `mapEquals` 比對。
- [ ] **Step 4:** `flutter analyze && flutter test`，預期全過（含既有解析器測試）。
- [ ] **Step 5:** 建分支，commit `編輯景點：定位景點段落`。

### Task 2: 改欄位

**Files:**
- Create: `lib/services/schema/place_patcher.dart`
- Modify: `lib/services/schema/place_inserter.dart`
- Test: `test/schema/place_patcher_test.dart`

**Interfaces:**
- Consumes: Task 1。
- Produces:

```dart
class PlaceNotFoundException implements Exception {}
/// 表單預填：schema key → 值。checkbox 是 'x' 或 ''；備註是多行（以 \n 分隔）
Map<String, String> editablePlaceValues(ItemSchema item, String raw);
/// changes 只放改過的 key；latlng 兩個 key 要一起給
String updatePlace({required String content, required VaultSchema schema,
    required PlaceRef ref, required Map<String, String> changes, String? targetSection});
// place_inserter.dart：加 only，非 null 時只檢查這些 key
String? validatePlaceValues(ItemSchema item, Map<String, String> values, {Set<String>? only});
```

備註範圍：`note` 角色的欄位行（有多行時取最後一個），加上之後直到下一個欄位行或段落結尾的所有行，結尾空行不算。其他欄位重複時也改最後一個。

缺欄位行的插入位置：schema 順序中排在它前面、且段落裡存在的最後一個欄位行之後（該欄位是備註時，放在整個備註範圍之後）；都沒有就接在標題行後。空值與未勾選不插入。

- [ ] **Step 1: 寫失敗的測試**。輔助函式 `update(content, changes)` 以第一個段落當 ref。

```dart
const old = '## 🏨 住宿\n\n\n### 甲\n- 網址：u\n- 地址：\n  - 地圖ID：id\n手寫\n- 備註：一\n二\n\n三\n';

test('改一個欄位只換那一行', () => expect(
  update(old, {'地址': '東京'}), old.replaceFirst('- 地址：', '- 地址：東京')));
test('保留縮排', ...);        // {'placeId': 'new'} → '  - 地圖ID：new'
test('改名稱改標題行', ...);   // {'景點名稱': '乙'} → '### 乙'
test('預填的備註含續行與空行', () =>
  expect(editablePlaceValues(item, raw)['備註'], '一\n二\n\n三'));
test('備註整段取代，前面的手寫文字不動', ...); // {'備註': '新'} → 結尾為 '手寫\n- 備註：新\n'
test('清空值保留標籤行', ...);   // {'網址': ''} → '- 網址：'
test('清空座標移除整行', ...);
test('補插缺少的欄位行在 schema 順序的位置', ...); // 預算 '500'、已預約 'x' 出現在地圖ID之後、備註之前
test('空值不補插', ...);        // {'預算': ''} → 內容不變
test('沒有備註行：備註框空白，改備註時插在段落中，手寫文字不動', ...);
test('重複的備註行改最後一個', ...);
test('CRLF：多行備註寫回 CRLF，不出現單獨的 \\n', ...);
test('沒改的壞預算不擋其他修改', ...); // '- 預算：約500' 時改地址成功
test('改壞的值丟 PlaceInsertException', ...); // 預算 'abc'、名稱 ''、備註續行 '# x'
test('ref 對不上丟 PlaceNotFoundException', ...);
```

- [ ] **Step 2:** 執行該測試檔，預期編譯失敗。
- [ ] **Step 3: 實作。** 把段落切成行、改行、用原檔換行字元接回，再 `replaceRange(block.start, block.end, …)`。欄位行的寫法與 `place_inserter.dart` 的 `_itemLines` 共用同一個函式（抽成公開的單欄位版本）。比對用 `line.trim()`，輸出保留行首空白。`targetSection` 在本 task 先不處理。
- [ ] **Step 4:** `flutter analyze && flutter test`，預期全過。
- [ ] **Step 5:** commit `編輯景點：只改有變動的欄位行`。

### Task 3: 刪除與搬移

**Files:**
- Modify: `lib/services/schema/place_patcher.dart`、`lib/services/schema/place_inserter.dart`
- Test: `test/schema/place_patcher_test.dart`

**Interfaces — Produces:**

```dart
String deletePlace({required String content, required VaultSchema schema, required PlaceRef ref});
// place_inserter.dart：從 insertPlaceItem 抽出的區塊尾端插入；block 已用目標換行字元
String insertBlock({required String content, required VaultSchema schema,
    required String sectionHeading, required String block});
```

`updatePlace` 的 `targetSection` 非 null 且不等於 `ref.section` 時：先套用 `changes`，記下新段落原文，刪除，再 `insertBlock`。

刪除版面：去掉段落前後的空行後，用以下數量的空行接起來：

| 前一行 | 後一行 | 空行 |
|---|---|---|
| 任何 | 沒有（檔尾） | 0；原檔以換行結尾就保留一個換行 |
| H2 或後一行是 H2 | | 2 |
| 其他 | 景點標題 | 1 |

- [ ] **Step 1: 寫失敗的測試**

```dart
const three = '## 🏨 住宿\n\n\n### 甲\n\n### 乙\n手寫\n\n### 丙\n\n\n## 🍜 美食推薦\n\n\n## 📝 備註\n';

test('刪中間', () => expect(delete(three, '乙'), three.replaceFirst('### 乙\n手寫\n\n', '')));
test('刪第一個', ...);   // '## 🏨 住宿\n\n\n### 乙…'
test('刪最後一個', ...); // '…手寫\n\n\n## 🍜 美食推薦…'
test('刪唯一一個保留 H2', () => expect(
  delete('## 🏨 住宿\n\n\n### 甲\n\n\n## 📝 備註\n', '甲'), '## 🏨 住宿\n\n\n## 📝 備註\n'));
test('刪檔尾且沒有換行', ...);
test('完全相同的兩段只刪指定那一段', ...);
test('搬到空區塊：原文照搬，兩個區塊版面正確', ...); // 完整字串比對；解析後 乙 在 🍜 且 內容 == '手寫'
test('搬移同時改欄位', ...);
test('目標區塊同名多次用第一個', ...);
test('目標不是景點區塊丟 PlaceInsertException', ...); // '📝 備註'
test('CRLF 搬移與刪除不出現單獨的 \\n', ...);
```

- [ ] **Step 2:** 執行該測試檔，預期失敗。
- [ ] **Step 3: 實作。** 既有 `place_inserter_test.dart` 必須原樣通過。
- [ ] **Step 4:** `flutter analyze && flutter test`，預期全過。
- [ ] **Step 5:** commit `編輯景點：刪除與換區塊`。

### Task 4: 編輯服務

**Files:**
- Modify: `lib/services/storage/place_editor.dart`
- Test: `test/storage/place_editor_test.dart`

**Interfaces — Produces:**

```dart
Future<void> editPlace({required VaultStorage storage, required String path,
    required VaultSchema schema, required PlaceRef ref,
    required Map<String, String> changes, String? targetSection});
Future<void> removePlace({required VaultStorage storage, required String path,
    required VaultSchema schema, required PlaceRef ref});
```

- [ ] **Step 1: 寫失敗的測試**（沿用 `_ChangedAfterRead`）：`editPlace`、`removePlace` 各一個成功案例；各一個「讀寫之間被改丟 `VaultEditConflict` 並保留對方內容」；沒有變更時用 `writeString` 會丟例外的假儲存，預期正常完成。
- [ ] **Step 2:** `flutter test test/storage/place_editor_test.dart`，預期失敗。
- [ ] **Step 3: 實作。** 把 `addPlace` 的 stat→read→轉換→stat→write 抽成私有函式，三者共用；結果與原文相同就不寫。
- [ ] **Step 4:** `flutter analyze && flutter test`，預期全過。
- [ ] **Step 5:** commit `編輯景點：寫入前比對`。

### Task 5: UI

**Files:**
- Modify: `lib/views/location/add_place_screen.dart`、`location_item_detail_screen.dart`、`location_detail_screen.dart`、`roadmap.md`、`README.md`
- Test: `test/edit_place_screen_test.dart`

**Interfaces:**
- Consumes: `locatePlace`、`editablePlaceValues`、`editPlace`、`removePlace`。
- Produces: `AddPlaceScreen({..., PlaceRef? editing})`（非 null 即編輯模式，儲存成功 `pop(true)`）；`LocationItemDetailScreen({required item, String? sourcePath, String? section, int occurrence = 0})` 改為 `ConsumerWidget`。

行為：
- 詳情頁在 `section` 與 `sourcePath` 都有值時，AppBar 有 tooltip「編輯」「刪除」兩個按鈕。
- 清單頁傳 `section`，`occurrence` 用**未篩選**的區塊清單計算（`mapEquals` 相同者中的順位）。
- 按任一按鈕時讀最新檔案呼叫 `locatePlace`；null 時顯示「這個景點無法在此修改：內容已變更，或由兩段合併顯示。請回清單重新整理，或到 Obsidian 修改」。
- 編輯模式：標題「編輯景點」；預填 `editablePlaceValues`（座標框為 `緯度, 經度`）；區塊預設 `ref.section`；不做重複檢查。
- 只有輸入值（trim 後）與預填值不同的欄位進 `changes`。座標框清空就是清除，不自動從網址帶回。網址有改、且地圖ID 或座標為空時才從新網址帶入。
- 刪除確認對話框：標題「刪除「名稱」？」，按鈕「取消」「刪除」。
- 成功後重新載入筆記、回到清單，訊息「已儲存「名稱」」／「已刪除「名稱」」。
- 衝突訊息沿用「檔案剛被修改，請再按一次儲存」；刪除用「檔案剛被修改，請再試一次」。`PlaceNotFoundException` 顯示上面的無法修改訊息。

- [ ] **Step 1: 寫失敗的 widget 測試。** 沿用 `add_place_screen_test.dart` 的 `_FakeSettings`、平台 channel mock、`settle`、`_ReadOnlyStorage`（複製到新檔，或抽到 `test/support/`）。案例：
  - 預填現值；改地址儲存後檔案只差該行，回到清單
  - 只加前後空白就儲存：檔案不變
  - 換區塊後清單顯示在新區塊
  - 只改網址：空的座標與地圖ID 被帶入；已有值的不覆蓋
  - 清空座標：經緯度行移除
  - 刪除按「取消」檔案不變；按「刪除」景點消失
  - 開啟詳情頁後檔案被改：按「編輯」顯示無法修改訊息
  - 寫入失敗：顯示「無法儲存」，表單內容保留，檔案不變
  - 篩選「已預約」時編輯同名同內容的第二筆，改到正確那一筆
- [ ] **Step 2:** `flutter test test/edit_place_screen_test.dart`，預期失敗。
- [ ] **Step 3: 實作。** 新增模式的行為不變，`add_place_screen_test.dart` 與 `share_import_screen_test.dart` 原樣通過。
- [ ] **Step 4:** `flutter analyze && flutter test && flutter build apk --debug`，預期全過。
- [ ] **Step 5:** `roadmap.md` 把「編輯既有景點項目」移到「已完成」（寫明：欄位、換區塊、刪除），第 1 項保留行程編輯；同時修正「新增景點清單筆記」為已可在分享匯入時建立。`README.md` 功能清單加「編輯、搬移、刪除景點」，TODO 改為「新增與編輯行程」。
- [ ] **Step 6:** commit `編輯景點：詳情頁入口與表單`。

### 完成後（使用者實機）

SAF 資料夾上編輯、搬移、刪除各一次，同步到電腦後在 Obsidian 確認內容。

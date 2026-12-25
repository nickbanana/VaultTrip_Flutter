# AI 協作第 1 次交付：讀取與規則 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 在 Claude app 點 AI 給的 https 連結，蕉遊開啟「提供給 AI」畫面，把指定的旅途資料連同格式規則複製或分享回對話。

**Architecture:** Android App Link 把網址交給 `MainActivity`，經既有的 share channel 進 Dart。`lib/services/ai/` 的純函式負責解析連結、組出文字、隱藏欄位、產生規則；畫面只提供開關、預覽、複製與分享。

**Tech Stack:** Flutter、Riverpod、`material_ui`、既有的 `NoteSharer` 與 `VaultStorage`、GitHub Pages。不新增套件。

**Spec:** `docs/superpowers/specs/2026-12-25-ai-collab-design.md`（這份只做讀取與規則；「接收 AI 的修改」是第 2 次交付）

## Global Constraints

- 從最新的 `origin/master` 開 `feat/ai-collab-read`；第一個 commit 是 spec 與這份計畫。
- 連結：`https://nickbanana.github.io/trip#<參數>`，網域與路徑只寫在 `ai_link.dart` 的常數與 manifest。
- 點連結只開畫面，不自動複製、不自動分享、不寫任何筆記。
- 可以修改的段落一律給完整原文，只把敏感欄位換成 `〔已隱藏N〕`；沒有「不含某些內容」的選項。
- 訂房代碼與委託人預設隱藏。
- 不改 schema。標題、欄位名稱、花費關鍵字從 `VaultSchema` 取，不寫死。
- 畫面 import `package:material_ui/material_ui.dart`；widget 測試的 `MaterialApp` 掛 `builder: legacyMaterialBridge`，用 `test/support/` 的 `syncVaultOverride`、`FakeSettings`。
- 介面文字用繁體中文。每個 task 結束時 `dart format lib test`、`flutter analyze` 無問題、相關測試通過。commit 訊息用中文並附 attribution，不 push。

## Review Focus

1. 區塊標題含 `/`、emoji，或筆記在子資料夾：連結產生後解得回來，段落名稱也切得對。（Task 2、3）
2. AI 沒照抄，連結寫了沒編碼的中文，或結尾多了標點：照樣開對資料，或列出看不懂的部分，不閃退。（Task 2）
3. 同一天寫在兩份筆記：兩份都輸出，並看得出各在哪份。（Task 4）
4. app 還沒開、筆記還在讀的時候點連結：先顯示讀取中，讀完自動出現內容。（Task 6）
5. 來回好幾次、連點好幾個連結：不會疊一堆「提供給 AI」畫面。（Task 7）

## 檔案

| 檔案 | 責任 |
| --- | --- |
| `docs/app-link/`（新） | 要放到 GitHub Pages repo 的檔案與設定步驟 |
| `AndroidManifest.xml`、`MainActivity.kt`、`share_channel.dart`（改） | 接收連結 |
| `lib/services/ai/ai_link.dart`（新） | 連結解析與產生 |
| `lib/services/ai/ai_segment.dart`（新） | 段落名稱、版本碼、包裝 |
| `lib/services/ai/ai_mask.dart`（新） | 隱藏欄位 |
| `lib/services/ai/ai_export.dart`（新） | 依請求組出文字 |
| `lib/services/ai/ai_guide.dart`（新） | 完整規則與簡短提醒 |
| `lib/providers/ai_provider.dart`（新） | 收集旅途資料、記住規則雜湊 |
| `lib/views/ai/ai_provide_screen.dart`（新） | 「提供給 AI」畫面 |
| `main.dart`、設定頁、單日頁、行程頁、待選行程頁（改） | 路由與入口 |

---

### Task 1: 確認 Claude 點連結會開蕉遊（不通就停）

**Files:** Create `docs/app-link/README.md`、`docs/app-link/site/.nojekyll`、`docs/app-link/site/.well-known/assetlinks.json`、`docs/app-link/site/trip/index.html`；Modify `android/app/src/main/AndroidManifest.xml`、`MainActivity.kt`、`lib/services/share/share_channel.dart`；Test `test/share/share_channel_test.dart`

**Interfaces — Produces:**
- `ShareChannel.listen(void Function(String text) onShare, {void Function(Uri link)? onLink})`
- channel 新增 `takeLink`（回傳字串或 null，取走即清除）與通知 `linkAvailable`

- [ ] **Step 1:** 在 `share_channel_test.dart` 加測試，寫法沿用同檔案的 mock：
  - `啟動時取走連結`：`takeLink` 回傳 `https://nickbanana.github.io/trip#index`，`onLink` 收到一次，`uri.fragment == 'index'`。
  - `收到 linkAvailable 再取一次`、`連結與分享互不影響`（只有連結時 `onShare` 沒被呼叫）。
- [ ] **Step 2:** `flutter test test/share/share_channel_test.dart`，預期新測試失敗（沒有 `onLink`）。
- [ ] **Step 3:** 實作 Dart 端。無法解析成 `Uri` 的字串忽略。
- [ ] **Step 4:** Kotlin：`pendingLink` 比照 `pendingShare`，在 `onCreate`（同樣排除重建與最近使用清單）與 `onNewIntent` 設定；只收 `ACTION_VIEW`、scheme `https`、host `nickbanana.github.io`、path `/trip` 或 `/trip/`，取 `intent.dataString`。
- [ ] **Step 5:** Manifest：在 `MainActivity` 加

```xml
<meta-data android:name="flutter_deeplinking_enabled" android:value="false"/>
<intent-filter android:autoVerify="true">
    <action android:name="android.intent.action.VIEW"/>
    <category android:name="android.intent.category.DEFAULT"/>
    <category android:name="android.intent.category.BROWSABLE"/>
    <data android:scheme="https" android:host="nickbanana.github.io" android:path="/trip"/>
    <data android:path="/trip/"/>
</intent-filter>
```

- [ ] **Step 6:** 寫網站檔案。`assetlinks.json` 用 relation `delegate_permission/common.handle_all_urls`，先放兩筆：正式版 `io.github.nickbanana.vaulttrip`（Nick 提供的 Play 應用程式簽署金鑰 SHA-256）與暫時的 `io.github.nickbanana.vaulttrip.e2e`（`keytool -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey -storepass android` 的 SHA-256）。`trip/index.html` 只有靜態文字「請用裝了蕉遊的手機開啟這個連結」，沒有 script。README 寫建 repo、開 Pages、更換指紋的步驟。
- [ ] **Step 7（Nick）:** 建公開 repo `nickbanana.github.io`，放上 `site/` 的內容並開啟 Pages。確認 `curl -i https://nickbanana.github.io/.well-known/assetlinks.json` 回 200 且是 JSON。
- [ ] **Step 8（實機）:** 暫時在 `onLink` 用 `debugPrint` 印出網址，安裝 debug 版。`adb shell pm verify-app-links --re-verify io.github.nickbanana.vaulttrip.e2e` 後執行 `adb shell pm get-app-links io.github.nickbanana.vaulttrip.e2e`，預期 `verified`。在 Claude app 點 `https://nickbanana.github.io/trip#day=2027-02-20`，冷啟動與已開啟各一次，都直接開 app 且印出的網址含 `#day=2027-02-20`。
- [ ] **Step 9（判斷）:** 沒有直接開 app，或 `#` 後面不見了，就停止並回報 Nick，不做後面的 task。通過後移除 `debugPrint` 與 `assetlinks.json` 的 e2e 那筆，commit `feat: 接收 https 連結（AI 協作用）`。

---

### Task 2: 連結解析與產生

**Files:** Create `lib/services/ai/ai_link.dart`；Test `test/ai/ai_link_test.dart`

**Interfaces — Produces:**

```dart
sealed class AiRequest {}            // 全部實作 == 與 hashCode
class AiIndex, AiTodos, AiShopping, AiWishlist, AiGuideRequest extends AiRequest {}
class AiDays extends AiRequest { final DateTime from, to; }
class AiSection extends AiRequest { final String note, heading; }
class AiPlaces extends AiRequest { final String? list; final bool unscheduled; }
class AiPlace extends AiRequest { final String list, name; }
class AiWish extends AiRequest { final String name; }
typedef AiLink = ({List<AiRequest> requests, List<String> unknown});
AiLink? parseAiLink(Uri uri);        // 不是我們的網域與路徑時為 null
Uri buildAiLink(List<AiRequest> requests);
```

- [ ] **Step 1:** 寫測試：
  - `每種請求產生後解回來相同`，包含 `AiSection('旅途/行程-東京', '🛍️ 購物/代購事項')`、`AiPlace('景點-東京', 'A&B=C (本店) 100%')`；產生的網址字串不含空白、`(`、`)`。
  - `合併`：`#day=2027-02-20&todos&places=景點-東京&unscheduled`（中文未編碼）得到三個請求，places 的 `unscheduled` 為 true。
  - `日期區間`：`2027-02-20..2027-02-22`；起訖顛倒時對調；超過 31 天、`2027-02-30`、`day=` 進 `unknown`。
  - `結尾標點`：`#day=2027-02-20)`、`#index。` 去掉結尾的 `)`、`。`、`，`、`.` 再解析。
  - `看不懂`：`#foo=1` 得到 `[AiIndex()]` 與 `['foo=1']`；空的 fragment 得到 `[AiIndex()]`、沒有 unknown；壞的百分比編碼 `%E4%` 進 `unknown`，不丟例外。
  - `別的網域與路徑回傳 null`。
- [ ] **Step 2:** `flutter test test/ai/ai_link_test.dart`，預期編譯失敗。
- [ ] **Step 3:** 實作。先以 `&` 切、以第一個 `=` 切，再解碼，`section`／`place` 解碼後以第一個 `#` 切；重複的請求只留一個。結尾標點只在原字串解析失敗時才去掉，名稱本來就以 `)` 結尾時不受影響（產生時已編碼）。
- [ ] **Step 4:** 測試通過，commit `feat: AI 協作連結的解析與產生`。

---

### Task 3: 段落格式與隱藏欄位

**Files:** Create `lib/services/ai/ai_segment.dart`、`lib/services/ai/ai_mask.dart`；Test `test/ai/ai_segment_test.dart`、`test/ai/ai_mask_test.dart`

**Interfaces — Produces:**

```dart
String aiVersion(String raw);                       // CRLF→LF 後的 UTF-8，32 位元 FNV-1a，8 位小寫十六進位
String dayTarget(DateTime date);                    // day/2027-02-20
String sectionTarget(String notePath, String heading); // section/行程-東京#✈️ 航班資訊
String placeTarget(String listPath, String name);   // place/景點-東京#淺草寺
String wishTarget(String name);                     // wish/谷根千散步
String wrapSegment({required String target, required String raw, required String shown});
String wrapReference(String title, String body);    // @@參考 <title>（不能修改） … @@參考 end

typedef AiMasked = ({String text, int bookingCodes, int clients});
AiMasked maskFields(String raw, {required bool hideBookingCodes, required bool hideClients});
```

- [ ] **Step 1:** 寫測試：
  - `aiVersion`：`''` → `811c9dc5`、`'foobar'` → `bf9cf968`；CRLF 與 LF 版本相同。
  - `wrapSegment` 開頭是 `@@蕉遊 day/2027-02-20 v=xxxxxxxx`，結尾是 `@@蕉遊 end`；版本用 `raw` 算，內容用 `shown`。路徑去掉 `.md`。
  - `maskFields`：`  - 訂房代碼：DEMO-12345` → `  - 訂房代碼：〔已隱藏1〕`；`預約代碼`、`Confirmation: X` 也換；`  - 委託：小明`、`委託人：` 接著編號為 2、3；空值不換；`交通委託辦理` 這種一般文字不換；縮排與 CRLF 保留。
  - 開關關掉時不換文字，但 `bookingCodes`、`clients` 照樣回報數量。
- [ ] **Step 2:** 跑測試，預期編譯失敗。
- [ ] **Step 3:** 實作。欄位名稱用 `confirmationKeys` 與 `委託`、`委託人`，不分大小寫，接受全形半形冒號與項目符號。
- [ ] **Step 4:** 測試通過，commit `feat: AI 協作的段落格式與隱藏欄位`。

---

### Task 4: 組出要給 AI 的內容

**Files:** Create `lib/services/ai/ai_export.dart`；Test `test/ai/ai_export_test.dart`

**Interfaces — Consumes:** Task 2、3；`findDayBlocks`、`findTextSections`、`findPlaceBlocks`、`dayDateOf`、`placesOnDay`、`listedPlacesOf`、`collectWishlist`。

**Interfaces — Produces:**

```dart
class AiVaultData {
  final List<ParsedNote> notes;
  final Map<String, String> contents;   // 路徑 → 原文（行程、景點清單、待選行程）
  final VaultSchema schema;
  final VaultLinkIndex index;
  final String? wishlistFolder;
}
class AiExportOptions { final bool hideBookingCodes, hideClients, includePlaceRefs; } // 預設都是 true，有 copyWith
class AiExport { final String text; final List<String> titles; final int bookingCodes, clients; final List<String> missing; }
AiExport buildAiExport({required AiVaultData data, required List<AiRequest> requests,
    AiExportOptions options = const AiExportOptions(), required String reminder});
```

`text` 以 `reminder` 開頭；`titles` 是畫面上的摘要（`2/20（六）`、`待辦事項`）。

- [ ] **Step 1:** 用 `docs/sample-trip` 的檔案寫測試：
  - `單日`：3/12 的段落內容等於 `findDayBlocks` 的原文；後面有 `@@參考 景點（不能修改）`，含「淺草寺」與地址；`includePlaceRefs: false` 時沒有。
  - `多天`：`3/14..3/17` 有 14、15、16 三段，`missing` 有 `2027-03-17`，文字裡寫「還沒有這天：2027-03-17」。
  - `同一天在兩份筆記`：兩段都在，每段前一行是 `筆記：<路徑去掉 .md>`；只有一份時也寫。
  - `區塊`：住宿的訂房代碼是 `〔已隱藏1〕`，全文不含 `DEMO-12345`；關掉隱藏就有。
  - `待辦與代購`：代購同時有 `行程-東京春遊` 與 `代購清單` 兩段，不含「小明」。
  - `景點列表`：在 `@@參考` 裡，欄位為名稱、類別、地址、備註、已預約、排在哪天，不含座標；`unscheduled` 有上野公園、沒有淺草寺。
  - `單一景點`、`待選列表`、`單一待選`：各自的段落名稱正確，全文與原文相同。
  - `總覽`：列出 3/12–3/16、每個行程筆記的區塊、景點清單、待選行程；抽出全部連結再 `parseAiLink`，都沒有 unknown，逐一 `buildAiExport` 都沒有 missing。
  - `找不到`：景點、筆記、區塊不存在，以及同一份清單有兩個同名景點，都進 `missing` 並寫在文字裡。
  - `參考內容也會隱藏`：景點備註有 `預約代碼：ABC` 時不外流。
- [ ] **Step 2:** 跑測試，預期編譯失敗。
- [ ] **Step 3:** 實作。每種請求一個私有函式。行程沒有標題日期的單日不輸出。景點列表與總覽的連結用 `buildAiLink` 產生。`AiGuideRequest` 在這裡忽略，由 Task 6 處理。
- [ ] **Step 4:** 測試通過，commit `feat: 組出提供給 AI 的旅途資料`。

---

### Task 5: 給 AI 的規則

**Files:** Create `lib/services/ai/ai_guide.dart`；Test `test/ai/ai_guide_test.dart`

**Interfaces — Produces:** `const int aiGuideVersion = 1;`、`String aiReminder();`、`String buildAiGuide(VaultSchema schema);`

`aiReminder()` 固定為：

```text
【蕉遊旅途資料】規則版本 1
要修改時：只回傳有改的段落，每段整段重寫，放在一個程式碼區塊裡，
保留 @@蕉遊 開頭的行與〔已隱藏N〕，沒改的行照抄。
需要更多資料：https://nickbanana.github.io/trip#index
```

- [ ] **Step 1:** 寫測試：
  - 內建 schema 的規則不超過 2,500 字元，含每個行程區塊標題、花費關鍵字、分類、每種連結參數、`@@蕉遊 end`、`〔已隱藏N〕`、`new`。
  - 規則裡的每個範例網址都能 `parseAiLink`，沒有 unknown。
  - 把 schema 的「🚇 交通安排」改名後，規則出現新標題、沒有舊標題。
  - schema 沒有待辦、住宿、代購區塊時，不出現對應的寫法說明。
- [ ] **Step 2:** 跑測試，預期編譯失敗。
- [ ] **Step 3:** 實作，內容依 spec 第 3 節的六點，順序相同，每點一個 `##`。筆記寫法用一個完整的單日範例，加上待辦、住宿、代購各一筆範例；單日標題由 `dayItem.header` 組出。
- [ ] **Step 4:** 測試通過，commit `feat: 依 schema 產生給 AI 的規則`。

---

### Task 6: 「提供給 AI」畫面

**Files:** Create `lib/providers/ai_provider.dart`、`lib/views/ai/ai_provide_screen.dart`；Test `test/ai/ai_provide_screen_test.dart`

**Interfaces — Produces:**
- `final aiVaultDataProvider = FutureProvider<AiVaultData>(...)`：等 `parsedNotesProvider`、schema、連結索引、待選資料夾都載入後，用 `noteContentProvider` 讀原文。
- `final aiGuideCopiedProvider`（`AsyncNotifier<String?>`，存 `SharedPreferencesAsync` 的 `ai_guide_copied`）：上次複製的規則的 `aiVersion`；`Future<void> markCopied(String guide)`。
- `AiProvideScreen({required AiLink link})`，`static const routeName = 'ai-provide'`，`static Route<void> route(AiLink link)`。

- [ ] **Step 1:** 寫 widget 測試：
  - 開 3/12 加待辦：看到摘要、字數、預覽全文；這時剪貼簿與假的 `NoteSharer` 都沒被呼叫。
  - 按「複製」：剪貼簿等於預覽全文，顯示「已複製，回到 AI 貼上」。按「分享」：`shareText` 收到同樣的文字。
  - 住宿區塊：開關顯示「隱藏訂房代碼（1 處）」，關掉後預覽出現代碼；數量是 0 的開關不顯示。
  - 有 `unknown` 或 `missing`：上方列出「看不懂」「找不到」的項目。
  - 只有 `guide`：顯示完整規則，沒有開關，複製後 `aiGuideCopiedProvider` 更新；`guide` 和其他請求合併時，規則放最前面。
  - 筆記讀取用 `Completer` 卡住：先顯示讀取中，完成後不用操作就出現內容，讀取時按鈕停用。
  - 沒選資料夾：「請先選擇旅途資料夾」；讀取失敗：「無法讀取筆記：…」。
- [ ] **Step 2:** 跑測試，預期編譯失敗。
- [ ] **Step 3:** 實作。預覽用可捲動的 `SelectableText`；底部固定「複製」「分享」。說明文字：「只會隱藏欄位裡的代碼，寫在其他文字裡的不會，送出前請看一下。送出後由對方的 app 處理。」開關不記住，每次都從預設（隱藏）開始。
- [ ] **Step 4:** 測試通過，commit `feat: 「提供給 AI」畫面`。

---

### Task 7: 連結路由與 app 內入口

**Files:** Modify `lib/main.dart`、`lib/views/settings/settings_screen.dart`、`lib/views/itinerary/day_screen.dart`、`itinerary_detail_screen.dart`、`wishlist_screen.dart`；Test `test/ai/ai_entry_test.dart`

- [ ] **Step 1:** 寫測試：
  - 用 mock channel 送連結給 `MainPage`：開啟「提供給 AI」。連送三次：返回一次就回到原本的頁面。
  - 編輯單日到一半收到連結：返回後打到一半的內容還在。
  - 解析為 null 的連結不開畫面。
  - 設定頁「AI 協作」有「複製給 AI 的規則」（開 `AiGuideRequest`）與「提供旅途總覽」（開 `AiIndex`）。沒複製過顯示「貼進 Claude 專案的指示，設定一次就好」；雜湊不同時顯示「規則有更新，請重新複製」。
  - 單日頁開 `AiDays(當天, 當天)`、行程頁開那份筆記第一天到最後一天、待選行程頁開 `AiWishlist`，tooltip 都是「提供給 AI」。沒有日期的單日與行程不顯示入口。
- [ ] **Step 2:** 跑測試，預期失敗。
- [ ] **Step 3:** 實作。收到連結時先 `popUntil` 最上層不是 `AiProvideScreen.routeName`，再 push 到根導覽器。行程頁的天數超過 31 天時，只帶前 31 天。圖示用 `Icons.auto_awesome_outlined`；單日頁標題列已經很滿，把「提供給 AI」與「匯出這一天」合併成一個分享選單，確認標題仍看得到「3/14（日）」，並同步修改用到「匯出這一天」tooltip 的測試。
- [ ] **Step 4:** 跑 `flutter test test/ai test/day_screen_test.dart test/export_day_screen_test.dart test/itinerary_list_actions_test.dart`，通過後 commit `feat: AI 協作的連結路由與入口`。

---

### Task 8: 範例、文件與完整驗證

**Files:** Modify `test/sample_trip_test.dart`、`docs/sample-trip.md`、`README.md`、`roadmap.md`、`docs/writing-guide.md`、`docs/device-verification.md`、`docs/release-ci.md`

- [ ] **Step 1:** `sample_trip_test.dart` 加一組「提供給 AI」：總覽的每個連結都拿得到內容；3/12–3/16 每天都有段落；預設輸出不含 `DEMO-12345`、`小明`。
- [ ] **Step 2:** `sample-trip.md` 功能對照加一列，附可直接點的範例連結（`#day=2027-03-12&todos`）。README 加功能；roadmap 列出第 2 次交付；writing-guide 說明哪些欄位會隱藏；release-ci 記下換簽署金鑰時要更新 `assetlinks.json`。
- [ ] **Step 3:** `device-verification.md` 新增一節：正式版安裝後驗證狀態是 `verified`、Claude 點連結（冷啟動、已開啟、編輯到一半）、複製與分享各走一次完整來回、分享是接續原對話還是開新對話、長內容（整趟行程）分享不閃退、從最近使用清單回來不重開、原本的地圖與 Tabelog 分享正常、規則貼進 Claude 專案後它會給正確連結並照格式回傳。
- [ ] **Step 4:** 跑 `dart format --output=none --set-exit-if-changed lib test`、`flutter analyze`、`flutter test`，全部通過後 commit `docs: AI 協作的範例與說明`。
- [ ] **Step 5（實機）:** 用真的 Claude 對話改一次行程，記下它沒照格式的地方，調整 `ai_guide.dart`。結果寫進 `device-verification.md`，作為第 2 次交付的依據。

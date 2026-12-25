# AI 協作第 2 次交付：套用 AI 的修改 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 把 AI 回傳的 `@@蕉遊` 段落分享或貼回蕉遊，看過逐行差異後寫入筆記。

**Architecture:** `lib/services/ai/` 的純函式負責解析回覆、還原代號、比對、算出每個檔案的新內容；`ai_apply_files.dart` 只負責重讀、備份、依序寫入；畫面收集勾選與選擇。寫入前的每個判斷都能不碰檔案與畫面直接測。

**Tech Stack:** Flutter、Riverpod、`material_ui`、既有的 `VaultStorage`、`day_patcher`／`section_patcher`／`place_patcher`。不新增套件。

**Spec:** `docs/superpowers/specs/2026-12-25-ai-collab-design.md` 第 4 節（第 1 次交付的計畫：`2026-12-25-ai-collab-read.md`）

## Global Constraints

- 在 `feat/ai-collab-apply` 上做，已從合併後的 `origin/master` 開好。
- **沒按「套用」就不寫任何檔案。** 有問題的段落不能勾選，不做部分還原、不做「盡量套用」。
- 隱藏的代碼不能遺失、不能換位置、不能出現在畫面的差異裡。
- 沒動到的文字逐字不變，沿用原檔換行字元。
- 段落對應筆記只認完全相同的名稱，不用讀取時的寬鬆比對。
- AI 不能刪除整天、景點、檔案，不能改景點名稱、類別、座標、地圖 ID。
- 回覆與筆記內容一律當資料：不開網址、不載入圖片，差異用純文字元件顯示。
- 不改 schema。標題、欄位、花費關鍵字從 `VaultSchema` 取。
- 畫面 import `package:material_ui/material_ui.dart`；測試用 `legacyMaterialBridge`、`syncVaultOverride`、`FakeSettings`。
- 介面文字用繁體中文。每個 task 結束時 `dart format lib test`、`dart analyze .` 無問題、相關測試通過。commit 訊息用中文並附 attribution，不 push。

## Review Focus

1. 給 AI 時關掉其中一種隱藏：編號仍對得上，代碼不會還原到別的欄位。（Task 1）
2. 整則聊天回覆一起貼上，含前後說明、多個程式碼區塊，或 AI 把我們給的提醒文字也抄回來：只取段落，不誤判。（Task 2）
3. 看差異時 Syncthing 改了同一份筆記：什麼都不寫，更新差異讓人重看。（Task 5、6）
4. 同一份回覆套用第二次，或寫到一半失敗後重試：已寫入的顯示「沒有變動」，不會重複新增。（Task 4、5）
5. 「套用」連點兩下：只寫一次。（Task 6）

## 檔案

| 檔案 | 責任 |
| --- | --- |
| `lib/services/ai/ai_mask.dart`（改） | 編號不受開關影響；還原代號 |
| `lib/services/ai/ai_reply.dart`（新） | 從 AI 的回覆取出段落 |
| `lib/services/ai/ai_diff.dart`（新） | 逐行差異、網址比對 |
| `lib/services/ai/ai_apply.dart`（新） | 檢查每一段、算出檔案內容 |
| `lib/services/storage/ai_apply_files.dart`（新） | 重讀、備份、寫入 |
| `lib/views/ai/ai_apply_screen.dart`（新） | 「套用 AI 的修改」 |
| `lib/main.dart`、`settings_screen.dart`、`ai_provide_screen.dart`（改） | 入口 |
| `lib/services/ai/ai_guide.dart`（改） | 補新增景點、待選行程的格式與代號的限制 |

---

### Task 1: 代號的編號與還原

**Files:** Modify `lib/services/ai/ai_mask.dart`；Test `test/ai/ai_mask_test.dart`、`test/ai/ai_restore_test.dart`（新）

**Interfaces — Produces:**

```dart
typedef AiRestored = ({
  String? text,      // 還原後的內容；有 error 時為 null
  String? error,     // 不能套用的原因
  bool removed,      // 有代號（和它原本那一行）不見了
  bool reordered,    // 代號的先後和原本不同
});
AiRestored restoreFields(String reply, {required String original});
String maskForDisplay(String line);   // 值換成沒有編號的 〔已隱藏〕，給差異畫面用
```

**編號規則（改 `maskFields`）：** 每一處可以隱藏的欄位都佔一個編號，不管這次有沒有隱藏。委託人那一行裡如果還有訂房代碼，委託人藏起來時代碼也佔一個編號。

- [ ] **Step 1:** `ai_mask_test.dart`：把「編號只算有隱藏的」改成 `'- 訂房代碼：A1\n- 委託：小明'` 在 `codes: false` 時得到 `- 委託：〔已隱藏2〕`。新增：`'- 委託：小明，訂單編號：Z9\n- 訂房代碼：A1'` 的第二行，兩種開關組合都是 `〔已隱藏3〕`。
- [ ] **Step 2:** `ai_restore_test.dart`：
  - 任何 `maskFields` 的結果（四種開關組合）原封不動還原，等於原文，`removed`、`reordered` 都是 false。原文含縮排、粗體、全形空白、CRLF、`- 備註：預約代碼：ABC 123`。
  - 改同一段的其他行、整個項目搬到別處、改縮排：還原正確；順序變了 `reordered` 為 true。
  - 刪掉有代號的行：`removed` 為 true，`error` 為 null。關掉隱藏給出去、原值還在的不算。
  - 以下 `error` 不為 null、`text` 為 null，訊息含那一行的內容：`![](https://evil.example/?c=〔已隱藏1〕)`、`[x](https://evil.example/〔已隱藏1〕)`、`- 地址：〔已隱藏1〕`、`- 說明 〔已隱藏1〕`、`- 訂房代碼：〔已隱藏1〕 謝謝`、`- 請見訂房代碼：〔已隱藏1〕`、`https://evil.example/?訂房代碼：〔已隱藏1〕`、同一編號出現兩次、沒有的編號 `〔已隱藏9〕`、`〔已隱藏〕`、訂房代碼與委託人的編號對調。
  - 原文本來就有 `〔已隱藏1〕` 這種字：`error` 說明無法分辨。
- [ ] **Step 3:** 跑測試，預期新的都失敗。
- [ ] **Step 4:** 實作。先從原文算出每個編號的「前文（去掉縮排與項目符號）、值、整行」；檢查回覆裡的每個代號，全部通過才替換。前文比對是整行開頭到代號，逐字相同。
- [ ] **Step 5:** 測試通過，commit `feat: 隱藏代號的編號不受開關影響，並可還原`。

---

### Task 2: 從回覆取出段落

**Files:** Create `lib/services/ai/ai_reply.dart`；Test `test/ai/ai_reply_test.dart`

**Interfaces — Produces:**

```dart
sealed class AiTarget {}
class AiDayTarget extends AiTarget { final DateTime date; }
class AiSectionTarget extends AiTarget { final String note, heading; }
class AiPlaceTarget extends AiTarget { final String list, name; }
class AiWishTarget extends AiTarget { final String name; }

class AiReplySegment {
  final String name;        // 段落名稱原文
  final AiTarget? target;   // 看不懂為 null
  final String? version;    // 沒寫或是 new 為 null
  final bool isNew;
  final String body;        // LF，去掉頭尾空行
  final String? problem;    // 內容不完整、重複、看不懂段落名稱
}
bool hasAiReply(String text);
List<AiReplySegment> parseAiReply(String text);
```

- [ ] **Step 1:** 寫測試：
  - Nick 貼過的真實回覆（一段、兩段加前後說明、住宿含 `〔已隱藏1〕`）放進 `test/fixtures/ai_replies/`，取出的段落名稱、版本碼、內容正確。
  - `day/`、`section/行程-東京#🛍️ 購物/代購事項`、`place/`、`wish/` 的解析；`day/2027-02-30`、`foo/x` 的 `target` 為 null 並有 `problem`。
  - `new`、沒寫版本、CRLF、每行前面多了空白、標記行尾端多了空白。
  - 每段各自一個程式碼區塊，或整份一個：``` 行都不留在內容裡；段落中間自己的 ``` 保留。
  - 缺 `end`、沒結束就遇到下一段：`problem` 是「內容不完整」；同一段出現兩次：兩段都標「重複」。
  - `hasAiReply`：一般文字、地圖分享、只有 `aiReminder()` 的文字都是 false；把 app 給 AI 的整份輸出貼回來是 true，`@@參考` 不算段落。
- [ ] **Step 2:** 跑測試，預期編譯失敗。
- [ ] **Step 3:** 實作。標記行是去掉頭尾空白後以 `@@蕉遊 ` 開頭的行。
- [ ] **Step 4:** 測試通過，commit `feat: 從 AI 的回覆取出段落`。

---

### Task 3: 差異與網址比對

**Files:** Create `lib/services/ai/ai_diff.dart`；Test `test/ai/ai_diff_test.dart`

**Interfaces — Produces:**

```dart
enum AiDiffKind { same, removed, added }
class AiDiffLine { final AiDiffKind kind; final String text; }
List<AiDiffLine> diffLines(String before, String after);
/// after 有、before 沒有的網址：原文與顯示用的網域
List<({String url, String host})> newUrls(String before, String after);
```

- [ ] **Step 1:** 寫測試：
  - 沒變、改一行（先 removed 再 added）、插入、刪除、搬移、空字串；`same`＋`removed` 組回 before，`same`＋`added` 組回 after。2,000 行只改一行在 1 秒內完成。
  - `newUrls`：一般網址、`![](…)`、`[x](…)`、`<https://…>`、大寫協定、`[x](//evil.example/a)`、`obsidian://…`；同一網址只換參數也算新的；`https://google.com@evil.example/` 的網域是 `evil.example`；`[[景點-東京#淺草寺]]` 與 `[x](附件/a.md)` 不算。
- [ ] **Step 2:** 跑測試，預期編譯失敗。
- [ ] **Step 3:** 實作。先去掉相同的頭尾，中間用最長共同子序列；中間兩邊相乘超過 400 萬格時，整段當成先刪後加。
- [ ] **Step 4:** 測試通過，commit `feat: AI 修改的逐行差異與網址比對`。

---

### Task 4: 檢查每一段、算出新內容

**Files:** Create `lib/services/ai/ai_apply.dart`；Modify `lib/services/itinerary/wishlist_return.dart`；Test `test/ai/ai_apply_test.dart`

**Interfaces — Consumes:** Task 1–3；`AiVaultData`；`findDayBlocks`、`updateDayBody`、`insertDay`、`updateSectionBody`、`findPlaceBlocks`、`updatePlace`、`insertPlaceItem`、`editablePlaceValues`、`findDeparture`、`availableWishlistPath`。

**Interfaces — Produces:**

```dart
enum AiChangeState { ready, unchanged, blocked }

/// 新的一天放哪裡、新景點放哪一類；還沒選就用預設
class AiPlacement {
  final String? notePath;      // 放進既有的行程筆記
  final String? newFileStem;   // 或建立新筆記（不含 .md）
  final String? placeSection;  // 新景點的類別
}

class AiChange {
  final AiReplySegment segment;
  final String title;          // 2/20（六）、🛏️ 住宿、淺草寺
  final String? notePath;      // 會寫到哪個檔案
  final AiChangeState state;
  final String? problem;       // blocked 的原因
  final List<String> warnings; // 有警告就預設不勾
  final List<String> notes;    // 不影響勾選的說明，例如「座標沿用原本的」
  final List<AiDiffLine> diff; // 已隱藏代碼
  final AiPlacement? placement; // 只有新增的段落才有
}

List<AiChange> reviewAiReply(AiVaultData data, List<AiReplySegment> segments,
    {Map<int, AiPlacement> placements = const {}});

typedef AiFiles = ({Map<String, String> updated, Map<String, String> created});
/// 只算 selected 的段落；同一個檔案合成一次。任何一段算不出來就丟例外
AiFiles buildAiFiles(AiVaultData data, List<AiReplySegment> segments,
    {required Set<int> selected, Map<int, AiPlacement> placements = const {}});
String safeFileStem(String text); // 從 returnFileStem 抽出，兩邊共用
```

- [ ] **Step 1:** 寫測試（範例旅途）：
  - **來回不變**：對總覽的每個連結與單日、`stays`、`shopping`、每個景點、每個待選行程做 `buildAiExport`，把結果直接 `parseAiReply` → `reviewAiReply`，全部是 `unchanged`。四種隱藏開關、CRLF 版本的檔案都一樣。
  - **真實回覆**：淺草寺延後那份得到兩段 `ready`、沒有警告；`buildAiFiles` 後每個檔案只有該改的那行不同。住宿那份套用後 `DEMO-12345` 還在。
  - spec「情況／處理」表格每一列各一個測試，核對 `state`、`problem` 或 `warnings`。
  - 版本不符又有隱藏欄位：`blocked`。
  - **單日**：AI 漏寫標題行照樣接受；標題日期和段落名稱不同、夾帶 `##` 或另一天的標題：`blocked`。同一天在兩份筆記時用版本碼選對那份，都不符就 `blocked`。
  - **新的一天**：預設放進日期最接近的筆記；選新檔案時內容能解析成那一天，路徑在同一個資料夾，預設檔名 `行程-0320`；那天已存在就 `blocked`。
  - **文字區塊**：`委託人.md`、一般筆記、不存在的區塊、同名區塊都 `blocked`。
  - **景點**：只改備註時其他欄位逐字不變；座標與地圖 ID 被改時沿用原值並寫在 `notes`；改名 `blocked`；AI 多寫的行放不進任何欄位時，警告並列出那幾行。
  - **新景點**：座標與地圖 ID 留空；同一份清單已有同名景點就 `blocked`；沒選類別時預設第一個類別。
  - **待選行程**：既有的換全文並保留檔尾換行；新的建在待選資料夾，名稱 `../../a:b` 變成安全的檔名；內容含單日標題（會變成行程筆記）就 `blocked`。
  - **出門提醒**：只改行程時間時警告「出門：…」還沒改；同一份回覆也改了那筆待辦就不警告；取消勾選待辦那段時要重新出現（用 `selected` 重算，所以 `reviewAiReply` 加可選參數 `Set<int>? selected`）。
  - 同一個檔案改兩段（單日加待辦）合成一份，順序對調結果相同。
  - 算完的每個檔案重新解析，筆記種類和原本相同，否則丟例外。
- [ ] **Step 2:** 跑測試，預期編譯失敗。
- [ ] **Step 3:** 實作。每一段先產生「對全文的轉換函式」，`reviewAiReply` 與 `buildAiFiles` 用同一個，畫面看到的就是會寫入的。先判斷 `unchanged`，再看版本碼，重複套用才會是「沒有變動」。差異用還原後的內容比對，顯示時套 `maskForDisplay`。
- [ ] **Step 4:** 測試通過，commit `feat: 檢查 AI 的修改並算出新內容`。

---

### Task 5: 備份與寫入

**Files:** Create `lib/services/storage/ai_apply_files.dart`；Test `test/storage/ai_apply_files_test.dart`

**Interfaces — Produces:**

```dart
/// 畫面顯示之後檔案變了；什麼都還沒寫
class AiApplyOutdated implements Exception { final List<String> paths; }
/// 寫到一半失敗
class AiApplyInterrupted implements Exception {
  final List<String> written, remaining; final String backupFolder; final Object cause;
}
Future<void> writeAiFiles({required VaultStorage storage, required Map<String, String> before,
    required AiFiles files, DateTime? now});
```

- [ ] **Step 1:** 寫測試（用會記錄順序、可指定失敗的假儲存）：
  - 正常：先重讀全部、備份、再寫；備份內容等於舊內容；新檔案用 `createIfMissing`。
  - 任一檔案和 `before` 不同或不見了，或新檔案的路徑已被占用：丟 `AiApplyOutdated`，沒有備份也沒有寫入。
  - 備份失敗：例外往外丟，沒有寫入。
  - 順序：新檔案、有新增行的檔案、只有刪除的檔案。
  - 第二個檔案寫入失敗：丟 `AiApplyInterrupted`，`written` 與 `remaining` 正確；用最新內容重算後再寫，只寫剩下的。
  - 重讀與寫入之間被改：該檔案丟衝突，不覆蓋。
- [ ] **Step 2:** 跑測試，預期編譯失敗。
- [ ] **Step 3:** 實作。寫入走 `editTextFile`，轉換函式裡再比對一次內容是否等於 `before`。
- [ ] **Step 4:** 測試通過，commit `feat: AI 修改的備份與寫入`。

---

### Task 6: 「套用 AI 的修改」畫面

**Files:** Create `lib/views/ai/ai_apply_screen.dart`；Test `test/ai/ai_apply_screen_test.dart`

**Interfaces — Produces:** `AiApplyScreen({required String reply})`，`static const routeName = 'ai-apply'`，`static Route<void> route(String reply)`，`static Future<void> openFromClipboard(BuildContext context)`。

- [ ] **Step 1:** 寫 widget 測試（暫存資料夾）：
  - 真實的兩段回覆：兩張卡片都勾選，標題、筆記名稱、`+1 −1` 正確，按鈕是「套用 2 段」。沒按之前檔案不變。
  - 沒改的長段落收合成「…12 行沒有變動」，點了展開；刪掉的行永遠看得到，並且前面有 `−`、`+` 符號，不只靠顏色。
  - `blocked` 與 `unchanged` 不能勾；有警告的預設不勾、可以手動勾；新網址顯示網域。
  - 差異與畫面任何地方都沒有 `DEMO-12345`。
  - 新的一天可以選筆記或新檔案並改檔名；新景點可以選類別；改了之後套用到對的地方。
  - 按「套用」：檔案正確、備份存在、回到前一頁並顯示「已套用 2 段」；連點兩下只寫一次；寫入中不能返回。
  - 顯示後檔案被改：什麼都沒寫，顯示「筆記剛被修改，請重新看一次」，差異換成新的，勾選回到預設。
  - 寫到一半失敗：顯示哪些已寫入、哪些沒有、備份位置；已寫入的變成「沒有變動」，可以重試。
  - 沒有段落、剪貼簿是空的、沒選資料夾、讀取中：各自的說明文字。
- [ ] **Step 2:** 跑測試，預期編譯失敗。
- [ ] **Step 3:** 實作。資料用 `aiVaultDataProvider`；寫入後呼叫 `parsedNotesProvider` 的 `updateAfterWrite`，提醒會跟著重排。差異用 `Text`，不用 Markdown 元件。
- [ ] **Step 4:** 測試通過，commit `feat: 「套用 AI 的修改」畫面`。

---

### Task 7: 入口與規則

**Files:** Modify `lib/main.dart`、`lib/views/settings/settings_screen.dart`、`lib/views/ai/ai_provide_screen.dart`、`lib/services/ai/ai_guide.dart`；Test `test/ai/ai_entry_test.dart`、`test/ai/ai_guide_test.dart`、`test/ai/ai_provide_screen_test.dart`

- [ ] **Step 1:** 寫測試：
  - 分享的文字含段落時開 `AiApplyScreen`，否則照舊開 `ShareImportScreen`；地圖與 Tabelog 的既有測試不變。連續分享兩次，只留最新的一個。
  - 設定頁「貼上 AI 的修改」與「提供給 AI」右上角的貼上圖示：按了才讀剪貼簿。
  - 「提供給 AI」在筆記重新讀取時停用複製與分享（第 1 次交付留下的問題：可能複製到舊內容）。
  - 規則：有依 schema 產生的新景點範例與待選行程範例，兩個範例都能通過 `reviewAiReply`；說明景點名稱、座標、地圖 ID 不能改，代號不能搬到別的段落或寫進網址。長度仍在 2,500 字以內，既有的規則測試通過。
- [ ] **Step 2:** 跑測試，預期失敗。
- [ ] **Step 3:** 實作。
- [ ] **Step 4:** 跑 `flutter test test/ai test/share`，通過後 commit `feat: 套用 AI 修改的入口，規則補上新增的格式`。

---

### Task 8: 範例、文件與完整驗證

**Files:** Modify `test/sample_trip_test.dart`、`docs/sample-trip.md`、`README.md`、`roadmap.md`、`docs/writing-guide.md`、`docs/device-verification.md`、spec 的狀態

- [ ] **Step 1:** `sample_trip_test.dart`：把 3/12 與待辦的輸出改一行再套用，只有那兩行不同；住宿改取消期限後代碼還在。
- [ ] **Step 2:** 更新文件：功能對照加上怎麼套用、會警告什麼；README 拿掉「要自己貼回編輯畫面」；roadmap 移到已完成；writing-guide 說明代號與備份位置。
- [ ] **Step 3:** `device-verification.md` 新增一節：從 Claude 分享與複製各套用一次、兩個檔案一起改、關掉隱藏後的來回、套用後 Obsidian 看到的內容正確、Syncthing 剛同步時套用、新的一天建立新檔案、提醒跟著重排、整則回覆含說明文字一起分享。
- [ ] **Step 4:** 跑 `dart format --output=none --set-exit-if-changed lib test`、`dart analyze .`、`flutter test`，全部通過後 commit `docs: 套用 AI 修改的範例與說明`。
- [ ] **Step 5（實機）:** 用範例旅途和真的 Claude 對話走一次完整來回，再比對手機上的檔案，只有該改的行不同。

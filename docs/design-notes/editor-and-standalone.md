# 設計筆記：編輯器、Schema 與獨立上架

> 狀態：討論整理，尚未實作。目的是記錄方向與取捨，之後做決定時回頭參考。

## 1. 背景與目標

目前 Vault Trip 是 Obsidian vault 的行程 **visualizer**。想探討的方向：

1. 加上 **editor**（偏 block / WYSIWYG）。
2. **Schema 不鎖死在 app 裡。**
3. 上架版本要能 **完全獨立運作**，Obsidian 只是可選的相容對象，不是依賴（類比 npm 的 optional dependency）。
4. 目標使用者可能是**非技術人員**：操作越簡單越好，但 schema 不可能完全消失。
5. 資料由使用者擁有。

## 2. 設計原則

1. **檔案即資料庫。** 資料本體是 file-based markdown。App 內部不存任何不可重建的資料；若使用 `drift`，只能當索引或快取，刪除後可從 vault 重建。
2. **Schema 也是檔案。** 存在 vault 內（現況的模板檔已是如此），不寫死在 app。
3. **Schema 使用者「選」，不是「寫」。** 內建現成 schema，進階使用者才直接改檔案。
4. **Parser 寬容、寫回保真。** 外部工具（Obsidian、vim、其他 app）可能改過檔案；app 看不懂的內容必須原樣保留，不可丟失或改寫。
5. **Obsidian 相容是可選層。** 不依賴 Obsidian plugin 或 `.obsidian/` 設定。
6. **功能模組彼此獨立。** 地圖等功能是獨立 feature，不依賴儲存層實作（見 §8）。

## 3. 現況觀察

- Schema 已由 vault 內的模板 md 分析而來（`TemplateBlueprint`，見 `lib/services/markdown_parser_service.dart`），這是好的基礎。
- 解析流程是 `md → 狀態機 + regex → Map<String, dynamic>`，**有損且單向**，對 visualizer 足夠，但無法支撐 editor。
- 模板 placeholder（如 `{{單筆…}}`、`{{多筆…}}`）已是 DSL 雛形，但目前部分名稱寫死在程式內（`行程單日模板` 等，原碼已有 TODO）。
- wikilink 已獨立成 `lib/services/wikilink/`，符合「相容層可分離」的方向。

## 4. 編輯器的核心風險

| 風險 | 說明 | 對策 |
|---|---|---|
| Round-trip 保真 | 改一個欄位不得動到其他字元（frontmatter 順序、空行、`%%註解%%`、callout 等） | 解析時保留 source span，只 patch 被改動的 block |
| 反向生成困難 | 由 regex 反推文字不可行 | 底層保留原文 block，schema 只做標註 |
| 手機 WYSIWYG | Flutter 缺少成熟的 markdown WYSIWYG；Delta 類模型與 md 轉換有損 | 採 block / 表單式編輯，不做全文 WYSIWYG |
| 模板驗證 | 使用者可能改壞結構，使筆記被判為 `GenericNote` | 編輯 UI 限制可改範圍；無法辨識的區塊提示並原樣保留 |
| wikilink / 表格編輯 | 各是獨立功能（autocomplete、改名連動、cell 編輯） | 列為後續獨立項目 |

### 建議編輯模型：雙層

- **底層**：block 樹（frontmatter、heading、paragraph、list、table…），每個 block 記錄原文與行範圍。
- **上層**：schema 標註，將某些 block 標為 `date`、`place`、`time`、`number` 等欄位。
- 結構化區塊（如一個景點項目）以卡片式表單呈現；自由文字區塊用一般 markdown block。
- 非技術使用者不會看到 markdown 語法；無法辨識的區塊顯示「已原樣保留」。

## 5. Schema 方向

- 內建數套 schema（旅行行程、景點清單，之後可擴充）。首次使用時選一套，由 app 將模板檔寫入 vault。
- 簡單客製以 UI 完成（新增欄位、改名、換型別），由 app 修改 schema 檔。
- 進階使用者可直接編輯 schema 檔。
- 模板 placeholder 可擴充型別提示，例如 `{{時間:time}}`、`{{地點:wikilink}}`、`{{費用:number}}`，或將宣告放在模板 frontmatter。可參考 Obsidian properties / Bases 慣例以利相容。
- **Schema 必須帶 `schema_version`**，並預留遷移機制：上架後 app 更新不得破壞既有 vault。
- 開放問題：「不鎖 schema」要走多遠？(a) 僅自訂欄位；(b) 領域概念（行程／景點）本身也可抽換（如讀書筆記）。目前傾向以「內建 schema 清單」處理 (b)，不做無限組合的通用系統。

## 6. 同步與併發

- 使用情境：電腦與手機以 Syncthing 同步，**不會同時編輯**，故不需 CRDT、操作日誌；undo 僅保留於記憶體。
- 實際可能的情況是同步延遲：手機改完未同步就在電腦改同檔，會產生 `*.sync-conflict-*` 檔。先不處理，之後可補：
  - 寫入前比對 mtime / hash。
  - 偵測並提示 `.sync-conflict-*`。
- 寫檔採「暫存檔 → rename」的原子寫入；暫存檔命名需避免被同步工具抓到（或加進 `.stignore`）。
- 上架版對一般使用者：Syncthing 設定門檻過高，應能與使用者既有的雲端資料夾（Drive、iCloud、Dropbox 等）搭配，app 只負責讀寫本機資料夾。

## 7. 儲存層與上架（Android）

> 此項為上架後最大的技術風險，且影響檔案層介面，需**優先決定**。

- 目前依賴 `permission_handler` + `file_picker`，推測使用廣泛檔案存取；Google Play 對 `MANAGE_EXTERNAL_STORAGE` 審核嚴格，非檔案管理類 app 通常會被拒。
- 改用 SAF（使用者選資料夾）後，Dart `File` 無法直接讀寫 content URI，`file_io_service.dart` 需抽成介面，提供不同實作。
- Android 11 起其他 app 無法寫入 `Android/data/<app>/`，放在 app 私有目錄會使外部同步工具失效。

| 位置 | 外部同步 | 上架合規 | 一般使用者 |
|---|---|---|---|
| App 私有目錄 | 不可 | 最安全 | 零設定，但資料像被鎖在 app 內 |
| SAF 選取資料夾 | 可 | 合規 | 多一步選擇，符合「資料在我手上」 |

**決定：** 首次使用即請使用者以 SAF 選取資料夾，不提供私有目錄預設。理由：從一開始就把資料放在使用者的檔案系統內，符合「資料在我手上」，也讓外部同步工具可用。匯出 zip 備份仍作為輔助功能。

**規模假設：** 主要用途是旅遊行程，檔案數預期在一百個以內（現況約數十個）。因此：
- SAF 列目錄／讀檔較慢的問題可先忽略，啟動時全量掃描並常駐記憶體即可，暫不需要索引快取（`drift` 暫不使用）。
- 長行程（如 365 天）只會讓單一檔案變大，不會增加檔案數。

**影響與待辦：**
- 可移除 `MANAGE_EXTERNAL_STORAGE`（目前 Manifest 已宣告），移除儲存方面對 `permission_handler` 的依賴。
- 檔案層抽成 `VaultStorage` 介面（`list` / `read` / `write` / `exists` / `stat`），所有路徑相對於 vault 根目錄，上層不持有絕對路徑。目前 `dart:io` 的 `File` / `Directory` 直接散在 6 個檔案（`template_provider`、`note_provider`、`vault_provider`、`all_vault_files_provider`、`markdown_parser_service`、`vault_browser_screen`），都需改走該介面。
- 實作兩份：SAF（Android）與 `dart:io`（桌面開發與單元測試用）。
- **SAF URI 權限需持久化**，否則 app 重啟後失去存取。這是常見的坑，建議先以小 prototype 驗證。
- 首次引導需處理兩種情境：選到空資料夾（初始化內建 schema 與範例）／選到已有內容的資料夾（偵測並讓使用者確認模板對應）。

其他：
- 首次使用可直接**建立新 vault**，不預設使用者已有 Obsidian。
- 全部本機處理、不收集資料，利於隱私與 Play 資料安全表單（避免引入不必要的連網 SDK）。
- 檔案格式規格需寫成文件，作為「別的工具也讀得懂」的承諾。

## 8. 地圖：獨立 feature，不依賴儲存層

地圖與儲存層**正交**：

- 儲存層只負責「讀寫 vault 中的檔案」。
- 地圖是消費「已解析資料中的地點／座標」的獨立功能模組，由核心層提供資料，與檔案存放位置、SAF 或私有目錄無關。
- 地圖可被關閉、替換或晚於核心實作，不影響編輯與儲存。

### 地圖實作選項

- **Google Maps SDK 無法讓使用者執行期自備 key**：Android 的 key 寫在 `AndroidManifest.xml`，為建置時決定。因此「使用者自備 Google Maps 顯示 key」於上架版不可行。
- 預設以開放地圖（OpenStreetMap / MapLibre）顯示，免 key、零設定。
- 「在 Google Maps 開啟」可用 deep link，不需 API。
- Google Places 等 REST 類功能可作為進階選項，由使用者於執行期填入自己的 key（與地圖顯示解耦）。
- 若由作者提供共用 key，會變成營運服務（計費、濫用），不符合「使用者擁有一切」。

## 9. 建議架構分層

```
App（Flutter UI）
 ├─ 功能模組（互相獨立）：行程檢視、編輯器、地圖、設定…
 ├─ 相容層（可選）：wikilink、callout、Obsidian frontmatter 慣例
 └─ 核心（純 Dart，不依賴 Flutter）
      ├─ block 模型 / schema / 解析 / 局部寫回（保真）
      └─ 檔案層介面（私有目錄實作、SAF 實作）
```

核心可單獨寫單元測試，尤其是「保真寫回」。

## 10. 建議的進行順序（待確認）

1. 儲存位置決策 + 檔案層抽象化（影響最廣）。
2. 解析時保留 source span；做「單一欄位 patch」並以 round-trip 測試驗證。
3. 將寫死的模板名稱與規則抽成 schema（含 `schema_version`、內建 schema 清單）。
4. Block / 表單式編輯 UI（新增、刪除、排序）。
5. 首次使用引導（建立新 vault、選 schema）、匯出備份。
6. 相容層補強（wikilink autocomplete 等）、衝突偵測。
7. 地圖：作為獨立 feature，預設開放地圖，進階選項再接 Google。

## 11. 待決定

- 「不鎖 schema」的範圍：僅自訂欄位，或領域概念也可抽換？
- 目標使用者：身邊親友（可協助初始設定）還是公開給陌生人？後者會大幅提高上述各項的優先度。
- 編輯的主要場景：旅途中快速補記，或出發前完整規劃？

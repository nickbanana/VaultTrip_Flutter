# 設計筆記：編輯器、Schema 與獨立上架

> 狀態：討論整理，尚未實作。目的是記錄方向與取捨，之後做決定時回頭參考。

## 1. 背景與目標

目前 Vault Trip 是 Obsidian vault 的行程 **visualizer**。想探討的方向：

1. 加上 **editor**（偏 block / WYSIWYG）。
2. **Schema 不鎖死在 app 裡。**
3. 上架版本要能 **完全獨立運作**，Obsidian 只是可選的相容對象，不是依賴（類比 npm 的 optional dependency）。
4. 目標使用者可能是**非技術人員**：操作越簡單越好，但 schema 不可能完全消失。
5. 資料由使用者擁有。

### 目標使用者與動機（已決定）

- **自己優先，上架是遠期選項。** 產品範圍照自用標準；架構仍照長遠標準做（核心／相容層分離、檔案層介面、保真寫回、schema 版本號），因為這些事後補成本高，且自用也受益。
- 內建 schema 清單、首次引導、客製欄位 UI、格式文件等「給陌生人用」的外層可延後。
- **主要動機：** 電腦關機時手機是唯一在線的裝置，無法在外面直接修改行程。編輯器要補的就是「手機上直接改」。
- 第一版編輯器的最小範圍依行程所處階段而定；目前最可能是**補上景點**。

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

- 使用情境：電腦與手機以 Syncthing 同步。電腦開機後 daemon 會先同步，等於使用習慣上保證「先同步、再編輯」，手機的變更先進電腦，不會兩邊都有未同步變更。故不需 CRDT、操作日誌；undo 僅保留於記憶體。
- 衝突偵測因此**維持「之後補」**，不放入編輯器第一版必做。成本很低的防護可順手做：
  - 寫入前比對 mtime / hash。
  - 偵測並提示 `.sync-conflict-*`。
- 一個行程一個檔案，不把多趟旅行放在同一份，可進一步降低衝突面。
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

## 8. 地圖與地點資料

### 8.1 地圖是獨立 feature

地圖與儲存層**正交**：

- 儲存層只負責「讀寫 vault 中的檔案」。
- 地圖是消費「已解析資料中的地點／座標」的獨立功能模組，由核心層提供資料，與檔案存放位置無關。
- 地圖可被關閉、替換或晚於核心實作，不影響編輯與儲存。

### 8.2 Google 條款限制（Maps Platform）

> 下列為對條款字面的讀法，非法律意見。條款約束的是「透過 API 取得資料的開發者」，不是使用者自己寫筆記。

- 3.2.3(a)(iii)：不得複製並儲存商家名稱、地址。
- 3.2.3(b)：不得快取 Google Maps Content，除非 Service Specific Terms 明文允許。
- 3.2.3(c)：不得基於 Google Maps Content 製作內容。
- 3.2.3(d)(iv)：不得用 Directions 等 API 組出類似 Google Maps 的即時導航。
- 3.2.3(e)(i) / 15.2：不得在非 Google 地圖上顯示或使用 Places 內容。
- 15.1：Places 內容可在**沒有 Google 地圖**的畫面使用（例如純文字清單、詳細頁）。
- 15.3：Places 的**經緯度只能暫存 30 個連續日曆天**，之後必須刪除。
- **`place_id` 不受 3.2.3(b) 快取限制，可長期保存。** 因為 Place ID 可能隨 Google 資料庫更新而變動，建議超過 12 個月就更新：以 Place Details 請求、`fields` 只指定 place ID 欄位，可免費更新。（來源：Places API 政策頁，使用者提供的原文。）

結論：**app 不可自動「用 Places API 取得資料並永久寫進 markdown」（`place_id` 除外），也不可把 Places 資料放在 OSM 地圖上。** 以下仍然可行：使用者手動輸入、使用者自己點選的座標、Takeout 匯出自己的清單、貼 Google Maps 連結、純文字即時查詢（不儲存）。

> 不採用「取得後稍微位移座標再存」的做法：位移不改變來源，條款管的是內容出處，且屬規避。

### 8.3 路線選擇

- **A. 走 Google：** 只存 `place_id`（可長期保存），顯示時用 REST 即時查詢，只能純文字顯示或放在 Google 地圖上。REST 的 key 可由使用者執行期自備；但 Maps SDK 的 key 是建置時決定（Manifest），上架版無法讓使用者自備。
- **B. 資料不來自 Places（採用）：** 名稱、類別、備註、座標都由使用者擁有；地圖可用 OSM 或自用時的 Google 地圖（只顯示使用者自己的座標）；Google 僅作外部連結。符合「資料在使用者手上」與「可獨立運作」。
- 可選的 Places 補充（營業時間、評分等）：用自己的 key 即時查，只顯示在詳細頁，**不存、不上地圖**。

### 8.4 景點資料欄位

| 欄位 | 來源 | 備註 |
|---|---|---|
| `alias` | 使用者 | 顯示名稱（行程與地圖都用它）；不另存 Google 的正式名稱 |
| `category` | 使用者 | 從 schema 的類別清單選 |
| `lat` / `lng` | 使用者確認 | 見 8.5 |
| `maps_url` | 分享進來 | 開啟地點、導航入口 |
| `note` | 使用者 | 備註 |
| `address` | 使用者，可選 | 不自動填 |
| `place_id` | 可選 | 可長期保存；建議同時記錄取得時間（如 `place_id_checked`），超過 12 個月以「只要求 place ID 欄位」的 Place Details 免費更新 |

類別清單（名稱、顏色、圖示）定義在 schema 檔內，使用者可新增修改。地圖預設顯示該行程所有有座標的景點，依類別著色，可依類別篩選；沒有座標的景點列在地圖外清單，標註「尚未設定位置」。

### 8.5 景點輸入與座標取得

輸入：Android「分享」→ 在 Google Maps 按分享選 Vault Trip，app 收到名稱與連結並在目前行程新增一筆（出發前累積景點時即時加入 app）。既有清單以 Google Takeout 一次性匯入（座標不一定有，需實測）；Google 已儲存清單**沒有任何讀寫 API**，只能手動匯出入。以 `maps_url` 為比對鍵去重。

座標取得做成可替換的來源（resolver），各自獨立、可開關，條款風險隔離在最小範圍：

1. **貼上座標**：在 Google Maps 長按放圖釘，複製座標貼進 app（零 API）。
2. **地圖上點選**：在 app 內地圖找位置後點一下。
3. **開放地理編碼建議**：以別名查 Nominatim 等服務，候選位置供確認後微調（遵守服務使用規則與頻率限制）。
4. **解析分享連結中的座標**：最方便但屬灰色地帶，做成可關閉的獨立模組，自用時啟用；若上架則整個移除。

建議順序：1、2 先做；再加 3；4 視需要。

`place_id` 的用途：讓導航目的地更精準（Maps URL 可帶 place ID），並作為可選的即時補充查詢（營業時間、評分，只顯示、不存）的索引。取得 `place_id` 本身需要呼叫 Places API（例如以名稱搜尋），這是允許的用法（只儲存 ID），需使用者自備 REST key，因此是**可選功能**，不影響核心流程。價格與是否有免費的僅 ID 查詢，需實作前核對。

### 8.5.1 自用版的主要新增流程

自用階段，新增景點的主要流程為（可與 8.5 的分享輸入並存）：

1. **名稱搜尋**：輸入關鍵字，列出候選地點。
2. **點選位置**：在地圖上找到該地點並點一下，app 儲存**使用者點下的座標**。
3. **填別名與類別**：別名自行輸入，類別從 schema 清單選。
4. **存檔**：寫入 markdown（含 `place_id`，若搜尋結果帶有）。

搜尋來源（待決定）：

| 來源 | 條款 | 設定 |
|---|---|---|
| Places 自動完成／文字搜尋（使用者自備 REST key） | 結果可顯示在 Google 地圖上（15.2 只禁止非 Google 地圖），僅用於顯示，不寫進檔案 | 需 REST key，可能計費，需核對 |
| 開放地理編碼（Nominatim 等） | 資料來自 OSM，無此限制 | 免 key；小店家覆蓋率與中日文命中率需實測 |

自用傾向前者（搜尋品質較好）。此 key 僅用於 REST 搜尋，與地圖 SDK 的 key 無關。

**界線：** 存下的座標必須是使用者實際點選的位置，**不可自動吸附或直接存入搜尋結果的經緯度**（會違反 15.3 的 30 天限制）。`place_id` 可順便保存（見 8.2）。

### 8.6 導航

app 不自己做導航，只把目的地交給 Google Maps app（`url_launcher` 已在依賴內）。以下細節為記憶，**實作前需實測**：

- 開啟景點：直接開啟 `maps_url`。
- 單點導航：Maps URL 的 `dir` 形式，或 Android `google.navigation:` Intent。
- 一天多站路線：Maps URL 的 `waypoints`（有站數上限，約 9 個，超過需分段）。
- 不指定 Google：`geo:` URI，由系統讓使用者選地圖 app。
- 導航入口優先序：`maps_url` > 座標 > 名稱加地址文字。
- 景點間交通時間估算需 Directions / Routes API，且受快取限制，先不做。

### 8.7 與 Google 端的對照

- 建議 app（markdown）為主要來源，Google 清單退為靈感收集箱，需要時再用 Takeout 匯入。
- 可選：把某趟行程匯出 KML / CSV 到 Google「我的地圖」讓 Google 端也看得到（手動匯入，使用者自己的資料）。
- 原本「Takeout → Python 呼叫 Places API → 寫成 markdown」的 script 屬被限制情境；可改成「Takeout → 開放地理編碼補座標」，不碰 Places。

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
7. 景點輸入：Android 分享接收、座標 resolver（貼上、點選、開放地理編碼）、類別與地圖顯示、導航跳轉（見第 8 節）。補上景點是目前最可能的第一個編輯情境，可提前。

## 11. 待決定

- 「不鎖 schema」的範圍：僅自訂欄位，或領域概念也可抽換？
- 編輯的主要場景：視行程進度而定，目前傾向「補上景點」；是否也需要調整時間、順序、打勾完成？
- 在 Google 清單累積景點的習慣是否真的依賴其介面（影響「匯出到我的地圖」的優先度）。
- 是否要做「用名稱查詢並存下 `place_id`」的可選功能（需使用者自備 REST key；查詢計費需核對）。
- 8.5.1 的搜尋來源：Places（品質較好、需 key）或開放地理編碼（免 key、覆蓋率待測）。
- 導航需求是「單點一鍵導航」還是「一天多站串成路線」。
- 上架（遠期）：屆時再評估目標使用者與審核相關事項。

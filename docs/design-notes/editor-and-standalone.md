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

### 旅途資料夾模型（已決定）

- **一個旅途 = 一個資料夾**（例如「2026 賞櫻」）。app 打開一個資料夾就是打開一個旅途，概念同 Obsidian 選資料夾當 vault。資料夾內含行程與景點。
- **模板（schema）放在旅途資料夾內**，與「schema 也是檔案」一致：資料夾自包含、可整包搬動、分享、備份，schema 版本跟著旅途走。新建旅途時，從 app 內建的 schema 複製一份進去，之後各旅途各自演變。
- 景點放在旅途資料夾內，**不做跨旅途的共用景點池**；同一地點出現在不同旅途就各自一份（檔案很小），必要時用 wikilink 跨資料夾引用。
- 規模：單一旅途資料夾約幾十個檔案，儲存與解析效能不是問題。
- 景點存法（清單筆記內的 H3 區塊，或 `景點/` 子資料夾下一景點一檔）**暫不決定**：欄位變多、手機上頻繁新增時再考慮拆單檔。景點與「造訪」（時間、這次的備註）分開存有價值（同一趟的住宿每天出現），但可延後。
- 目前一次只處理一個旅途，維持單一路徑設定即可。

## 3. 現況觀察

- 現況（歷史）：schema 原本由 vault 內的模板 md 分析而來；現在 parser 直接讀 `schema.yml`（`lib/services/schema/schema_parser.dart`）。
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

### 已決定

- **開放範圍：L1（實體結構固定，欄位可自訂）。** 行程、單日、景點清單、景點項目這四層不變；每層有哪些欄位、什麼型別由 schema 定義。領域概念（行程／景點）本身是否可抽換，之後再議，屆時以「內建 schema 清單」處理，不做通用系統。
- **只留 `schema.yml`**，放在旅途資料夾根目錄（見第 2 節）。不再保留四份 md 模板；schema 同時決定欄位**與** markdown 排版，由 app 依 schema 產生與解析格式。現有的模板解析邏輯需重寫。
- **Schema 必須帶 `schema_version`**，並預留遷移機制：上架後 app 更新不得破壞既有資料夾。
- 進階使用者可直接編輯 `schema.yml`；一般使用者以 UI 操作，由 app 修改該檔。
- 第一版只開放**景點項目**與**單日項目**的欄位自訂，行程總覽與清單層級維持固定。
- 第一版先加兩個自訂欄位：**預算**（`number`，單位放 schema 的 `unit`，整個旅途資料夾一個單位，檔案只存數值）與**預約狀態**（`checkbox`，以 `- [x]` / `- [ ]` 表示，Obsidian 等工具皆可讀）。

### 欄位型別（內建行為）

`text`、`time`、`date`、`number`、`select`（可定義顏色，可篩選）、`checkbox`、`place`（座標、`maps_url`、`place_id`）、`link`（wikilink 或網址）。功能依欄位或結構的語意運作（地圖需座標、導航需 `maps_url`、類別著色依所在區塊），所以內建語意欄位（`alias`、座標、`maps_url`）不可刪除。座標以 `latlng` 型別存於同一行（`- 經緯度：{lat}, {lng}`），不使用合併 `place` 複合型別，與既有檔案格式一致。

### 欄位操作的範圍

| 操作 | 影響 | 第一版 |
|---|---|---|
| 新增欄位 | 舊檔案缺欄位就當空值，安全 | 做 |
| 調整順序 | 只影響顯示與產生格式 | 做 |
| 編輯 select 選項／顏色 | 只影響顯示 | 做 |
| 改名 | 所有檔案的標籤需批次改寫，需預覽與還原 | 之後 |
| 刪除 | 預設只「隱藏」，不從檔案刪資料 | 之後 |
| 換型別 | 舊值可能不合法，需轉換規則或警告 | 之後 |

### 現有檔案觀察（依使用者提供的真實樣本）

- 行程筆記：`## 📋 行程概要` 底下是多個單日項目（`### 📆 2025/10/18（六）`，月日補 0），日期標題下是自由文字（bullet、wikilink）；其餘 H2（航班、交通、住宿、購物、備註）都是自由文字區塊。
- 景點清單筆記：每個 H2 區塊（🏨 住宿、🗺️ 周邊地點、🛍️ 購物重點、🍜 美食推薦、🚉 交通資訊、🧳 行李寄放）底下是多個景點項目；`## 📝 備註` 為自由文字。
- 景點項目的欄位行為：`網址`、`地址`、`經緯度`、`地圖ID`、`備註`；**沒有 `分類` 行，分類由所在的 H2 區塊表達**。
- `網址` 為 `https://www.google.com/maps/search/?api=1&query=…&query_place_id=ChIJ…`，其中已含 place ID，與 `地圖ID` 重複存放。
- 旅途資料夾內不只兩份筆記：有子資料夾與其他筆記（如 `預定資訊/住宿`、`代購事項/川越代購`），且一個旅途可有多份分段的行程筆記（檔名形如 `D02-D03_2025-10-18_…`）。schema 須允許同種筆記多份，並原樣保留不認識的檔案。
- 版面慣例：H2 後空兩行、項目之間空一行、區塊之間空兩行；空欄位仍保留 `- 備註：`。新增項目須沿用，寫回採局部 patch、不整檔重排。
- 既有檔案中的地址與座標來自先前的 Places 流程（見 8.2）；自用不處理，但不作為新流程會產生的內容，也不作為日後對外的範例。

### 已決定（依樣本）

- **類別 = 區塊（H2）**，不另設 `category` 欄位。換類別即把項目搬到另一個 H2；地圖著色、篩選以區塊名為準，區塊的顏色／圖示定義在 `schema.yml`。避免「區塊」與「欄位」兩個來源互相矛盾。
- **自訂欄位（預算、預約狀態）放在項目欄位的前面，`備註` 永遠是最後一個欄位。**
- **`網址` 與 `地圖ID` 兩行先都保留**，不改既有檔案格式。新流程可用「別名 + `place_id`」組出同格式網址，不需儲存任何 Places 內容。

### `schema.yml` 草稿（示意，非定案）

```yaml
schema_version: 1
notes:
  itinerary:
    sections:
      - { heading: "📋 行程概要", items: day_item }
      - { heading: "✈️ 航班資訊" }      # 自由文字
      - { heading: "🚇 交通安排" }
      - { heading: "🛏️ 住宿" }
      - { heading: "🛍️ 購物/代購事項" }
      - { heading: "📎 備註" }
  place_list:
    sections:                           # 區塊即類別
      - { heading: "🏨 住宿",     items: place_item, color: blue }
      - { heading: "🗺️ 周邊地點", items: place_item, color: green }
      - { heading: "🛍️ 購物重點", items: place_item, color: pink }
      - { heading: "🍜 美食推薦", items: place_item, color: orange }
      - { heading: "🚉 交通資訊", items: place_item, color: gray }
      - { heading: "🧳 行李寄放", items: place_item, color: gray }
      - { heading: "📝 備註" }
day_item:
  header: "### 📆 {date:YYYY/MM/DD}（{weekday}）"   # 月日補 0；weekday 由日期推得
place_item:
  header: "### {alias}"
  fields:                               # 備註永遠最後
    - { key: maps_url,    label: 網址,   type: link,   role: maps_url }
    - { key: address,     label: 地址,   type: text }
    - { key: coordinates, label: 經緯度, type: latlng }
    - { key: place_id,    label: 地圖ID, type: text,   role: place_id }
    - { key: budget,      label: 預算,   type: number, unit: 円 }
    - { key: reserved,    label: 已預約, type: checkbox }
    - { key: note,        label: 備註,   type: text }
layout:
  after_heading_blank_lines: 2
  between_items_blank_lines: 1
  between_sections_blank_lines: 2
```

對應的 markdown（預算與預約為新增欄位；檔案只存數值 `1000`，單位 `円` 只存在 schema 供顯示）：

```markdown
### 淺草寺
- 網址：https://www.google.com/maps/search/?api=1&query=…&query_place_id=ChIJ…
- 地址：…
- 經緯度：35.7148, 139.7967
- 地圖ID：ChIJ…
- 預算：1000
- [x] 已預約
- 備註：
```

### 實作進度

- 已完成：`assets/schemas/trip_schema_v1.yml`（內建 schema）、載入與驗證（`SchemaLoader`）、parser 直接讀 schema（`SchemaParser`；曾有一層「由 schema 還原舊版模板文字」的轉接器，已移除）。輸出的 `Map` 形狀與舊版 key 不變。
- 以凍結的「與舊模板等價」schema 加虛構範例筆記確保舊格式資料夾持續可用；改成直接讀 schema 時，另以約 8000 筆隨機輸入對照新舊解析結果完全一致，之後才移除舊實作。內建 schema 已依決定移除 `分類`、加入 `預算`（`number`）與 `已預約`（`checkbox`，解析值 `x` 或空字串），皆放在 `備註` 之前。舊檔案缺這兩行時欄位不存在、其餘照常解析；舊檔案中的 `分類` 行不再是欄位，原樣保留在「內容」。
- `schema_version` 是 schema.yml 的格式版本，新增型別不升版（尚未有已發行的版本）。
- **App 已改為讀旅途資料夾根目錄的 `schema.yml`**，設定頁不再選四份模板路徑（原本的模板路徑設定已移除）。來源優先序與缺檔處理如下：
  - 資料夾有有效的 `schema.yml`：採用它。
  - 資料夾沒有 `schema.yml`：以記憶體中的內建 schema 運作，設定頁顯示「在資料夾建立 schema.yml」按鈕，**使用者按了才寫入**，而且只在檔案不存在時建立、絕不覆蓋。
  - `schema.yml` 格式有誤或無法讀取：顯示錯誤位置與原因，改用內建 schema（唯讀），**不覆蓋**原檔。
  - 尚未選擇資料夾：使用內建 schema。
- 舊版模板檔（含 `{{…}}`）若仍留在資料夾，會依內容標記被略過，不會被當成行程或景點筆記；使用者可自行刪除。
- **UI 已改為靠「角色」取值**：`place_item` 在 schema.yml 的 `roles:` 把角色對應到實際的 key（`name`、`maps_url`、`address`、`coordinates`、`place_id`、`budget`、`reserved`、`note`）。`name` 必填且必須是標題行裡的 key；其餘角色指到的欄位型別必須相符（例如 `maps_url` 要是 `link`、`coordinates` 要是某個 `latlng` 欄位的兩個 key）；同一個 key 不可同時是兩個角色。`day_item` 目前沒有角色，標題行由 schema 的 `header` 格式組出。UI 透過 `PlaceItemView` / `DayItemView` 取值，`lib` 內除了解析器之外不再有寫死的中文 key；測試以全英文 key 的自訂 schema 證明這一點。
- 舊的 `schema.yml`（不含 `roles`）會被視為格式有誤，退回內建 schema 並在設定頁顯示原因（見上方缺檔／有誤處理）。
- 地圖原有的「`座標` 單一欄位」與英文 key 備援已移除（角色取代了它們）；保留「連結 `?q=緯度,經度`」的座標備援。
- 尚未實作：新建旅途時自動寫入 `schema.yml`（需要「新建旅途」流程）。

### 遷移原則

使用者現有檔案是照舊模板寫的，不能壞。第一步不是加欄位，而是**先寫一份與現有四個模板等價的 `schema.yml`**，以測試證明兩者解析結果一致；通過後才加入預算與預約欄位。這需要現有「景點項目模板」與「行程單日模板」的實際內容作為依據。

## 6. 同步與併發

- 使用情境：電腦與手機以 Syncthing 同步。電腦開機後 daemon 會先同步，等於使用習慣上保證「先同步、再編輯」，手機的變更先進電腦，不會兩邊都有未同步變更。故不需 CRDT、操作日誌；undo 僅保留於記憶體。
- 衝突偵測因此**維持「之後補」**，不放入編輯器第一版必做。成本很低的防護可順手做：
  - 寫入前比對 mtime / hash（流程見 §9「編輯的分層與責任」）。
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
- 實作兩份：SAF（Android）與 `dart:io`（單元測試用；之後做桌面版可沿用）。
- **SAF URI 權限需持久化**，否則 app 重啟後失去存取。這是常見的坑，建議先以小 prototype 驗證。
- 首次引導需處理兩種情境：選到空資料夾（初始化內建 schema 與範例）／選到已有內容的資料夾（偵測並讓使用者確認模板對應）。

### 檔案層抽象化（已完成）

- **`VaultStorage` 介面**（`lib/services/storage/vault_storage.dart`）：`exists`、`isDirectory`、`list`、`listFilesRecursive`、`readString`、`readStringIfExists`、`createIfMissing`（絕不覆蓋）、`writeString`（原子寫入：寫暫存檔再取代）、`stat`。**所有路徑都是相對於旅途資料夾、以 `/` 分隔**（根目錄是空字串）；`normalizeVaultPath` 拒絕絕對路徑、`.`、`..`、空片段與反斜線，不能跳出旅途資料夾。錯誤統一為 `VaultStorageException`（`isNotFound` 與一般 io 兩類）。
- **實作：** `IoVaultStorage`（`dart:io`，唯一知道絕對路徑的地方）與 `NoVaultStorage`（尚未選資料夾）。`vaultStorageProvider` 是 app 唯一決定「用哪種儲存實作」的地方，會等設定載入完才給出結果。
- **`lib` 內除了 `IoVaultStorage` 之外不再使用 `dart:io`。** 筆記的身分（`ParsedNote.filePath`、`noteContentProvider`、`NoteViewerScreen`、wikilink 索引、檔案瀏覽）全部改為相對路徑。
- 解析改為：主 isolate 透過儲存層讀好內容，再把文字交給背景 isolate 解析（儲存實作如 SAF 可能只能在主 isolate 使用）。
- 暫存檔命名為 `.<檔名>.vaulttrip-tmp-<時間>`（隱藏檔）；若使用 Syncthing，建議在 `.stignore` 加入 `.*.vaulttrip-tmp-*`。
### SAF 實作（已完成，待實機驗證）

- **原生端**（`MainActivity.kt`，channel `vault_trip/saf`）：選資料夾（`ACTION_OPEN_DOCUMENT_TREE`，取得後 `takePersistableUriPermission`，App 重啟後仍有授權）、列出、遞迴列出、stat、讀、寫。只用 `DocumentsContract`，沒有額外依賴。路徑以顯示名稱一路往下查（不假設特定的檔案提供者）。
- **Dart 端**：`SafVaultStorage` 實作 `VaultStorage`；`vaultStorageProvider` 依設定值決定實作——`content://` 開頭用 SAF，否則用 `IoVaultStorage`（單元測試）。設定值存的是 tree URI；顯示用 `vaultLocationLabel`。
- **授權狀態**：`vaultAccessProvider` 檢查授權是否仍有效；失效（被撤銷、資料夾被刪除或移走）或是舊版留下的檔案路徑時，設定頁會提示重新選擇。
- **寫入不是原子的**：SAF 沒有「原子取代」，已存在的檔案是截斷後寫入，同步工具可能在寫入途中讀到不完整內容；`IoVaultStorage` 則是寫暫存檔再取代。編輯功能上線時需留意（寫入前比對 `stat`、必要時等同步完成）。
- **存檔中斷的保護**（`GuardedSafStorage`、`SaveJournal`）：覆寫檔案前先把新內容留一份在 App 私有空間，存好才刪。下次讀寫前若還有副本就比對：相同就刪掉副本；檔案是空的或是副本的前半就補完；其他情況（在別處改過、被刪除）不動檔案，副本移到 `.vault_trip/backups/<時間>-unfinished/`。留不下副本時不存檔。只保護覆寫既有檔案，不含新建檔案；同步工具仍可能讀到寫到一半的檔案。
- `listFilesRecursive` 新增 `includeHidden`：SAF 端在原生就跳過隱藏資料夾，不會去走 `.stversions` 底下大量的歷史檔案。
- 已移除 `MANAGE_EXTERNAL_STORAGE`、`READ/WRITE_EXTERNAL_STORAGE` 權限與 `permission_handler` 依賴。
- **首次引導（已完成）：** 選好資料夾後依狀況處理——空資料夾（隱藏檔不算）詢問是否建立 `schema.yml` 與兩份範例筆記（行程、景點）；已有內容但沒有 `schema.yml` 時顯示辨識結果（行程／景點清單／其他各幾份）並詢問是否建立；已有 `schema.yml` 只顯示辨識結果。所有寫入都是「不覆蓋」。還沒選資料夾時，首頁顯示歡迎畫面與選擇按鈕。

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
| 類別 | 使用者 | 即所在的 H2 區塊（見第 5 節），不另設欄位 |
| `lat` / `lng` | 使用者確認 | 見 8.5 |
| `maps_url` | 分享進來，或由別名 + `place_id` 組出 | 開啟地點、導航入口；與 `place_id` 重複存放，暫時兩者都保留 |
| `note` | 使用者 | 備註 |
| `address` | 使用者，可選 | 不自動填 |
| `place_id` | 可選 | 可長期保存；建議同時記錄取得時間（如 `place_id_checked`），超過 12 個月以「只要求 place ID 欄位」的 Place Details 免費更新 |

區塊（即類別）的名稱、顏色、圖示定義在 `schema.yml`，使用者可新增修改。地圖預設顯示該行程所有有座標的景點，依所在區塊著色，可依區塊篩選；沒有座標的景點列在地圖外清單，標註「尚未設定位置」。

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
3. **填別名與選擇區塊**：別名自行輸入，類別即把項目放進哪一個 H2 區塊。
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
- 可選：把某趟行程匯出 KML / CSV 到 Google「我的地圖」讓 Google 端也看得到（手動匯入，使用者自己的資料）。設計見 [行程匯出](../superpowers/specs/2026-12-16-trip-export-design.md)。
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

### 編輯的分層與責任

一次編輯經過三層，各自只管自己的事：

```
UI（表單、按鈕）
  ↓ 使用者改了某個欄位
核心：解析 + 局部寫回（純 Dart）
  ↓ 產出新的整份文字
檔案層 VaultStorage.writeString
```

- **檔案層**只管讀寫位元組，不認識 markdown 或 schema。現況已具備：`writeString`（原子寫入）、`createIfMissing`（不覆蓋）、`stat`（修改時間與大小，介面註解即說明用於寫入前比對）。編輯功能不需要再擴充這一層。
- **核心層**負責編輯本身：解析時保留 source span，只 patch 被改動的 block；依 schema 產生新項目的文字。目前尚未實作，parser 只產出 `Map`，不能寫回。它不依賴 Flutter 也不碰檔案，所以能單元測試 round-trip（改一個欄位，其他字元不動）。
- **UI 層**只負責表單與流程，向核心層取得新文字。
- Schema 編輯同樣走這條路：核心層產生新的 `schema.yml` 文字再 `writeString`。保留註解與排版的問題屬於核心層，與檔案層無關。

#### 編輯流程與衝突處理

讀檔到寫回之間，檔案可能被 Syncthing 等工具改掉，防護放在「核心層與檔案層之間的呼叫流程」，不放在檔案層，也不散在各個畫面：

1. 讀檔時記下 `stat` 的結果（修改時間、大小）。
2. 在記憶體中用核心層 patch 出新文字。
3. 寫入前再 `stat` 一次；與步驟 1 不同就中止，提示使用者重新載入，**不覆蓋**。
4. 一致才呼叫 `writeString`。

把這四步包成一個小的「編輯服務」，供所有編輯入口共用（景點、行程、schema）。這就是 §6 所說「寫入前比對 mtime / hash」的落點。mtime 與大小在部分同步情境可能不夠可靠，必要時再改比對內容雜湊，介面不變。

## 10. 進行順序

順序與進度統一維護在專案根目錄的 [roadmap.md](../../roadmap.md)，這裡不再重複。設計上的相依關係：先有保真寫回（source span、單一欄位 patch，以 round-trip 測試驗證），才能做編輯 UI 與景點輸入；補上景點是目前最可能的第一個編輯情境。

## 11. 待決定


- 領域概念（行程／景點）是否可抽換：目前先不做，之後再議。
- 編輯的主要場景：視行程進度而定，目前傾向「補上景點」；是否也需要調整時間、順序、打勾完成？
- 在 Google 清單累積景點的習慣是否真的依賴其介面（影響「匯出到我的地圖」的優先度）。
- 是否要做「用名稱查詢並存下 `place_id`」的可選功能（需使用者自備 REST key；查詢計費需核對）。
- 8.5.1 的搜尋來源：Places（品質較好、需 key）或開放地理編碼（免 key、覆蓋率待測）。
- 導航需求是「單點一鍵導航」還是「一天多站串成路線」。
- 上架（遠期）：屆時再評估目標使用者與審核相關事項。

## 12. 之後的需求

- **同時管理多個旅途**：「最近開啟的旅途」清單，並為每個資料夾保存各自的 SAF 授權。
- 景點與造訪分離（同一趟內重複出現的地點只存一份座標與類別）。
- 景點拆成單檔（`景點/` 子資料夾 + frontmatter），視欄位數量與手機編輯頻率決定。
- 把某趟行程匯出 KML / CSV 到 Google「我的地圖」。
- 衝突偵測（`.sync-conflict-*`、寫入前比對 hash）。
- 上架相關：首次引導、內建 schema 清單、格式規格文件、隱私與審核事項。

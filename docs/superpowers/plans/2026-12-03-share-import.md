# Google 地圖分享匯入 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 在 Google 地圖分享到蕉遊，名稱與座標預填進新增景點表單。

**Architecture:** 原生端只負責收下分享文字；Dart 端解析網址、展開短連結、讓使用者選清單，最後沿用 `AddPlaceScreen` 儲存。

**Tech Stack:** Flutter、Riverpod、`material_ui`、`dart:io` 的 `HttpClient`、既有的 Kotlin `MainActivity`。不新增套件。

**Spec:** `docs/superpowers/specs/2026-12-03-share-import-design.md`

## Global Constraints

- 只處理 `maps.app.goo.gl` 與 Google 地圖網址；轉址只跟 `https` 的 Google 網域，最多 5 次，逾時 10 秒，不讀頁面內容。
- 分享匯入**不使用** `@緯度,經度`（那是畫面中心）。
- 地圖ID 與地址留空；網址欄放分享的原始連結。
- 儲存一律走 `AddPlaceScreen` 的既有驗證與寫入。
- 畫面用 `material_ui`；widget 測試的 `MaterialApp` 掛 `builder: legacyMaterialBridge`。介面文字用繁體中文。
- 測試不連真實網路。
- 每個 task 結束時 `flutter analyze` 無問題、`flutter test` 全過；commit 訊息用中文，不 push。
- 分支：從 `feat/add-place` 開 `feat/share-import`。

## Review Focus

1. 解析中使用者按返回：之後的結果不可再跳出任何畫面。（Task 4）
2. 解析或填表中又分享第二個地點：開新的流程，第一個表單的內容不受影響。（Task 5）
3. 網址裡的名稱含無效的 `%` 編碼：名稱留空或原樣，不可當掉。（Task 1）
4. 名稱含換行或前導 `#`（由網址解碼而來）：不可寫出壞掉的結構。（Task 1）
5. 轉址指向 `http` 或非 Google 網域（如 `google.com.evil.example`）：停止，不發請求。（Task 2）

---

### Task 1: 分享文字與網址解析

**Files:**
- Create: `lib/services/share/maps_share.dart`
- Modify: `lib/services/maps_url.dart`
- Test: `test/share/maps_share_test.dart`、`test/maps_url_test.dart`、`test/place_input_test.dart`

**Interfaces:**
- Produces:
  - `Uri? findMapsUrl(String sharedText)`：第一個網址；不是支援的 Google 網址回傳 null
  - `bool isGoogleMapsHost(Uri url)`：`https` 且 host 為 `maps.app.goo.gl`、`google.com`、`www.google.com`、`maps.google.com`、`www.google.co.jp`、`maps.google.co.jp`、`www.google.com.tw`、`maps.google.com.tw`
  - `typedef SharedPlace = ({String? name, String? latitude, String? longitude})`
  - `SharedPlace parseSharedPlace(Uri longUrl)`
  - `parseMapsUrlCoordinates` 增加 `/maps/search/緯度,+經度`（優先序在 `?q=` 之後、`@` 之前）

- [ ] **Step 1: 寫失敗的測試**

```dart
final shop = Uri.parse('https://www.google.com/maps/place/%E3%82%89%E3%81%82%E3%82%81%E3%82%93clover/@35.7767428,140.3156547,17.21z/data=!4m10!3m9!1s0x60228b132304275d:0x9837954b442592b1!8m2!3d35.7782824!4d140.3203081!16s%2Fg%2F11b6jgs1p9?entry=tts');
expect(parseSharedPlace(shop), (name: 'らあめんclover', latitude: '35.7782824', longitude: '140.3203081'));

final pin = Uri.parse('https://www.google.com/maps/search/35.775895,+140.317670?entry=tts');
expect(parseSharedPlace(pin), (name: null, latitude: '35.775895', longitude: '140.317670'));
```

其他測試（名稱 → 斷言）：
- `名稱的 + 轉空白`：`/maps/place/Hotel+Welco+Narita/…` → `Hotel Welco Narita`。
- `只有 @ 沒有 !3d`：座標兩個都是 null。
- `座標超出範圍`：null。
- `無效的 % 編碼不當掉`：`/maps/place/abc%E3/…` 能回傳，不丟例外。
- `名稱去掉換行與前導 #`：`%23%23+a%0Ab` → `a b`。
- `findMapsUrl`：`'店名\nhttps://maps.app.goo.gl/x'` → 該網址；`https://example.com`、`http://maps.app.goo.gl/x`、`https://google.com.evil.example/maps`、沒有網址 → null。
- `parseCoordinateInput(pin.toString())` → `(latitude: '35.775895', longitude: '140.31767')`。

- [ ] **Step 2:** `flutter test test/share/maps_share_test.dart`，預期因找不到檔案而失敗。
- [ ] **Step 3: 實作。** 座標保留網址中的原字串；順序 `!3d!4d` → `/maps/search/`。名稱用 `Uri.decodeComponent`，失敗時用原字串。
- [ ] **Step 4:** `flutter analyze && flutter test`，預期全過。
- [ ] **Step 5:** commit `分享匯入：解析分享文字與地圖網址`。

### Task 2: 短連結展開

**Files:**
- Create: `lib/services/share/short_link_resolver.dart`
- Test: `test/share/short_link_resolver_test.dart`

**Interfaces:**
- Consumes: `isGoogleMapsHost`
- Produces:
  - `typedef RedirectFetcher = Future<String?> Function(Uri url)`：回傳 `Location`，沒有轉址回傳 null
  - `Future<Uri?> resolveMapsUrl(Uri url, {RedirectFetcher fetch = fetchRedirect, Duration timeout = const Duration(seconds: 10)})`
  - `Future<String?> fetchRedirect(Uri url)`：`HttpClient`，`followRedirects = false`，讀到標頭就丟棄回應並關閉 client

- [ ] **Step 1: 寫失敗的測試**（全部用假的 `fetch`）
  - `短連結轉一次得到長網址`。
  - `已經是長網址（path 以 /maps/ 開頭）不發請求`。
  - `相對的 Location 以目前網址解析`。
  - `轉到 http 或非 Google 網域 → null，且沒有對它發請求`。
  - `超過 5 次 → null`。
  - `fetch 丟例外、逾時、回傳 null → null`（逾時用 `timeout: Duration(milliseconds: 20)`）。
- [ ] **Step 2:** 執行該測試，預期失敗。
- [ ] **Step 3: 實作。** `timeout` 套在整個展開過程；任何失敗回傳 null。
- [ ] **Step 4:** `flutter analyze && flutter test`，預期全過。
- [ ] **Step 5:** commit `分享匯入：展開短連結`。

### Task 3: 距離與重複判斷

**Files:**
- Create: `lib/models/place_proximity.dart`
- Modify: `lib/views/location/add_place_screen.dart`
- Test: `test/place_proximity_test.dart`、`test/add_place_screen_test.dart`

**Interfaces:**
- Produces:
  - `double distanceMeters(GeoPoint a, GeoPoint b)`（haversine，地球半徑 6371000）
  - `double? nearestDistance(LocationNote note, ItemSchema item, GeoPoint point)`：清單中最近景點的距離（座標角色，沒有時用網址）；沒有任何座標回傳 null
  - `bool isLikelyDuplicate(LocationNote note, ItemSchema item, {required String name, required String placeId, GeoPoint? point})`：地圖ID 相同、名稱相同（trim、不分大小寫）、或距離 ≤ 50 公尺

- [ ] **Step 1: 寫失敗的測試**
  - `distanceMeters((35.0, 139.0), (35.001, 139.0))` 在 111 ± 1。
  - 名稱 `' abc '` 對 `ABC` → true；相距約 40 公尺 → true；約 60 公尺且名稱不同 → false；地圖ID 皆空不算相同。
  - `nearestDistance` 取最小值；沒有座標 → null。
  - widget：手動新增與既有景點同名 → 顯示 `清單裡已經有這個地點`。
- [ ] **Step 2:** 執行這兩個測試檔，預期失敗。
- [ ] **Step 3: 實作**，`add_place_screen.dart` 的 `_isDuplicate` 改用 `isLikelyDuplicate`。
- [ ] **Step 4:** `flutter analyze && flutter test`，預期全過。
- [ ] **Step 5:** commit `分享匯入：依名稱與距離判斷重複`。

### Task 4: 匯入畫面與表單預填

**Files:**
- Create: `lib/views/share/share_import_screen.dart`、`lib/providers/share_provider.dart`
- Modify: `lib/views/location/add_place_screen.dart`
- Test: `test/share/share_import_screen_test.dart`

**Interfaces:**
- Consumes: Task 1–3、`parsedNotesProvider`、`activeSchemaProvider`、`placeSectionsOf`
- Produces:
  - `AddPlaceScreen({required LocationNote note, String? initialName, String? initialUrl, ({String latitude, String longitude})? initialCoordinates, String? notice})`
  - `ShareImportScreen({required String sharedText})`
  - `final redirectFetcherProvider = Provider<RedirectFetcher>((ref) => fetchRedirect);`

**行為與文字：**
- 解析中顯示進度與 `解析中…`。
- 清單依 `nearestDistance` 由小到大，null 排最後；每列顯示標題與距離（未滿 1000 公尺 `350 公尺`，以上 `1.2 公里`）；第一列標示 `最近`。沒有座標時依檔名排序。
- 只列有可放景點區塊的清單。點一列就用 `pushReplacement` 開 `AddPlaceScreen`（區塊在表單裡選）。
- `initialUrl` 一律是分享的原始網址。`notice` 顯示在表單上方。
- 展開或解析失敗：照樣列清單，表單的 `notice` 為 `取不到座標，請手動補上`。
- 不支援的分享：`只支援 Google 地圖的分享`。沒選資料夾：`請先選擇旅途資料夾`。沒有清單：`沒有可加入景點的清單`。

- [ ] **Step 1: 寫失敗的 widget 測試**（暫存資料夾兩份清單；覆寫 `redirectFetcherProvider`；沿用 `add_place_screen_test.dart` 的 settle 與平台 channel 假實作）
  - `近的清單排第一，點選後表單已預填名稱、座標、原始短連結`。
  - `存檔後檔案含名稱與經緯度`。
  - `圖釘：名稱空白、座標已填`。
  - `展開失敗：表單顯示提示、網址已填、座標空白`。
  - `不支援的分享、沒選資料夾、沒有清單：顯示對應訊息`。
  - `解析中返回：之後完成也不出現任何畫面或例外`（用 `Completer` 控制 fetch）。
- [ ] **Step 2:** 執行該測試，預期失敗。
- [ ] **Step 3: 實作。**
- [ ] **Step 4:** `flutter analyze && flutter test`，預期全過。
- [ ] **Step 5:** commit `分享匯入：選清單並預填表單`。

### Task 5: Android 接收與接線

**Files:**
- Modify: `android/app/src/main/AndroidManifest.xml`、`android/app/src/main/kotlin/io/github/nickbanana/vaulttrip/MainActivity.kt`、`lib/main.dart`、`roadmap.md`、`README.md`
- Create: `lib/services/share/share_channel.dart`
- Test: `test/share/share_channel_test.dart`

**Interfaces:**
- Produces:
  - channel `vault_trip/share`：Dart → 原生 `takeSharedText` 回傳 `String?`（取走即清除）；原生 → Dart `sharedTextAvailable`（無參數）
  - `class ShareChannel { Future<void> listen(void Function(String text) onShare); }`：設定 handler 後立刻取一次（冷啟動）

**原生端決定：**
- Manifest：`uses-permission INTERNET`；`SEND` + `DEFAULT` + `text/plain` 的 intent-filter；`launchMode="singleTask"`，移除 `android:taskAffinity=""`（讓分享回到同一個實體）。
- `onCreate`：只有 `savedInstanceState == null` 且沒有 `FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY` 時記下 `EXTRA_TEXT`。
- `onNewIntent`：記下文字並呼叫 `sharedTextAvailable`。

- [ ] **Step 1: 寫失敗的測試**（mock channel）
  - `啟動時已有文字：callback 收到一次`。
  - `之後收到 sharedTextAvailable：取走新文字`。
  - `takeSharedText 回傳 null 或空白：不呼叫`。
  - `channel 沒有實作（桌面）：不丟例外`。
  - 用 `MyApp` 的 widget 測試：連續兩次分享疊出兩個 `ShareImportScreen`，不取代前一個。
- [ ] **Step 2:** 執行該測試，預期失敗。
- [ ] **Step 3: 實作。** `main.dart` 用 `GlobalKey<NavigatorState>`，`MainPage` 啟動時 `listen`，收到就 push `ShareImportScreen`。
- [ ] **Step 4:** `flutter analyze && flutter test && flutter build apk --debug`，預期全過。
- [ ] **Step 5:** 更新 `roadmap.md`（第 3 項的分享匯入標記完成、記下未做的部分）與 `README.md`。
- [ ] **Step 6:** commit `分享匯入：Android 接收分享`。

## 完成後（使用者實機）

四種分享各一次；App 未開與在背景各一次；飛航模式一次；分享後最近使用清單只有一個蕉遊；選資料夾功能仍正常（啟動模式改過）。

# e2e 測試（Patrol）

用 [Patrol](https://patrol.leancode.co/)（建在 Flutter `integration_test` 上，多了能操作 Android 系統 UI 的功能）在 Android 模擬器跑少量「平台邊界」流程。純邏輯、畫面細節仍由 `test/` 的 widget 測試負責；通知準時度、桌面小工具、外部 App 跳轉、手感這些只能實機手動驗證（見 `device-verification.md`）。

## 目前的流程（`patrol_test/`）

| 檔案 | 驗證什麼 |
|---|---|
| `shopping_check_test.dart` | 啟動、用系統選擇器（SAF）選資料夾、載入範例行程；再到代購清單勾選「退熱貼」；跑完後 `scripts/e2e/verify_shopping.sh` 檢查手機上的原檔只有那個 `[ ]` 變成 `[x]`。最後全螢幕看兩張圖，滑到第二張，兩指撐開放大、放大後單指拖動（觸控是在 App 內模擬的） |
| `heic_test.dart` | HEIC 照片（`heic_sample.dart`：帶旋轉標記與 GPS）轉成 JPEG：方向正確、沒有拍攝位置。HEIC 靠 Android 解碼，`test/` 測不到 |
| `reminders_permission_test.dart` | 開啟待辦提醒、允許通知權限、開關維持開啟 |

## 運作方式

- debug 建置的 applicationId 帶 `.e2e` 後綴（`io.github.nickbanana.vaulttrip.e2e`），是**另一個獨立的 App**，和 Play 安裝的正式版並存，各有各的設定與資料夾授權。release 的 applicationId 不變，Play Console 不用動。測試版的名稱是「蕉遊 測試版」、圖示是紅底、畫面右上角有「測試版」角標；AI 連結用自己的網址 `https://nickbanana.github.io/trip-test#…`，從測試版提供給 AI 的內容會附這個網址；規則也要用測試版的，另開專案或對話，免得和正式版混用。
- 每個測試開始前會清空 `.e2e` App 的資料（`clearPackageData`），所以需要旅途的流程要自己選一次資料夾（約半分鐘，能合併就放在同一個測試）。
- 旅途資料夾：`scripts/e2e/seed.sh` 把 `docs/sample-trip/` 放到手機內部儲存空間最上層的 `AAA_VaultTripE2E`，測試再用系統選擇器選它。這是專用的測試資料夾，每次執行都會整個覆蓋，不會動到你平常的旅途資料夾。
- 地圖：`.e2e` 測試版在 `android/local.properties` 有 `GOOGLE_MAPS_API_KEY` 時可以顯示地圖（2026-12-31 在本機建的版本確認過）；沒有金鑰、或用別台電腦的 debug 簽章建的會是空白的，要在 Google Cloud 的金鑰限制加入 `io.github.nickbanana.vaulttrip.e2e` 與那台電腦的 debug 簽章 SHA-1。
- 日期：目前的流程不依賴「今天」，所以不用改手機日期，也不用平移範例日期。之後要測「今天」相關畫面時，在 `seed.sh` 加平移日期的步驟。
- 失敗時會把原生 UI 階層印在錯誤訊息裡，並存 `e2e-artifacts/`（畫面、`ui.xml`、logcat）。代購清單的檔案檢查沒過時，另存手機上的檔案 `shopping-after.md` 與差異 `shopping.diff`。系統選擇器的文字依系統版本與廠牌而異，調整時看這份階層。

## 在 CI 跑

`.github/workflows/e2e.yml`：每晚（台灣時間 02:00）跑一次，也能手動觸發（打 tag 前建議手動跑一次）。API 34 的 x86_64 模擬器，標準 Linux runner 開 KVM。workflow 會把模擬器設成不顯示「沒有回應」對話框（`hide_error_dialogs`），免得蓋住系統的權限對話框；實機不會改這個設定。這個觸發方式是暫定的。

## 在實機跑（Windows、PowerShell）

> 2026-12-25 在 ASUSAI2501H（Android 16、繁體中文）跑過，兩條流程都通過，系統選擇器不用手動操作。其他廠牌沒試過。

前置：

1. 手機開「開發人員選項」→「USB 偵錯」（有些廠牌，例如小米，還要開「USB 安裝」），接上電腦，手機上按允許這台電腦偵錯。
2. 電腦有 Flutter、Android SDK（`adb` 在 PATH 上），並安裝 `patrol_cli`：`dart pub global activate patrol_cli`（裝完若找不到 `patrol`，把安裝訊息裡的 pub-cache `bin` 資料夾加進 PATH）。
3. `adb devices` 看得到手機。

執行（在 repo 根目錄）：

```powershell
powershell -File scripts\e2e\run.ps1
```

它會放入範例資料夾（`/sdcard/AAA_VaultTripE2E`）、建置並安裝 `.e2e` 測試版、跑全部流程，最後檢查檔案。有多支裝置時加 `-Device <adb 序號>`。測試版是另一個 App，不會動到 Play 安裝的正式版，也不會動到你平常的旅途資料夾。

**系統的資料夾選擇器**：手機的語言、廠牌、選擇器開在哪裡都可能和模擬器不同，自動操作可能對不上（錯誤訊息會印出原生 UI 階層）。這時改成：先在桌面的「蕉遊 測試版」→ 設定 → 手動選好 `AAA_VaultTripE2E` 資料夾，再加 `-KeepData` 跑：

```powershell
powershell -File scripts\e2e\run.ps1 -KeepData
```

`-KeepData` 會保留 `.e2e` App 的資料，測試偵測到資料夾已選好就不再操作選擇器。（`patrol test` 重新安裝時會不會清掉資料，也還沒在實機確認。）

## 在本機模擬器跑

```bash
dart pub global activate patrol_cli
scripts/e2e/run.sh   # 需要已連線的模擬器，並設好 adb
```

## 量捲動順不順（只在實機）

模擬器的數字沒有參考價值，debug 版本身就慢，所以用 profile 建置在手機上量。profile 建置也是 `.e2e` 測試版，會蓋掉手機上的 debug 測試版，不會動到正式版。

```bash
flutter build apk --profile
adb install -r build/app/outputs/flutter-apk/app-profile.apk
# 在手機上打開要量的畫面，捲到最上面
scripts/perf/scroll.sh
```

腳本會自動來回捲動，再印出平均 fps 與晚到的格數（間隔超過一格半）。

2027-01-02，ASUSAI2501H（120 Hz），代購清單 50 筆都有 1200×1600 的圖：第一次捲動平均 118 fps、晚到 23 格／1,847 格（1.2%），都只晚一到兩格；圖片載入過之後平均 119 fps、晚到 7 格（0.4%）。

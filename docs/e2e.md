# e2e 測試（Patrol）

用 [Patrol](https://patrol.leancode.co/)（建在 Flutter `integration_test` 上，多了能操作 Android 系統 UI 的功能）在 Android 模擬器跑少量「平台邊界」流程。純邏輯、畫面細節仍由 `test/` 的 widget 測試負責；通知準時度、桌面小工具、外部 App 跳轉、手感這些只能實機手動驗證（見 `device-verification.md`）。

## 目前的流程（`patrol_test/`）

| 檔案 | 驗證什麼 |
|---|---|
| `folder_and_trips_test.dart` | 啟動、用系統選擇器（SAF）選資料夾、載入範例行程 |
| `shopping_check_test.dart` | 在代購清單勾選「退熱貼」；跑完後 `scripts/e2e/verify_shopping.sh` 檢查手機上的原檔只有那個 `[ ]` 變成 `[x]` |
| `reminders_permission_test.dart` | 開啟待辦提醒、允許通知權限、開關維持開啟 |

## 運作方式

- debug 建置的 applicationId 帶 `.e2e` 後綴（`io.github.nickbanana.vaulttrip.e2e`），是**另一個獨立的 App**，和 Play 安裝的正式版並存，各有各的設定與資料夾授權。release 的 applicationId 不變，Play Console 不用動。
- 每個測試開始前會清空 `.e2e` App 的資料（`clearPackageData`），所以每個流程都自己選一次資料夾。
- 旅途資料夾：`scripts/e2e/seed.sh` 把 `docs/sample-trip/` 放到手機內部儲存空間最上層的 `AAA_VaultTripE2E`，測試再用系統選擇器選它。這是專用的測試資料夾，每次執行都會整個覆蓋，不會動到你平常的旅途資料夾。
- 日期：目前的流程不依賴「今天」，所以不用改手機日期，也不用平移範例日期。之後要測「今天」相關畫面時，在 `seed.sh` 加平移日期的步驟。
- 失敗時會把原生 UI 階層印在錯誤訊息裡，並存 `e2e-artifacts/`（畫面、`ui.xml`、logcat）。系統選擇器的文字依系統版本與廠牌而異，調整時看這份階層。

## 在 CI 跑

`.github/workflows/e2e.yml`：每晚（台灣時間 02:00）跑一次，也能手動觸發（打 tag 前建議手動跑一次）。API 34 的 x86_64 模擬器，標準 Linux runner 開 KVM。這個觸發方式是暫定的。

## 在本機模擬器跑

```bash
dart pub global activate patrol_cli
scripts/e2e/run.sh   # 需要已連線的模擬器，並設好 adb
```

# 發布 CI 備忘

> 備忘性質（下方「發布步驟」是目前實際的流程）。一般 CI（`.github/workflows/ci.yml`）與 internal 軌道發布（`.github/workflows/release.yml`，所需 Secrets 見該檔）已實作。以下多憑既有知識整理，Google Play 政策常變動，動工前請對照 Play Console 官方說明再確認。

## 結論

上傳到 Google Play 可以做成 CI，但**第一次上傳必須手動**，商店資訊與政策聲明也要在 Play Console 填寫。送審後何時通過由 Google 決定，CI 只負責送出。

## 能自動化的部分

使用 Google Play Developer Publishing API（`androidpublisher`）：

- 上傳 AAB
- 指派到軌道（internal / closed / open / production）
- 填 release notes、設定分階段發布比例

可用工具：

- fastlane `supply`：最普遍
- GitHub Actions `r0adkll/upload-google-play`：設定最簡單，適合單人專案
- 直接呼叫 API：彈性最大，要自行處理細節

認證用 Google Cloud Service Account：

1. 在 Google Cloud 建立 service account 並產生 JSON 金鑰
2. 到 Play Console「使用者與權限」邀請該帳號，給予發布權限
3. 把 JSON 存進 GitHub Secrets

## 無法自動化的部分

1. 應用程式第一次上傳：要先在 Play Console 建立 App 並手動上傳第一版 AAB，之後 API 才能操作。
2. 商店資訊與政策聲明：資料安全表單、內容分級、目標對象等在網頁填寫，之後有變動多半也要手動。
3. 新個人開發者帳號的封閉測試門檻：2023 年 11 月後建立的個人帳號，上架正式版前需先做封閉測試（至少 12 位測試人員、連續 14 天）。此規定可能已調整，以官方文件為準。
4. 審核時間：無法控制，也不需要輪詢。

## 對本專案的相關事項

- **簽章**：`android/app/build.gradle.kts` 已有 `keystorePropertiesFile` 的判斷。CI 要把 keystore 以 base64 放進 Secrets，建置時還原成檔案並產生 `key.properties`。沒有 keystore 時會退回 debug 簽章，不能拿去上傳。
- **Play App Signing**：建議開啟，上傳金鑰遺失時還能重設。
- **版本號**：`pubspec.yaml` 用 `x.y.z+N`，每次發布兩者都手動遞增（`0.1.2+7` → `0.1.3+8`；大功能升中間那位）。`+N` 是 `versionCode`，必須遞增；應用程式資訊只顯示 `x.y.z`。發布時推 tag `vx.y.z`，與 pubspec 不一致時 workflow 會失敗。
- **Maps 金鑰**：目前由 `local.properties` 的 `GOOGLE_MAPS_API_KEY` 注入。CI 要從 Secret 寫入，否則 release 版地圖會是空的。
- **建置指令**：`flutter build appbundle --release`。

## 建議的做法

1. 手動完成：建立 App、第一次上傳、商店資訊與政策聲明。
2. 先建一般 CI（`flutter analyze` + `flutter test`），每次 push／PR 執行。
3. 再加獨立的 release workflow，**手動觸發或打 tag 才執行**：建 AAB 並上傳到 internal 軌道。
4. 要推到 production 時，在 Console 手動晉升，或另加需要核准的 job。

這樣一個錯誤的 commit 不會直接推給所有使用者。

## 發布步驟

1. **更新文件**（跟程式碼同一個分支、發布前完成）：
   - `README.md`：「目前功能」加上這版新增或改變的功能；有新的開發規則也寫在這裡或 `CLAUDE.md`。
   - `roadmap.md`：做完的項目移到「已完成」，剩餘項目與順序依現況調整。
   - `docs/superpowers/specs/` 與 `docs/design-notes/`：對應的設計文件補上實際做法；實機驗證過的事，把「尚未驗證」改成結果。
   - 流程本身有變（CI、發布方式、secrets）時，更新這份 `docs/release-ci.md`。
2. 改 `pubspec.yaml` 的 `version`（`x.y.z+N`，`+N` 必須比上次大），commit 並合併到 `master`（文件與版本要在同一次合併，tag 之後才改的文件不會跟著這版）。
3. 在 GitHub 以 `master` 的該 commit 建 tag `vx.y.z`（要與 `version` 的前半段一致），也可以手動觸發 `Release (Play internal)`。
4. `release.yml` 依序做：檢查 secrets、檢查版本與 tag、`dart format` 檢查、`flutter analyze`、`flutter test`、還原簽章、`flutter build appbundle --release`、上傳到 internal 軌道。
5. 要推到 production，在 Play Console 手動晉升。
6. App 內更新：已安裝的版本啟動時會向 Play 查詢，所以新版上到 internal 軌道後，手機不必等 Play 商店自動更新就會提示（Play 回報有更新可能要等一段時間）。不需要額外設定；`+N` 一定要遞增，否則 Play 不會視為新版。

AI 協作的連結靠 `https://nickbanana.github.io/.well-known/assetlinks.json` 認得 app，檔案與說明在 [app-link](app-link/README.md)。只放正式版的指紋（從 0.21.0 起）；測試版（`.e2e`）那筆已經拿掉，否則兩個版本會搶同一個連結。要用測試版試連結時，用 adb 指定 package 開啟。換簽署金鑰時要更新這個檔案，並同步到 `nickbanana.github.io` repo。

一般 CI（`ci.yml`）在每次 push／PR 執行 `dart format` 檢查、`flutter analyze`、`flutter test`。

Gradle 依賴快取：Android 設定、`pubspec.lock` 變動時（另外每週兩次），master 上的 `gradle-cache.yml` 會建置 debug APK 並寫入快取；`release.yml`（tag 觸發）只讀這份快取，用來減少 Maven Central 429 限流的機會。tag 只能讀 master 的快取，所以不能在 release 內寫入。快取可能被淘汰（7 天沒用到），此時第一次建置仍會完整下載。

## 動工前要確認（早期備忘，以下由你對照 Play Console 補上答案）

- 開發者帳號是個人還是組織（影響封閉測試門檻）
- App 是否已在 Play Console 建立
- 是否已有上傳金鑰，或要使用 Play App Signing

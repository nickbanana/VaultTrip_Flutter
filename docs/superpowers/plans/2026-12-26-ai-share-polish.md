# AI 協作改善與測試版辨識 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 旅途總覽變短、可以分享檔案、用完不留在返回路徑，測試版不搶連結也好分辨。

**Architecture:** 代號是 `ai_link.dart` 的純函式，解析後的 `AiCode` 在 `ai_export.dart` 對照現有筆記換成真正的請求。返回路徑由畫面自己依生命週期移除，`main.dart` 開別頁前先關掉它。測試版差異全放在 Gradle 的 debug 設定與 `src/debug/`。

**Tech Stack:** Flutter、Riverpod、share_plus、Gradle manifest placeholder。不新增套件。

**Spec:** `docs/superpowers/specs/2026-12-26-ai-share-polish-design.md`

## Global Constraints

- 分支 `feat/ai-share-polish`；一個 PR。
- 正式版的 manifest（名稱、圖示、autoVerify=true）不變。
- 預覽的內容＝複製＝分享＝檔案。
- 隱藏的代碼不能出現在總覽、檔名。
- 完整規則維持 2,500 字以內。
- `dart format lib test`、`dart analyze`、完整測試通過。

## Review Focus

1. 代號後面黏了標點、大寫、或和 `day=`、`&unscheduled` 合併：仍拿得到（Task 1）。
2. 筆記改名後的舊代號：說找不到，不給別的內容（Task 1）。
3. 之前切出去過、回來才複製：不能馬上關掉（Task 3）。
4. 分享面板取消：頁面留著（Task 3）。
5. 窄螢幕三個按鈕不溢出（Task 2）。

### Task 1: 短代號與精簡總覽

**Files:** `lib/services/ai/ai_link.dart`、`ai_export.dart`、`ai_guide.dart`；Test `test/ai/ai_link_test.dart`、`ai_export_test.dart`、`ai_guide_test.dart`、`test/sample_trip_test.dart`

**Produces:** `class AiCode extends AiRequest { final String code; final bool unscheduled; }`；`String aiCodeOf(AiRequest request)`（6 位小寫十六進位）。

- [ ] 測試：`k=3F9A1C）` 解析成 `AiCode('3f9a1c')`；`k=xyz` 看不懂；總覽每個代號 `missing` 為空且和用名稱要的結果相同；總覽沒有百分比編碼、比原本短；不存在的代號列入 `missing`；兩項同代號時總覽給完整連結；CRLF 與隱藏代碼的既有測試仍過。
- [ ] 確認失敗 → 實作 → 確認通過 → commit

### Task 2: 分享檔案

**Files:** `lib/services/share/note_sharer.dart`（三個方法改回傳 `Future<bool>`，`true` 是有選對象）、`ai_export.dart`（`String aiFileName(List<AiRequest>)`）、`ai_provide_screen.dart`；三個測試的假 sharer

- [ ] 測試：檔案內容等於預覽、檔名 `蕉遊-3-12.md`；超過 10,000 字時 `ai-file` 是主要按鈕並有提示；寬 320 不溢出。
- [ ] 確認失敗 → 實作 → 確認通過 → commit

### Task 3: 返回路徑

**Files:** `ai_provide_screen.dart`、`ai_apply_screen.dart`（`openFromClipboard(context, {bool replace = false})`）、`main.dart`；Test `ai_entry_test.dart`、`ai_provide_screen_test.dart`

- [ ] 測試：貼上後返回不見「提供給 AI」；分享地圖、`openPage` 前先關掉；複製後離開 app 會關；沒複製、取消分享會留；離開過再複製不會馬上關。
- [ ] 確認失敗 → 實作 → 確認通過 → commit

### Task 4: 測試版

**Files:** `android/app/build.gradle.kts`、`AndroidManifest.xml`、`android/app/src/debug/res/`、`lib/main.dart`

- [ ] placeholder `appLabel`（`蕉遊`／`蕉遊 測試版`）、`appLinkAutoVerify`（`true`／`false`）；debug 圖示底色 `#B71C1C`；`debugShowCheckedModeBanner: false` 加 `Banner(message: '測試版')`。
- [ ] 建置 debug APK，用 aapt2 檢查名稱與 autoVerify；release 合併後的 manifest 仍是原值；模擬器看圖示、角標、`pm get-app-links`。
- [ ] commit

### Task 5: 文件與整體檢查

- [ ] `docs/sample-trip.md`、`device-verification.md`、`e2e.md`、`app-link/README.md`、`roadmap.md`、原 AI 設計文件的 `index` 說明。
- [ ] 完整測試、獨立審查、PR。

# 新筆記的預設位置（第 2 次交付） Implementation Plan

**Goal:** 新增行程、景點清單、待選行程時放對資料夾；行程導覽可以新增一天；AI 可以新增景點清單。

**Architecture:** `schema.yml` 的 `folders` 解析成 `NoteFolders`；`new_note.dart` 純函式決定資料夾、檔名與新檔案內容；AI 套用、分享匯入、行程導覽都呼叫它。

**Spec:** `docs/superpowers/specs/2026-12-26-day-view-and-new-trip-design.md` 第 2 次交付

## Global Constraints

- 沒寫 `folders` 的旅途，三種新增的位置和現在一樣。
- 不覆蓋既有檔案：一律 `createIfMissing`，同名加數字。
- 內建與範例的 `schema.yml` 一字不差，只放註解掉的範例。

## Review Focus

1. `folders` 寫了跳出旅途的路徑（`../`、`/`、`C:\`）：schema 報錯，不寫到外面（Task 1）。
2. AI 同一次回覆在同一份新清單放好幾個景點：只建立一份（Task 2）。
3. AI 寫的清單名稱少了資料夾，但檔名對得上：放進既有那份，不另外建立（Task 2）。
4. 選的日期已經有了：開那一天，不重複建立（Task 3）。
5. 旅途還沒有任何行程筆記：也能新增第一天（Task 3）。

### Task 1: schema 與位置

**Files:** `vault_schema.dart`、`schema_loader.dart`、`schema_text_editor.dart`、`schema_provider.dart`、`lib/services/storage/new_note.dart`、`place_list_creator.dart`、`wishlist.dart`、`wishlist_provider.dart`；Test `test/note_folders_test.dart`

### Task 2: AI

**Files:** `ai_apply.dart`、`ai_guide.dart`（版本 2）、`ai_provider.dart`、`ai_apply_screen.dart`；Test `test/ai/ai_apply_test.dart`、`ai_apply_screen_test.dart`

### Task 3: 畫面

**Files:** `itinerary_list_screen.dart`、`lib/widgets/itinerary/new_day_dialog.dart`、`schema_editor_screen.dart`、`wishlist_screen.dart`、`wishlist_return_sheet.dart`、`share_import_screen.dart`；Test `test/new_day_test.dart`

### Task 4: 文件與檢查

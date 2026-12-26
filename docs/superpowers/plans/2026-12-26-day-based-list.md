# 以天瀏覽（第 1 次交付） Implementation Plan

**Goal:** 行程導覽直接列日期，點一次到單日頁；不屬於某天的內容在對的日子看得到。

**Architecture:** `day_list.dart` 純函式把行程筆記整理成清單；`trip_notes.dart` 提供「所有行程筆記，目前這份用最新內容」；住宿、待辦的去重放在各自的 service；畫面只負責顯示。

**Spec:** `docs/superpowers/specs/2026-12-26-day-view-and-new-trip-design.md` 第 1 次交付

## Global Constraints

- 不改筆記格式與寫入的行為；舊旅途不用調整。
- 整份詳細頁保留，每一份筆記都進得去。
- 重複的住宿只有欄位不衝突才合併，衝突時兩筆都顯示。

## Review Focus

1. 沒有日期、或只有部分日期認得出來的筆記：仍進得了整份（Task 2）。
2. 兩份筆記寫了同一天：兩列都在，各自進自己的單日頁（Task 2）。
3. 每份檔案都寫同一間飯店、只有一份有訂房代碼：一張卡片，代碼看得到（Task 1）。
4. 待辦重複時勾選：只改畫面上那一筆所在的檔案（Task 1、2）。
5. 區域代購連到同名檔案或一般筆記：不誤判（Task 1）。

### Task 1: 資料

**Files:** Create `day_list.dart`、`trip_notes.dart`；Modify `note_stays.dart`、`note_todos.dart`、`note_shopping.dart`；Test `test/day_list_test.dart`

### Task 2: 畫面

**Files:** Modify `itinerary_list_screen.dart`、`itinerary_detail_screen.dart`、`day_screen.dart`、`itinerary_calendar.dart`、`show_mode_screen.dart`、`export_day_screen.dart`、`place_picker_sheet.dart`、`shopping_edit_sheet.dart`；Test `test/day_list_screen_test.dart`

### Task 3: 文件與檢查

範例旅途、`sample-trip.md`、`sample_trip_test.dart`、`writing-guide.md`、`device-verification.md`、`roadmap.md`。

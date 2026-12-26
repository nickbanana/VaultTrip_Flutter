# 改期第 3 次交付：就選這天（擇一） Implementation Plan

**Goal:** 同一件事寫在好幾天、註明「擇一」時，選定一天，一次拿掉其他天的。

**Architecture:** `pick_one.dart` 純函式找出別天的同一項；`dropUnitsInFile` 一次拿掉一個檔案裡的多項；`dropUnits` 負責試算、備份、逐檔寫入；`RescheduleActions.pickOne` 定位、開面板、顯示結果。

**Spec:** `docs/superpowers/specs/2026-12-25-reschedule-design.md` 第 4 節與「出門提醒」

## Global Constraints

- 選定的那一項與「擇一」那行說明不動。沒動到的文字、換行字元逐字不變。
- 項目不能全部不見：每次寫入前都確認要留下的那天和面板開啟時一樣，不一樣就不寫。
- 有花費的預設不勾；對得上的出門提醒一起刪，面板先說明。
- 選單只在這一項第一層說明有「擇一」、而且別天有同一項也寫「擇一」時出現；在點開項目時才判斷。

## Review Focus

1. 面板開著時，要留的那天在電腦上被刪或改掉：什麼都不刪（Task 1、2）。
2. 要拿掉的幾天在同一個檔案、甚至同一天有兩次：一次寫完、位置不錯開（Task 1）。
3. 每天都寫的住宿、同一個景點去兩次但沒寫「擇一」：不會被列出（Task 1）。
4. 第二個檔案寫入失敗：說清楚哪天拿掉了、哪天還在（Task 1、2）。
5. 項目在方案（Plan A／B）底下：找得到，也只拿掉那一項（Task 1）。

### Task 1: 找與拿掉

**Files:** Create `lib/services/itinerary/pick_one.dart`；Modify `reschedule.dart`（`dropUnitsInFile`、`detailsMention`）、`postpone.dart`（共用 `detailsMention`）、`reschedule_files.dart`（`dropUnits`、`PartlyDroppedException`）；Test `test/pick_one_test.dart`

### Task 2: 面板與入口

**Files:** Create `lib/widgets/itinerary/pick_one_sheet.dart`；Modify `reschedule_actions.dart`、`day_item_actions.dart`、`day_timeline.dart`；Test `test/pick_one_screen_test.dart`

### Task 3: 文件與檢查

範例旅途的築地場外市場（3/14、3/16）加上「擇一」；`sample-trip.md`、`sample_trip_test.dart`、`writing-guide.md`、`device-verification.md`、`roadmap.md`、設計文件狀態。

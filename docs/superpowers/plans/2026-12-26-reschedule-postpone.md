# 改期第 2 次交付：順延 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 一次把當天後面的項目往後延，寫入前先看到新時間與重疊。

**Architecture:** `postpone.dart` 的純函式列出項目、試算、產生新的檔案內容；面板只收集勾選與分鐘數；`RescheduleActions.postpone` 負責定位、寫入與訊息。

**Tech Stack:** Flutter、Riverpod、既有的 `DayBody`、`editTextFile`。不新增套件。

**Spec:** `docs/superpowers/specs/2026-12-25-reschedule-design.md` 第 3 節與「出門提醒」

## Global Constraints

- 分支 `feat/reschedule-postpone`，從 0.21.1 的 `master` 開。
- 只改行首時間與對得上的出門提醒；其他文字、順序、換行字元逐字不變。
- 固定班次（沒寫「時間暫定」）預設不勾；備案時間不動。
- 套用前那天的內容和預覽時不同就不寫入。
- 只改一個檔案，不備份。
- 單日頁 AppBar 放不下第六個按鈕：放大鏡改成「⋮」選單，含「順延後面的行程」與三種時間軸大小（計畫時的調整）。

## Review Focus

1. 面板開著時檔案被同步改掉：不寫入、重新載入（Task 1、2）。
2. 同名項目一天兩次，只延其中一個：出門提醒對不上是哪個，不改並提示（Task 1）。
3. 延 60 分有項目超過當天，再改回 15 分：原本的勾選要回來（Task 2）。
4. 有方案的天：只列共用與選到的方案，寫回對的那一行（Task 1、2）。
5. 按鈕連點兩下：只延一次（Task 2）。

### Task 1: 試算與寫入內容

**Files:** Create `lib/services/itinerary/postpone.dart`；Modify `departure_todo.dart`、`reschedule.dart`（`uniqueTodoSection` 改公開）、`wishlist_return.dart` 不變；Test `test/postpone_test.dart`

**Produces:**

```dart
class PostponeItem { int index; String title; TimeRange time; bool tentative; List<TimeRange?> alternatives; }
class PostponeDay { DayBody view; List<int> origin; List<PostponeItem> items; }
PostponeDay postponeDay(DayBody body, {DayPlan? plan, DayPlan? sub, int? from, int? notBefore});
class PostponePreview { Map<int, TimeRange> times; Map<int, String> blocked; Map<int, List<PostponeItem>> overlaps; }
PostponePreview previewPostpone(PostponeDay day, {required Set<int> picked, required int minutes});
({String content, bool unmatchedDeparture}) postponeInFile({content, schema, DayRef day, DateTime? date, String expectedBody, Set<int> picked, int minutes});
```

- [ ] 測試：排序與起點、暫定只看第一層且不看備案、沒結束時間、24:00 邊界、跨午夜、只標新出現的重疊、寫法保留（`9:30–11:00`、CRLF）、方案、提醒延後與對不上、內容變了丟 `DayNotFoundException`。
- [ ] 確認失敗 → 實作 → 通過 → commit

### Task 2: 面板與入口

**Files:** Create `lib/widgets/itinerary/postpone_sheet.dart`；Modify `reschedule_actions.dart`、`day_item_actions.dart`、`day_timeline.dart`、`day_screen.dart`、`day_plan_selection_provider.dart`（`selectedDayPlan`，與 `DayPlansView` 共用）、`day_plans_view.dart`、`settings_screen.dart`（說明文字）；Test `test/postpone_screen_test.dart`

- [ ] 測試：兩個入口、預設勾選、切換分鐘即時更新、自訂 5 分鐘、不能勾的原因、寫入結果、同步衝突、沒有可延的項目。
- [ ] 確認失敗 → 實作 → 通過 → commit

### Task 3: 文件與檢查

- [ ] `docs/sample-trip.md`、`test/sample_trip_test.dart`（3/13 午餐）、`writing-guide.md`、`device-verification.md`、`roadmap.md`、設計文件狀態。
- [ ] 完整測試、模擬器操作、PR。

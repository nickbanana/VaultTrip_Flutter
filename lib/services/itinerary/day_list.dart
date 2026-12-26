import 'package:flutter/foundation.dart';

import '../../models/parsed_notes.dart';
import '../../models/vault_schema.dart';
import '../../widgets/itinerary/itinerary_calendar.dart'
    show CalendarDay, collectCalendarDays;
import '../schema/day_body.dart';
import '../schema/day_timeline.dart';
import 'expenses.dart';

/// 行程導覽上相鄰、來自同一份筆記的幾天
@immutable
class DayListGroup {
  final ItineraryNote note;
  final List<CalendarDay> days;

  /// 這份筆記總共有幾天（含認不出日期的）；超過一天才需要自己的標題
  final int noteDayCount;

  const DayListGroup(this.note, this.days, this.noteDayCount);
}

/// 行程導覽的內容：依日期排好的天，與認不出任何日期的筆記（依檔名）
@immutable
class DayList {
  final List<DayListGroup> groups;
  final List<ItineraryNote> undated;

  const DayList(this.groups, this.undated);
}

/// 筆記裡單日項目的數量；自訂 schema 可以有好幾個放單日項目的區塊
int dayCountOf(ItineraryNote note) => note.data.values
    .whereType<List<dynamic>>()
    .fold(0, (sum, days) => sum + days.length);

/// 把行程筆記整理成依日期排列的清單。同一份筆記相鄰的幾天放一組；
/// 中間夾著別份筆記時分成兩組，順序永遠照日期。
DayList buildDayList(Iterable<ItineraryNote> notes, VaultSchema schema) {
  final sorted = [...notes]..sort((a, b) => a.filePath.compareTo(b.filePath));
  final days =
      [for (final (i, d) in collectCalendarDays(sorted, schema).indexed) (i, d)]
        ..sort((a, b) {
          final byDate = a.$2.date.compareTo(b.$2.date);
          if (byDate != 0) return byDate;
          final byPath = a.$2.note.filePath.compareTo(b.$2.note.filePath);
          return byPath != 0 ? byPath : a.$1.compareTo(b.$1);
        });
  final groups = <DayListGroup>[];
  for (final (_, day) in days) {
    if (groups.isNotEmpty && groups.last.note.filePath == day.note.filePath) {
      groups.last.days.add(day);
    } else {
      groups.add(DayListGroup(day.note, [day], dayCountOf(day.note)));
    }
  }
  final dated = {for (final (_, d) in days) d.note.filePath};
  return DayList(groups, [
    for (final n in sorted)
      if (!dated.contains(n.filePath)) n,
  ]);
}

/// 一天的摘要：前 [limit] 個項目的名稱，有時間的依時間先列。
/// 有方案時只看共用項目與已採用的方案；花費行不算項目。
List<String> dayTitles(
  String content,
  ExpenseSchema expenses, {
  int limit = 3,
}) {
  final body = DayBody.parse(content);
  final plans = body.plansOf();
  final adopted = plans?.plans.where((p) => p.adopted).firstOrNull;
  final shown = adopted == null
      ? body
      : body
            .planView(
              adopted,
              sub: adopted.subPlans.where((s) => s.adopted).firstOrNull,
            )
            .body;
  final timed = timelineEventsOf(shown)
    ..sort((a, b) {
      final byStart = a.startMinutes.compareTo(b.startMinutes);
      return byStart != 0 ? byStart : a.index.compareTo(b.index);
    });
  final indexes = [
    for (final e in timed) e.index,
    for (final u in allDayUnitsOf(shown))
      if (u.isItem) u.index,
  ];
  return [
    for (final i in indexes)
      if (!shown.isPlanLine(i) &&
          parseExpenseText(shown.blocks[i].text, expenses) == null)
        if (plainEventTitle(shown.blocks[i].body) case final title
            when title.isNotEmpty)
          title,
  ].take(limit).toList();
}

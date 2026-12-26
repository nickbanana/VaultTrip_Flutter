import 'package:flutter/foundation.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/services/itinerary/departure_todo.dart';
import 'package:vault_trip/services/itinerary/reschedule.dart';
import 'package:vault_trip/services/itinerary/wishlist_return.dart'
    show tentativeMark;
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/day_patcher.dart';
import 'package:vault_trip/services/schema/day_time.dart';
import 'package:vault_trip/services/schema/day_timeline.dart';
import 'package:vault_trip/services/schema/item_draft.dart';
import 'package:vault_trip/services/schema/section_patcher.dart';
import 'package:vault_trip/services/schema/todo_list.dart';

const int _dayMinutes = 24 * 60;

/// 順延面板上的一個項目
@immutable
class PostponeItem {
  /// 在原本那天 [DayBody.blocks] 的 index
  final int index;
  final String title;
  final TimeRange time;

  /// 第一層說明寫了「時間暫定」：可以調整，預設勾選
  final bool tentative;

  /// 備案的時間（沒寫時間為 null）；是固定班次，不跟著延
  final List<TimeRange?> alternatives;

  const PostponeItem({
    required this.index,
    required this.title,
    required this.time,
    required this.tentative,
    required this.alternatives,
  });
}

/// 要順延的那一天：畫面上看到的內容（有方案時是共用項目加選到的方案）與可列出的項目
@immutable
class PostponeDay {
  final DayBody view;

  /// [view] 的 block index → 原本的 index
  final List<int> origin;

  /// 依開始時間排序
  final List<PostponeItem> items;

  const PostponeDay(this.view, this.origin, this.items);
}

/// 列出 [body] 裡可以順延的項目：有時間的最上層項目，依時間排序。
///
/// [from]（原本的 block index）是從那一項開始；[notBefore]（午夜起算的分鐘）是只留
/// 這時還沒開始的。有方案的天要給 [plan]（與選到的子方案 [sub]）。
PostponeDay postponeDay(
  DayBody body, {
  DayPlan? plan,
  DayPlan? sub,
  int? from,
  int? notBefore,
}) {
  final view = plan == null ? null : body.planView(plan, sub: sub);
  final shown = view?.body ?? body;
  final origin =
      view?.origin ?? [for (var i = 0; i < body.blocks.length; i++) i];
  final events =
      [
        for (final e in timelineEventsOf(shown))
          if (!shown.isPlanLine(e.index)) e,
      ]..sort((a, b) {
        final byStart = a.startMinutes.compareTo(b.startMinutes);
        return byStart != 0 ? byStart : a.index.compareTo(b.index);
      });
  final first = from == null
      ? 0
      : events.indexWhere((e) => origin[e.index] == from);
  return PostponeDay(shown, origin, [
    for (final e in first < 0 ? const <TimelineEvent>[] : events.skip(first))
      if (notBefore == null || e.startMinutes >= notBefore)
        PostponeItem(
          index: origin[e.index],
          title: plainEventTitle(shown.blocks[e.index].body),
          time: e.time,
          tentative: _isTentative(shown, e.index),
          alternatives: [for (final a in shown.alternativesOf(e.index)) a.time],
        ),
  ]);
}

/// 第一層說明有沒有寫「時間暫定」；備案那行說的是備案，不算
bool _isTentative(DayBody body, int index) {
  final alternatives = {for (final a in body.alternativesOf(index)) a.index};
  final end = body.unitEnd(index);
  for (var i = index + 1; i < end; i = body.unitEnd(i)) {
    if (!alternatives.contains(i) &&
        body.blocks[i].text.contains(tentativeMark)) {
      return true;
    }
  }
  return false;
}

/// 延後 [minutes] 分鐘的時間；不能延時 [reason] 說明原因
({TimeRange? time, String? reason}) _postponed(TimeRange time, int minutes) {
  if (time.crossesMidnight) {
    return (time: null, reason: '跨過午夜，不能順延');
  }
  final start = time.start.minutes + minutes;
  final end = time.end == null ? null : time.end!.minutes + minutes;
  // 結束可以是 24:00，開始不行
  if (start >= _dayMinutes || (end != null && end > _dayMinutes)) {
    return (time: null, reason: '延後會超過當天，要改到隔天請用「移到別天」');
  }
  return (
    time: TimeRange(ClockTime(start), end == null ? null : ClockTime(end)),
    reason: null,
  );
}

/// 依勾選與分鐘數算出的結果；key 都是 [PostponeItem.index]
@immutable
class PostponePreview {
  /// 會延的項目的新時間
  final Map<int, TimeRange> times;

  /// 不能延的項目與原因（不管有沒有勾）
  final Map<int, String> blocked;

  /// 順延後才出現的重疊：延後的項目 → 和它重疊的項目（時間是順延後的）
  final Map<int, List<({String title, TimeRange time})>> overlaps;

  const PostponePreview(this.times, this.blocked, this.overlaps);
}

PostponePreview previewPostpone(
  PostponeDay day, {
  required Set<int> picked,
  required int minutes,
}) {
  final times = <int, TimeRange>{};
  final blocked = <int, String>{};
  for (final item in day.items) {
    final next = _postponed(item.time, minutes);
    if (next.reason case final reason?) {
      blocked[item.index] = reason;
    } else if (picked.contains(item.index)) {
      times[item.index] = next.time!;
    }
  }

  var after = day.view;
  for (var i = 0; i < day.origin.length; i++) {
    final time = times[day.origin[i]];
    if (time != null) after = after.setTime(i, time);
  }
  final before = day.view.findOverlaps().toSet();
  final overlaps = <int, List<({String title, TimeRange time})>>{};
  for (final (a, b) in after.findOverlaps()) {
    if (before.contains((a, b))) continue;
    // 延後的時間都一樣，所以新的重疊一定只有一邊延了
    final (moved, other) = times.containsKey(day.origin[a]) ? (a, b) : (b, a);
    (overlaps[day.origin[moved]] ??= []).add((
      title: plainEventTitle(after.blocks[other].body),
      time: after.blocks[other].time!,
    ));
  }
  return PostponePreview(times, blocked, overlaps);
}

/// 把 [picked]（原本的 block index）的項目延後 [minutes] 分鐘，對得上的出門提醒一起延。
/// 只改行首時間，順序與其他文字不變；不能延的略過。
///
/// 那天的內容和 [expectedBody]（預覽時的 [dayBodyOf]）不同時丟 [DayNotFoundException]。
/// `unmatchedDeparture`：那天有分不出是哪個項目的出門提醒，沒有跟著改。
({String content, bool unmatchedDeparture}) postponeInFile({
  required String content,
  required VaultSchema schema,
  required DayRef day,
  required DateTime? date,
  required String expectedBody,
  required Set<int> picked,
  required int minutes,
}) {
  final block = resolveDay(content, schema, day);
  if (block == null || dayBodyOf(block) != expectedBody) {
    throw const DayNotFoundException();
  }
  final body = DayBody.parse(dayBodyOf(block));
  var next = body;
  final moved = <int>{};
  for (final i in picked) {
    final time = body.blocks[i].time;
    final to = time == null ? null : _postponed(time, minutes).time;
    if (to == null) continue;
    next = next.setTime(i, to, entryTime: schema.dayItem.entryTime);
    moved.add(i);
  }
  var updated = replaceBodyAfterHeader(
    content: content,
    start: block.start,
    end: block.end,
    raw: block.raw,
    body: next.toText(),
  );

  final section = uniqueTodoSection(updated, schema);
  if (section == null || date == null || moved.isEmpty) {
    return (content: updated, unmatchedDeparture: false);
  }
  // 名稱 → 那天有哪些項目叫這個名稱
  final named = <String, Set<int>>{};
  for (var i = 0; i < body.blocks.length; i++) {
    if (body.blocks[i].isItem && !body.isPlanLine(i)) {
      (named[draftFromItem(body, i).bodyText] ??= {}).add(i);
    }
  }
  final original = DayBody.parse(sectionBodyOf(section));
  var todos = original;
  var unmatched = false;
  for (final todo in departuresOn(original, date)) {
    final items = named.entries
        .where((e) => todo.text == departureTodoText(e.key))
        .map((e) => e.value)
        .firstOrNull;
    if (items == null) {
      unmatched = true;
      continue;
    }
    if (!items.any(moved.contains)) continue;
    final match = findDeparture(
      original,
      title: draftFromItem(body, items.first).bodyText,
      date: date,
    ).match;
    // 同名的只延了一部分時，分不出提醒是哪一個的
    if (match == null || !moved.containsAll(items)) {
      unmatched = true;
      continue;
    }
    final at = match.reminder!;
    todos = setTodoReminder(
      todos,
      match.index,
      DateTime(at.year, at.month, at.day, at.hour, at.minute + minutes),
      zone: match.reminderZone,
    );
  }
  if (!identical(todos, original)) {
    updated = replaceBodyAfterHeader(
      content: updated,
      start: section.start,
      end: section.end,
      raw: section.raw,
      body: todos.toText(),
    );
  }
  return (content: updated, unmatchedDeparture: unmatched);
}

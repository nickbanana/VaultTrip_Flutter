import 'package:flutter/foundation.dart';

import 'day_body.dart';
import 'day_time.dart';

/// 時間軸上沒有結束時間（或開始等於結束）的項目畫的長度（分鐘）
const int defaultEventMinutes = 30;

/// 時間軸上的一個項目（單日內容的最上層、有行首時間的項目）
@immutable
class TimelineEvent {
  /// 項目在 [DayBody.blocks] 的 index
  final int index;
  final TimeRange time;

  const TimelineEvent(this.index, this.time);

  /// 畫的開始（午夜起算的分鐘）
  int get startMinutes => time.start.minutes;

  /// 畫的結束：沒有結束時間或時長為 0 時是開始加 [defaultEventMinutes]；
  /// 跨午夜的畫到 24:00；最晚 24:00
  int get endMinutes {
    final end = time.end;
    final int raw;
    if (end == null || end == time.start) {
      raw = startMinutes + defaultEventMinutes;
    } else if (time.crossesMidnight) {
      raw = 24 * 60;
    } else {
      raw = end.minutes;
    }
    return raw > 24 * 60 ? 24 * 60 : raw;
  }
}

/// 項目在時間軸上的位置：重疊的項目並排，[column] 是第幾欄、[columns] 是這一群共幾欄
@immutable
class TimelineSlot {
  final TimelineEvent event;
  final int column;
  final int columns;

  const TimelineSlot(this.event, this.column, this.columns);
}

/// 把項目排到時間軸上。時間有重疊的項目（直接或透過其他項目連在一起）算同一群，
/// 群內並排；頭尾相接不算重疊。回傳依開始時間排序。
List<TimelineSlot> layoutTimeline(Iterable<TimelineEvent> events) {
  final sorted = [...events]
    ..sort((a, b) {
      final byStart = a.startMinutes.compareTo(b.startMinutes);
      if (byStart != 0) return byStart;
      final byEnd = a.endMinutes.compareTo(b.endMinutes);
      return byEnd != 0 ? byEnd : a.index.compareTo(b.index);
    });

  final result = <TimelineSlot>[];
  var cluster = <(TimelineEvent, int)>[];
  var columnEnds = <int>[];
  var clusterEnd = 0;

  void flush() {
    for (final (event, column) in cluster) {
      result.add(TimelineSlot(event, column, columnEnds.length));
    }
    cluster = [];
    columnEnds = [];
  }

  for (final event in sorted) {
    if (cluster.isNotEmpty && event.startMinutes >= clusterEnd) flush();
    var column = columnEnds.indexWhere((end) => end <= event.startMinutes);
    if (column == -1) {
      column = columnEnds.length;
      columnEnds.add(0);
    }
    columnEnds[column] = event.endMinutes;
    clusterEnd = cluster.isEmpty
        ? event.endMinutes
        : (event.endMinutes > clusterEnd ? event.endMinutes : clusterEnd);
    cluster.add((event, column));
  }
  flush();
  return result;
}

/// 單日內容裡的最上層單位（項目連同子項目、或原文 block）的起點，依 block 順序
List<int> _topLevelStarts(DayBody body) {
  final starts = <int>[];
  var i = 0;
  while (i < body.blocks.length) {
    starts.add(i);
    i = body.unitEnd(i);
  }
  return starts;
}

/// 單日內容裡有行首時間的最上層項目
List<TimelineEvent> timelineEventsOf(DayBody body) => [
  for (final i in _topLevelStarts(body))
    if (body.blocks[i].isItem &&
        body.depthOf(i) == 0 &&
        body.blocks[i].time != null)
      TimelineEvent(i, body.blocks[i].time!),
];

/// 全日區的一個單位：沒有行首時間的最上層項目（連同子項目），或原文 block
@immutable
class AllDayUnit {
  /// 單位的第一個 block 在 [DayBody.blocks] 的 index
  final int index;

  /// 是項目（可以編輯）；原文 block（表格、段落）為 false
  final bool isItem;
  final String markdown;

  const AllDayUnit(this.index, this.isItem, this.markdown);
}

/// 沒有行首時間的最上層單位（全日項目與原文 block），依原本順序
List<AllDayUnit> allDayUnitsOf(DayBody body) => [
  for (final i in _topLevelStarts(body))
    if (!(body.blocks[i].isItem &&
        body.depthOf(i) == 0 &&
        body.blocks[i].time != null))
      AllDayUnit(
        i,
        body.blocks[i].isItem && body.depthOf(i) == 0,
        unitMarkdownOf(body, i),
      ),
];

/// 時間軸上的位置（從頂端往下的距離）換算成午夜起算的分鐘，向下取整到 [step] 分鐘，
/// 最晚 23:45（再往後沒有位置放新項目）。
int minutesAtOffset({
  required double offset,
  required int startHour,
  required double hourHeight,
  int step = 15,
}) {
  final raw = (startHour * 60 + offset / hourHeight * 60).floor();
  final snapped = raw ~/ step * step;
  return snapped.clamp(0, 24 * 60 - step).toInt();
}

/// [index] 的單位（block 連同子項目）的 Markdown 原文，不含單位之間的空行
String unitMarkdownOf(DayBody body, int index) => [
  for (var i = index; i < body.unitEnd(index); i++) ...body.blocks[i].lines,
].join('\n');

final RegExp _wikilink = RegExp(r'\[\[([^\[\]|]+)(?:\|([^\[\]]*))?\]\]');
final RegExp _mdLink = RegExp(r'!?\[([^\[\]]*)\]\((?:[^()]|\([^()]*\))*\)');

/// 項目內容顯示在時間軸方塊上的純文字：wikilink 只留名稱（有別名用別名，否則取
/// `#` 或 `/` 之後最後一段）、Markdown 連結只留文字，去掉粗體、斜體（`*`）、刪除線、行內程式碼的符號。
String plainEventTitle(String body) {
  var text = body.replaceAllMapped(_wikilink, (m) {
    final alias = m.group(2)?.trim();
    if (alias != null && alias.isNotEmpty) return alias;
    final target = m.group(1)!.trim();
    return target.split(RegExp(r'[#/]')).last.trim();
  });
  text = text.replaceAllMapped(_mdLink, (m) => m.group(1)!);
  text = text.replaceAll(RegExp(r'[*`]+|~~'), '');
  return text.replaceAll(RegExp(r'\s+'), ' ').trim();
}

/// 把 [range] 平移到從 [newStartMinutes] 開始，保持時長；起點會被限制在當天之內
/// （結束最晚到 24:00，沒有結束時間的項目照時間軸畫的 30 分鐘算）。
/// 跨午夜的時間不能這樣移動，回傳 null。
TimeRange? movedRange(TimeRange range, int newStartMinutes) {
  if (range.crossesMidnight) return null;
  final end = range.end;
  final length = end == null ? 0 : end.minutes - range.start.minutes;
  final shown = length > 0 ? length : defaultEventMinutes;
  final latest = 24 * 60 - shown;
  final start = newStartMinutes.clamp(0, latest).toInt();
  return TimeRange(
    ClockTime(start),
    end == null ? null : ClockTime(start + length),
  );
}

/// 把 [range] 的結束時間改成 [newEndMinutes]，開始不變。結束至少比開始晚 [minMinutes]
/// 分鐘、最晚 24:00（開始太接近午夜時，結束就是 24:00）。沒有結束時間的項目也會因此得到結束時間。
/// 跨午夜的時間不能這樣調整，回傳 null。
TimeRange? resizedRange(
  TimeRange range,
  int newEndMinutes, {
  int minMinutes = 15,
}) {
  if (range.crossesMidnight) return null;
  final earliest = range.start.minutes + minMinutes;
  final end = newEndMinutes.clamp(
    earliest > 24 * 60 ? 24 * 60 : earliest,
    24 * 60,
  );
  return TimeRange(range.start, ClockTime(end.toInt()));
}

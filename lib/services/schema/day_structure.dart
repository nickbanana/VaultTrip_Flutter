import 'dart:math' as math;

import '../../models/item_views.dart';
import '../../models/vault_schema.dart';
import 'day_patcher.dart';
import 'line_patterns.dart';

/// 行程裡已經有這一天
class DayExistsException implements Exception {
  const DayExistsException();

  @override
  String toString() => '已經有這一天';
}

/// 單日標題含日期、星期幾以外的欄位，或沒有日期欄位，無法自動產生
class DayHeaderUnsupportedException implements Exception {
  const DayHeaderUnsupportedException();

  @override
  String toString() => '這份行程的單日格式無法自動新增';
}

/// 檔案裡找不到放單日的區塊
class DaySectionNotFoundException implements Exception {
  final String heading;
  const DaySectionNotFoundException(this.heading);

  @override
  String toString() => '找不到「$heading」區塊';
}

/// 單日標題沒有日期欄位時的說明
const noDayDateMessage =
    '單日標題沒有年月日欄位，無法使用月曆與新增單日。可在 schema.yml 的 day_item.roles.date 指定';

const _weekdays = '一二三四五六日';

/// 單日資料（解析結果）裡的日期，依 [dayItem] 的日期角色取值；
/// 沒有日期角色、年月日有任何一個讀不出來回傳 null
DateTime? dayDateOf(Map<String, dynamic> data, ItemSchema dayItem) =>
    DayItemView(dayItem, data).date;

/// 新增一天時日期選擇器的預設值：已有日期中最晚的下一天，沒有就是 [today]
DateTime nextDayDate(
  Iterable<Map<String, dynamic>> days,
  DateTime today,
  ItemSchema dayItem,
) {
  DateTime? latest;
  for (final data in days) {
    final date = dayDateOf(data, dayItem);
    if (date != null && (latest == null || date.isAfter(latest))) {
      latest = date;
    }
  }
  if (latest == null) return DateTime(today.year, today.month, today.day);
  return DateTime(latest.year, latest.month, latest.day + 1);
}

/// 在放單日的區塊裡新增 [date] 這一天，只有標題行。
///
/// 依日期排序：插在「日期不晚於 [date] 的最後一天」之後；都比它晚就插在第一天之前；
/// 沒有任何單日就接在區塊最後。其餘字元不動，沿用原檔換行字元。
/// 已有同一天丟 [DayExistsException]。
String insertDay({
  required String content,
  required VaultSchema schema,
  required DateTime date,
}) {
  final dayItem = schema.dayItem;
  final header = dayItem.header;
  final dateKeys = dayItem.dateKeys;
  if (dateKeys == null) throw const DayHeaderUnsupportedException();
  final supportedKeys = {
    dateKeys.year,
    dateKeys.month,
    dateKeys.day,
    ?dayItem.weekdayKey,
  };
  final keys = [
    for (final m in placeholderPattern.allMatches(header)) m.group(1)!.trim(),
  ];
  if (keys.any((key) => !supportedKeys.contains(key))) {
    throw const DayHeaderUnsupportedException();
  }
  final heading = schema.itinerary.sections
      .firstWhere(
        (s) => s.hasItems,
        orElse: () => throw const DaySectionNotFoundException('單日'),
      )
      .heading;

  final blocks = [
    for (final b in findDayBlocks(content, schema))
      if (b.section == heading) b,
  ];
  final dated = [
    for (final b in blocks) (block: b, date: dayDateOf(b.data, dayItem)),
  ];
  if (dated.any((d) => d.date == date)) throw const DayExistsException();

  final nl = content.contains('\r\n') ? '\r\n' : '\n';
  final title = _headerFor(dayItem, dateKeys, date, blocks);
  final gap = nl * (_commonGap(content, blocks) + 1);

  DayBlock? anchor;
  for (final d in dated) {
    final when = d.date;
    if (when != null && !when.isAfter(date)) anchor = d.block;
  }
  if (anchor != null) {
    return content.replaceRange(anchor.end, anchor.end, '$gap$title');
  }
  final first = dated.where((d) => d.date != null).firstOrNull?.block;
  if (first != null) {
    return content.replaceRange(first.start, first.start, '$title$gap');
  }
  if (blocks.isNotEmpty) {
    final last = blocks.last;
    return content.replaceRange(last.end, last.end, '$gap$title');
  }
  final at = _sectionContentEnd(content, heading);
  if (at == null) throw DaySectionNotFoundException(heading);
  return content.replaceRange(at, at, '$nl$nl$title');
}

/// 刪除 [ref] 指的單日（標題行、內容與其後的空行）。
///
/// 前面的空行留著當分隔；後面緊接下一段而沒有空行時，連前面的空行一起拿掉，
/// 維持原檔「緊接」的寫法。刪到檔尾時保留原檔結尾有沒有換行。
/// 找不到段落時丟 [DayNotFoundException]。
String deleteDay({
  required String content,
  required VaultSchema schema,
  required DayRef ref,
}) {
  final block = resolveDay(content, schema, ref);
  if (block == null) throw const DayNotFoundException();

  final end = _nextContentStart(content, block.end);
  var start = block.start;
  if (end == content.length) {
    final nl = content.contains('\r\n') ? '\r\n' : '\n';
    final head = content
        .substring(0, start)
        .replaceFirst(RegExp(r'(?:\r?\n[ \t\r]*)+$'), '');
    return content.endsWith('\n') && head.isNotEmpty ? '$head$nl' : head;
  }
  final gapAfter = content.substring(block.end, end).split('\n').length - 2;
  if (gapAfter <= 0) start = _skipBlankLinesBack(content, start);
  return content.replaceRange(start, end, '');
}

/// 在最新內容裡找 [date] 這一天，給新增後開啟編輯畫面用；找不到回傳 null
DayRef? dayRefForDate({
  required String content,
  required VaultSchema schema,
  required DateTime date,
}) {
  for (final block in findDayBlocks(content, schema)) {
    if (dayDateOf(block.data, schema.dayItem) == date) {
      return DayRef(section: block.section, raw: block.raw, occurrence: 0);
    }
  }
  return null;
}

/// 單日之間最常見的空行數；沒有可參考的就是 1
int _commonGap(String content, List<DayBlock> blocks) {
  final counts = <int, int>{};
  for (var i = 0; i + 1 < blocks.length; i++) {
    final between = content.substring(blocks[i].end, blocks[i + 1].start);
    final blank = between.split('\n').length - 2;
    if (blank >= 0) counts[blank] = (counts[blank] ?? 0) + 1;
  }
  if (counts.isEmpty) return 1;
  final best = counts.values.reduce((a, b) => a > b ? a : b);
  return counts.entries
      .where((e) => e.value == best)
      .map((e) => e.key)
      .reduce(math.min);
}

String _headerFor(
  ItemSchema dayItem,
  DayDateKeys keys,
  DateTime date,
  List<DayBlock> blocks,
) {
  final values = [
    for (final b in blocks) ...[
      '${b.data[keys.month] ?? ''}'.trim(),
      '${b.data[keys.day] ?? ''}'.trim(),
    ],
  ];
  // 有補零就補零；全是一位數就不補；看不出來時（全是兩位數）補零
  final pad =
      values.any((v) => v.length > 1 && v.startsWith('0')) ||
      !values.any((v) => v.length == 1);
  String two(int n) => pad ? n.toString().padLeft(2, '0') : '$n';
  return dayItem.header.replaceAllMapped(placeholderPattern, (m) {
    final key = m.group(1)!.trim();
    if (key == keys.year) return '${date.year}';
    if (key == keys.month) return two(date.month);
    if (key == keys.day) return two(date.day);
    return _weekdays[date.weekday - 1];
  });
}

/// [heading] 區塊最後一個非空白行的結尾；找不到區塊回傳 null
int? _sectionContentEnd(String content, String heading) {
  int? end;
  var inSection = false;
  var offset = 0;
  for (final rawLine in content.split('\n')) {
    final line = rawLine.endsWith('\r')
        ? rawLine.substring(0, rawLine.length - 1)
        : rawLine;
    final h2 = h2Pattern.firstMatch(line.trim());
    if (h2 != null) {
      if (inSection) break;
      inSection = h2.group(1)!.trim() == heading;
      if (inSection) end = offset + line.length;
    } else if (inSection && line.trim().isNotEmpty) {
      end = offset + line.length;
    }
    offset += rawLine.length + 1;
  }
  return end;
}

/// [from] 之後第一個非空白行的開頭；沒有就是檔尾
int _nextContentStart(String content, int from) {
  var pos = from;
  while (true) {
    final lineBreak = content.indexOf('\n', pos);
    if (lineBreak == -1) return content.length;
    final lineStart = lineBreak + 1;
    final next = content.indexOf('\n', lineStart);
    final line = content.substring(
      lineStart,
      next == -1 ? content.length : next,
    );
    if (line.trim().isNotEmpty) return lineStart;
    if (next == -1) return content.length;
    pos = next;
  }
}

/// [from] 前面連續的空白行的開頭
int _skipBlankLinesBack(String content, int from) {
  var start = from;
  while (start > 0) {
    final prevStart = start < 2 ? 0 : content.lastIndexOf('\n', start - 2) + 1;
    if (content.substring(prevStart, start).trim().isNotEmpty) break;
    start = prevStart;
  }
  return start;
}

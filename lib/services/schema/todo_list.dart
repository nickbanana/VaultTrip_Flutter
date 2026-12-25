import 'package:flutter/foundation.dart';

import '../../models/vault_schema.dart';
import 'day_body.dart';
import 'day_patcher.dart';
import 'line_patterns.dart';
import 'reminder_zones.dart';
import 'section_patcher.dart';

/// 要改的待辦已經不是畫面上那一筆（檔案被改過）
class TodoChangedException implements Exception {
  const TodoChangedException();

  @override
  String toString() => '這個待辦已變更：請回行程頁下拉重新整理，或到 Obsidian 修改';
}

/// 這個 schema 沒有待辦區塊，或檔案裡找不到它
class TodoSectionMissingException implements Exception {
  final String? heading;
  const TodoSectionMissingException(this.heading);

  @override
  String toString() =>
      heading == null ? '這個 schema 沒有待辦區塊' : '找不到待辦區塊「$heading」';
}

final RegExp _checkbox = RegExp(r'^\[([ xX])\]([ \t]+|$)');

/// 待辦行裡的日期記號：開始日／截止日（群組 1–4）或提醒（群組 5–9，時間可省略）
final RegExp _dateToken = RegExp(
  r'(?:(🛫|📅)\uFE0F?[ \t]*(\d{4})-(\d{1,2})-(\d{1,2}))'
  r'|(?:⏰\uFE0F?[ \t]*(\d{4})-(\d{1,2})-(\d{1,2})'
  r'(?:[ \t]+(\d{1,2})[:：](\d{2})(?:[ \t]*('
  '${reminderZonePattern()}'
  r')(?![A-Za-z]))?)?)',
  caseSensitive: false,
);
final RegExp _dateDigits = RegExp(r'\d{4}-\d{1,2}-\d{1,2}$');

const String _startEmoji = '🛫';
const String _dueEmoji = '📅';

DateTime? _validDate(String y, String m, String d) {
  final year = int.parse(y), month = int.parse(m), day = int.parse(d);
  final date = DateTime(year, month, day);
  // 2025-02-30 這種會被進位成別的日子，視為不是日期
  if (date.year != year || date.month != month || date.day != day) return null;
  return date;
}

String _iso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

String _hm(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// 提醒記號沒寫時間時的預設時間
const int defaultReminderHour = 9;

/// 提醒記號（[_dateToken] 的群組 5–9）讀出的時間；日期或時間不合法就是 null
DateTime? _reminderOf(RegExpMatch m) {
  final date = _validDate(m.group(5)!, m.group(6)!, m.group(7)!);
  if (date == null) return null;
  final hour = m.group(8) == null
      ? defaultReminderHour
      : int.parse(m.group(8)!);
  final minute = m.group(9) == null ? 0 : int.parse(m.group(9)!);
  if (hour > 23 || minute > 59) return null;
  return DateTime(date.year, date.month, date.day, hour, minute);
}

/// 提醒記號標明的時區代碼（群組 10，要有寫時間才能標）；沒標為 null
String? _zoneOf(RegExpMatch m) {
  final z = m.group(10);
  return z == null ? null : reminderZoneIdOf(z);
}

/// 把 [d] 取到分鐘（提醒只到分鐘）
DateTime _minute(DateTime d) =>
    DateTime(d.year, d.month, d.day, d.hour, d.minute);

/// 待辦在「今天」的狀況，首頁依此分組
enum TodoBucket {
  /// 已經開始或今天涵蓋到，或已逾期、還沒完成
  current,

  /// 還沒到
  upcoming,

  /// 沒有日期
  undated,

  /// 已完成
  done,
}

/// 待辦區塊裡的一筆待辦：最上層的 `- [ ] 內容 🛫 開始日 📅 截止日`。
/// 子項目不算待辦，但跟著這一筆一起搬、刪。
@immutable
class Todo {
  /// 在待辦區塊內容裡的 block 編號
  final int index;

  /// 原文的那一行（改寫前用來確認檔案沒被改過）
  final String line;

  final bool done;

  /// 內容，不含核取方塊與日期
  final String text;
  final DateTime? start;
  final DateTime? due;

  /// 提醒的時間（`⏰ 2025-10-18 09:00`，沒有時區的當地時間）；沒有為 null
  final DateTime? reminder;

  /// 提醒標明的時區（IANA 代碼，如 `Asia/Tokyo`）；沒標就是手機當下的時區
  final String? reminderZone;

  /// 子項目數（刪除時一併刪掉）
  final int children;

  const Todo({
    required this.index,
    required this.line,
    required this.done,
    required this.text,
    required this.start,
    required this.due,
    this.reminder,
    this.reminderZone,
    this.children = 0,
  });

  /// 只改完成狀態的複本（寫檔完成前，畫面先照勾選的結果顯示）
  Todo withDone(bool value) => Todo(
    index: index,
    line: line,
    done: value,
    text: text,
    start: start,
    due: due,
    reminder: reminder,
    reminderZone: reminderZone,
    children: children,
  );

  bool get hasDates => start != null || due != null;

  /// 涵蓋的第一天與最後一天；沒有日期為 null。只有一個日期就是單日。
  (DateTime, DateTime)? get span {
    final a = start ?? due;
    final b = due ?? start;
    if (a == null || b == null) return null;
    return a.isAfter(b) ? (b, a) : (a, b);
  }

  /// [date] 這一天是否涵蓋到這個待辦（只看日期）
  bool coversDay(DateTime date) {
    final range = span;
    if (range == null) return false;
    final d = _day(date);
    return !d.isBefore(range.$1) && !d.isAfter(range.$2);
  }

  /// 有截止日、已過、還沒完成
  bool isOverdue(DateTime today) =>
      !done && due != null && _day(due!).isBefore(_day(today));

  TodoBucket bucketOf(DateTime today) {
    if (done) return TodoBucket.done;
    final range = span;
    if (range == null) return TodoBucket.undated;
    final t = _day(today);
    if (isOverdue(t) || coversDay(t)) return TodoBucket.current;
    // 只有開始日、而且已經開始了：還沒完成，所以仍然在進行
    if (due == null && start != null && !_day(start!).isAfter(t)) {
      return TodoBucket.current;
    }
    return TodoBucket.upcoming;
  }
}

/// 內容在 `rest`（核取方塊之後）裡的範圍：
/// 日期放在內容之後（Tasks 的慣例）就是日期之前；日期在最前面就是最後一個日期之後，
/// 那裡沒有內容（日期寫在前面，之後又在行尾加了提醒）就是兩個日期之間。
(int, int) _descriptionSpan(String rest, List<RegExpMatch> tokens) {
  if (tokens.isEmpty) {
    final lead = rest.length - rest.trimLeft().length;
    return (
      lead,
      rest.trimRight().length < lead ? lead : rest.trimRight().length,
    );
  }
  final first = tokens.first.start;
  if (rest.substring(0, first).trim().isNotEmpty) {
    final head = rest.substring(0, first);
    final lead = head.length - head.trimLeft().length;
    return (lead, head.trimRight().length);
  }
  (int, int) between(int from, int to) {
    final part = rest.substring(from, to);
    final lead = part.length - part.trimLeft().length;
    return (from + lead, from + part.trimRight().length);
  }

  final after = tokens.last.end;
  if (rest.substring(after).trim().isEmpty) {
    for (var i = 0; i + 1 < tokens.length; i++) {
      final (s, e) = between(tokens[i].end, tokens[i + 1].start);
      if (s < e) return (s, e);
    }
  }
  return between(after, rest.length);
}

Todo? _todoAt(DayBody body, int index) {
  final block = body.blocks[index];
  if (!block.isItem || body.depthOf(index) != 0) return null;
  final text = block.text;
  final box = _checkbox.firstMatch(text);
  if (box == null) return null;
  final rest = text.substring(box.end);
  final tokens = _dateToken.allMatches(rest).toList();
  DateTime? start, due, reminder;
  String? reminderZone;
  for (final m in tokens) {
    if (m.group(1) == null) {
      final r = _reminderOf(m);
      if (reminder == null && r != null) {
        reminder = r;
        reminderZone = _zoneOf(m);
      }
      continue;
    }
    final date = _validDate(m.group(2)!, m.group(3)!, m.group(4)!);
    if (date == null) continue;
    if (m.group(1) == _startEmoji) {
      start ??= date;
    } else {
      due ??= date;
    }
  }
  final (s, e) = _descriptionSpan(rest, tokens);
  return Todo(
    index: index,
    line: block.lines.first.endsWith('\r')
        ? block.lines.first.substring(0, block.lines.first.length - 1)
        : block.lines.first,
    done: box.group(1)!.toLowerCase() == 'x',
    text: rest.substring(s, e),
    start: start,
    due: due,
    reminder: reminder,
    reminderZone: reminderZone,
    children: body.childCount(index),
  );
}

/// 待辦區塊內容裡的所有待辦（依原文順序）
List<Todo> todosOf(DayBody body) => [
  for (var i = 0; i < body.blocks.length; i++) ?_todoAt(body, i),
];

/// 筆記裡待辦區塊的內容；沒有就回傳空清單
List<Todo> todosOfSection(String? sectionBody) =>
    sectionBody == null ? const [] : todosOf(DayBody.parse(sectionBody));

/// 設定完成狀態：只動方括號裡那一個字元
DayBody setTodoDone(DayBody body, int index, bool done) {
  final todo = _todoAt(body, index);
  assert(todo != null);
  if (todo == null || todo.done == done) return body;
  final text = body.blocks[index].text;
  return body.setItemText(index, '[${done ? 'x' : ' '}]${text.substring(3)}');
}

/// 改內容；核取方塊、日期原樣保留。換行字元會被去掉。
DayBody setTodoText(DayBody body, int index, String text) {
  final old = body.blocks[index].text;
  final box = _checkbox.firstMatch(old)!;
  final rest = old.substring(box.end);
  final tokens = _dateToken.allMatches(rest).toList();
  final clean = text.replaceAll(RegExp(r'[\r\n]+'), ' ').trim();
  final gap = box.group(2)!.isEmpty ? ' ' : box.group(2)!;
  final head = old.substring(0, 3);
  final String next;
  if (tokens.isEmpty) {
    next = clean.isEmpty ? head : '$head$gap$clean';
  } else if (rest.substring(0, tokens.first.start).trim().isNotEmpty) {
    final suffix = rest.substring(tokens.first.start);
    next = clean.isEmpty ? '$head$gap$suffix' : '$head$gap$clean $suffix';
  } else if (_descriptionSpan(rest, tokens) case (
    final s,
    final e,
  ) when s < tokens.last.start) {
    // 內容夾在日期之間：只換那一段
    next = old.replaceRange(box.end + s, box.end + e, clean);
  } else {
    final prefix = rest.substring(0, tokens.last.end);
    next = clean.isEmpty
        ? '$head${old.substring(3, box.end)}$prefix'
        : '$head${old.substring(3, box.end)}$prefix $clean';
  }
  if (next == old) return body;
  return body.setItemText(index, next);
}

/// 設定或清除開始日、截止日（傳 null 就清除）。
/// 原本就有的日期只換日期本身，其餘字元不動；沒有的就加在行尾（開始日放在截止日之前）。
DayBody setTodoDates(
  DayBody body,
  int index, {
  required DateTime? start,
  required DateTime? due,
}) {
  final old = body.blocks[index].text;
  final box = _checkbox.firstMatch(old)!;
  var text = old;

  String apply(String text, String emoji, DateTime? value) {
    final rest = text.substring(box.end);
    final m = _dateToken
        .allMatches(rest)
        .where((m) => m.group(1) == emoji)
        .firstOrNull;
    if (m != null) {
      final from = box.end + m.start, to = box.end + m.end;
      if (value == null) {
        var cut = from;
        while (cut > box.end && ' \t'.contains(text[cut - 1])) {
          cut--;
        }
        return text.replaceRange(cut, to, '');
      }
      final existing = _validDate(m.group(2)!, m.group(3)!, m.group(4)!);
      if (existing != null && _day(existing) == _day(value)) return text;
      final prefix = m.group(0)!.replaceFirst(_dateDigits, '');
      return text.replaceRange(from, to, '$prefix${_iso(value)}');
    }
    if (value == null) return text;
    final token = '$emoji ${_iso(value)}';
    // 新加的日期放在後面的記號之前：開始日 → 截止日 → 提醒
    final all = _dateToken.allMatches(rest);
    final before = emoji == _startEmoji
        ? all.where((m) => m.group(1) == _dueEmoji || m.group(1) == null)
        : all.where((m) => m.group(1) == null);
    final next = before.firstOrNull;
    if (next != null) {
      final at = box.end + next.start;
      return text.replaceRange(at, at, '$token ');
    }
    final trimmed = text.trimRight();
    return '$trimmed $token';
  }

  text = apply(text, _startEmoji, start);
  text = apply(text, _dueEmoji, due);
  if (text == old) return body;
  return body.setItemText(index, text);
}

String _zoneSuffix(String? zone) {
  final label = reminderZoneLabel(zone);
  return label == null ? '' : ' $label';
}

/// 設定或清除提醒（傳 null 就清除），寫成 `⏰ 2025-10-18 09:00`。
/// 原本就有提醒時只換日期與時間（記號前面的符號與空白不動）；沒有就加在行尾。
/// 值和現有的相同（到分鐘）時不改，所以原本沒寫時間的 `⏰ 2025-10-18` 不會被改寫。
DayBody setTodoReminder(
  DayBody body,
  int index,
  DateTime? reminder, {
  String? zone,
}) {
  final old = body.blocks[index].text;
  final box = _checkbox.firstMatch(old)!;
  final rest = old.substring(box.end);
  final m = _dateToken
      .allMatches(rest)
      .where((m) => m.group(1) == null)
      .firstOrNull;
  final value = reminder == null ? null : _minute(reminder);
  final String text;
  if (m != null) {
    final from = box.end + m.start, to = box.end + m.end;
    if (value == null) {
      var cut = from;
      while (cut > box.end && ' \t'.contains(old[cut - 1])) {
        cut--;
      }
      text = old.replaceRange(cut, to, '');
    } else {
      if (_reminderOf(m) == value && _zoneOf(m) == zone) return body;
      final token = m.group(0)!;
      final prefix = token.substring(0, token.indexOf(RegExp(r'\d')));
      text = old.replaceRange(
        from,
        to,
        '$prefix${_iso(value)} ${_hm(value)}${_zoneSuffix(zone)}',
      );
    }
  } else {
    if (value == null) return body;
    text =
        '${old.trimRight()} ⏰ ${_iso(value)} ${_hm(value)}${_zoneSuffix(zone)}';
  }
  if (text == old) return body;
  return body.setItemText(index, text);
}

/// 在最後新增一筆待辦（一定是最上層）；回傳新的內容與新待辦的 block 編號
({DayBody body, int index}) addTodo(
  DayBody body,
  String text, {
  DateTime? start,
  DateTime? due,
  DateTime? reminder,
  String? reminderZone,
}) {
  final after = body.lastUnitStart;
  final index = body.insertedIndex(after);
  final clean = text.replaceAll(RegExp(r'[\r\n]+'), ' ').trim();
  var result = body.insertItemAfter(
    after,
    clean.isEmpty ? '[ ]' : '[ ] $clean',
  );
  if (start != null || due != null) {
    result = setTodoDates(result, index, start: start, due: due);
  }
  if (reminder != null) {
    result = setTodoReminder(result, index, reminder, zone: reminderZone);
  }
  return (body: result, index: index);
}

/// 確認 [index] 的那一行還是 [line]（畫面上看到的），才套用 [edit]；否則丟 [TodoChangedException]
DayBody Function(DayBody) onTodo(
  int index,
  String line,
  DayBody Function(DayBody body, int index) edit,
) => (body) {
  final todo = index < body.blocks.length ? _todoAt(body, index) : null;
  if (todo == null || todo.line.trim() != line.trim()) {
    throw const TodoChangedException();
  }
  return edit(body, index);
};

/// 把待辦區塊的內容換成 [change] 的結果，其餘字元不動。
/// 區塊不存在時，[create] 為 true 就在檔案最後新增（標題加內容），否則丟 [TodoSectionMissingException]。
String updateTodoSection({
  required String content,
  required VaultSchema schema,
  required DayBody Function(DayBody body) change,
  bool create = false,
}) {
  final heading = schema.itinerary.todoHeading;
  if (heading == null) throw const TodoSectionMissingException(null);
  final sections = findTextSections(
    content,
    schema,
  ).where((s) => s.heading == heading).toList();
  if (sections.length > 1) throw const TodoChangedException();
  if (sections.isEmpty) {
    if (!create) throw TodoSectionMissingException(heading);
    return _insertTodoSection(content, schema, heading, change);
  }
  final section = sections.single;
  final next = change(DayBody.parse(sectionBodyOf(section))).toText();
  return replaceBodyAfterHeader(
    content: content,
    start: section.start,
    end: section.end,
    raw: section.raw,
    body: next,
  );
}

/// 檔案裡沒有待辦區塊時新增：放在 schema 順序裡排在它後面的第一個區塊之前，
/// 沒有就放檔案最後。
String _insertTodoSection(
  String content,
  VaultSchema schema,
  String heading,
  DayBody Function(DayBody body) change,
) {
  final nl = content.contains('\r\n') ? '\r\n' : '\n';
  final body = change(DayBody.parse('')).toText().replaceAll('\n', nl);
  final block = body.isEmpty ? '## $heading' : '## $heading$nl$nl$body';

  final order = schema.itinerary.sections.map((s) => s.heading).toList();
  final later = order.skip(order.indexOf(heading) + 1).toSet();
  var offset = 0;
  int? at;
  for (final rawLine in content.split('\n')) {
    final h2 = h2Pattern.firstMatch(rawLine.trim());
    if (h2 != null && later.contains(h2.group(1)!.trim())) {
      at = offset;
      break;
    }
    offset += rawLine.length + 1;
  }

  if (at == null) {
    final base = content.trimRight();
    final sep = base.isEmpty ? '' : '$nl$nl';
    return '$base$sep$block$nl';
  }
  final before = content.substring(0, at);
  final blank = before.endsWith('\n\n') || before.endsWith('\r\n\r\n');
  final lead = at == 0 || blank ? '' : (before.endsWith('\n') ? nl : '$nl$nl');
  return content.replaceRange(at, at, '$lead$block$nl$nl');
}

import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/todo_list.dart';

/// 出門提醒待辦的內容前綴與標籤
const String departureTodoPrefix = '出門：';
const String departureTag = '#出門';

final RegExp _departureTagPattern = RegExp(
  '(?:^|\\s)${RegExp.escape(departureTag)}(?:\\s|\$)',
);

/// 出門提醒待辦的內容文字（不含核取方塊與日期）
String departureTodoText(String title) =>
    '$departureTodoPrefix$title $departureTag';

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// [date] 那天還沒完成的出門提醒（含 `#出門`、截止日是那天），不管對不對得上項目
List<Todo> departuresOn(DayBody todos, DateTime date) => [
  for (final todo in todosOf(todos))
    if (!todo.done &&
        todo.due != null &&
        _sameDay(todo.due!, date) &&
        _departureTagPattern.hasMatch(todo.text))
      todo,
];

/// 在待辦區塊裡找和 [title]（`draftFromItem(body, i).bodyText`）與 [date] 完全對得上的出門提醒。
///
/// 只有未完成、截止日是 [date]、有提醒時間、內容完全等於 [departureTodoText]，且剛好一筆時
/// 才回傳 [match]；否則不動。當天有其他未完成且含 `#出門` 的待辦但沒對上時，[unmatched] 為 true。
({Todo? match, bool unmatched}) findDeparture(
  DayBody todos, {
  required String title,
  required DateTime? date,
}) {
  if (date == null) return (match: null, unmatched: false);
  final onDay = departuresOn(todos, date);
  if (onDay.isEmpty) return (match: null, unmatched: false);
  final expected = departureTodoText(title);
  final matches = [
    for (final todo in onDay)
      if (todo.text == expected && todo.reminder != null) todo,
  ];
  if (matches.length == 1) return (match: matches.single, unmatched: false);
  return (match: null, unmatched: true);
}

/// 把第 [index] 筆出門提醒的截止日與提醒時間一起平移 `to - from` 天；
/// 提醒時刻、時區、開始日與子項目不變。
DayBody moveDeparture(
  DayBody todos,
  int index, {
  required DateTime from,
  required DateTime to,
}) {
  final todo = todosOf(todos).where((t) => t.index == index).firstOrNull;
  if (todo == null) return todos;
  final days = DateTime.utc(
    to.year,
    to.month,
    to.day,
  ).difference(DateTime.utc(from.year, from.month, from.day)).inDays;
  if (days == 0) return todos;
  var next = todos;
  if (todo.due != null) {
    final due = todo.due!;
    next = setTodoDates(
      next,
      index,
      start: todo.start,
      due: DateTime(due.year, due.month, due.day + days),
    );
  }
  if (todo.reminder != null) {
    final r = todo.reminder!;
    next = setTodoReminder(
      next,
      index,
      DateTime(r.year, r.month, r.day + days, r.hour, r.minute),
      zone: todo.reminderZone,
    );
  }
  return next;
}

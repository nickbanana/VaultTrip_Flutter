import '../../models/parsed_notes.dart';
import '../../models/vault_schema.dart';
import '../schema/todo_list.dart';

/// 某份行程筆記裡的一筆待辦
class NoteTodo {
  final ItineraryNote note;
  final Todo todo;
  const NoteTodo(this.note, this.todo);
}

/// 所有行程筆記的待辦（依筆記與原文順序）。schema 沒有待辦區塊就沒有待辦。
List<NoteTodo> collectTodos(Iterable<ItineraryNote> notes, VaultSchema schema) {
  final heading = schema.itinerary.todoHeading;
  if (heading == null) return const [];
  return [
    for (final note in notes)
      if (note.data[heading] case final String body)
        for (final todo in todosOfSection(body)) NoteTodo(note, todo),
  ];
}

/// [date] 這一天涵蓋到的待辦（含已完成的）
List<NoteTodo> todosCovering(Iterable<NoteTodo> todos, DateTime date) => [
  for (final t in todos)
    if (t.todo.coversDay(date)) t,
];

/// 每份檔案都重複寫的同一筆待辦只留第一筆：內容、開始日、截止日、完成狀態都相同
List<NoteTodo> uniqueTodos(Iterable<NoteTodo> todos) {
  final seen = <(String, DateTime?, DateTime?, bool)>{};
  return [
    for (final t in todos)
      if (seen.add((t.todo.text, t.todo.start, t.todo.due, t.todo.done))) t,
  ];
}

/// 某個月裡，有未完成待辦涵蓋到的日（1 起算）
Set<int> openTodoDaysInMonth(Iterable<NoteTodo> todos, int year, int month) {
  final days = <int>{};
  final last = DateTime(year, month + 1, 0).day;
  for (final t in todos) {
    if (t.todo.done || t.todo.span == null) continue;
    for (var d = 1; d <= last; d++) {
      if (t.todo.coversDay(DateTime(year, month, d))) days.add(d);
    }
  }
  return days;
}

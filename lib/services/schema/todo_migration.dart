import '../../models/vault_schema.dart';
import 'day_body.dart';
import 'day_patcher.dart';
import 'section_patcher.dart';
import 'todo_list.dart';

/// 其他區塊裡、可以搬進待辦區塊的一筆核取項目
class TodoCandidate {
  /// 它所在的區塊（H2 標題）
  final String heading;
  final Todo todo;
  const TodoCandidate(this.heading, this.todo);
}

/// 找出可以搬進待辦區塊的核取項目：待辦區塊以外的文字區塊裡，最上層的 `- [ ]`／`- [x]`。
/// [sections] 是解析後的筆記資料（區塊標題 → 內容）；放單日項目的區塊不算
/// （單日裡的核取項目是那一天行程的一部分，不自動當成待辦）。
/// schema 沒有待辦區塊時回傳空清單。
List<TodoCandidate> findMigratableTodos(
  Map<String, dynamic> sections,
  VaultSchema schema,
) {
  final todoHeading = schema.itinerary.todoHeading;
  if (todoHeading == null) return const [];
  return [
    for (final entry in sections.entries)
      if (entry.key != todoHeading && entry.value is String)
        for (final todo in todosOfSection(entry.value as String))
          TodoCandidate(entry.key, todo),
  ];
}

/// 把 [moves] 指的核取項目（連同子項目）從原本的區塊搬到待辦區塊最後，其餘字元不動。
///
/// - 項目原樣搬走（保留勾選狀態、日期、子項目）；[due] 不為 null 時，只替搬過去、
///   原本沒有任何日期的待辦加上截止日，已有日期的不動。
/// - 每一筆都要確認原位置還是畫面上看到的那一行，否則丟 [TodoChangedException]，什麼都不改。
/// - 待辦區塊不存在就依 schema 順序建立。
/// - 內容沒有變時（沒有要搬的項目）回傳原字串；重複執行不再有變化。
String moveTodosIntoTodoSection({
  required String content,
  required VaultSchema schema,
  required List<TodoCandidate> moves,
  DateTime? due,
}) {
  final todoHeading = schema.itinerary.todoHeading;
  if (todoHeading == null) throw const TodoSectionMissingException(null);
  if (moves.isEmpty) return content;

  final byHeading = <String, List<TodoCandidate>>{};
  for (final move in moves) {
    if (move.heading == todoHeading) continue;
    byHeading.putIfAbsent(move.heading, () => []).add(move);
  }

  // 搬走的行（依區塊順序、區塊內依原文順序）
  final moved = <String>[];
  var result = content;
  for (final entry in byHeading.entries) {
    final sections = findTextSections(
      result,
      schema,
    ).where((s) => s.heading == entry.key).toList();
    if (sections.length != 1) throw const TodoChangedException();
    final section = sections.single;
    var body = DayBody.parse(sectionBodyOf(section));
    final todos = {for (final t in todosOf(body)) t.index: t};
    final picked = [...entry.value]
      ..sort((a, b) => a.todo.index.compareTo(b.todo.index));
    for (final move in picked) {
      final current = todos[move.todo.index];
      if (current == null || current.line.trim() != move.todo.line.trim()) {
        throw const TodoChangedException();
      }
      final end = body.unitEnd(move.todo.index);
      for (var i = move.todo.index; i < end; i++) {
        moved.addAll(body.blocks[i].lines);
      }
    }
    // 由後往前刪，前面的編號不受影響
    for (final move in picked.reversed) {
      body = body.deleteUnit(move.todo.index);
    }
    result = replaceBodyAfterHeader(
      content: result,
      start: section.start,
      end: section.end,
      raw: section.raw,
      body: body.toText(),
    );
  }
  if (moved.isEmpty) return content;

  var incoming = DayBody.parse(moved.join('\n'));
  if (due != null) {
    for (final todo in todosOf(incoming)) {
      if (!todo.hasDates) {
        incoming = setTodoDates(incoming, todo.index, start: null, due: due);
      }
    }
  }
  final addedText = incoming.toText();
  return updateTodoSection(
    content: result,
    schema: schema,
    create: true,
    change: (body) {
      final existing = body.toText().trimRight();
      return DayBody.parse(
        existing.isEmpty ? addedText : '$existing\n$addedText',
      );
    },
  );
}

import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/services/schema/todo_list.dart';

/// 待辦的日期標籤：`10/18`、`10/15–10/18`；沒有日期為 null
String? todoDateLabel(Todo todo) {
  final range = todo.span;
  if (range == null) return null;
  String md(DateTime d) => '${d.month}/${d.day}';
  return range.$1 == range.$2
      ? md(range.$1)
      : '${md(range.$1)}–${md(range.$2)}';
}

/// 顯示順序：進行中（逾期的在前）→ 還沒到（日期近的在前）→ 沒有日期（原文順序）
List<Todo> sortedOpenTodos(List<Todo> todos, DateTime today) {
  final open = todos.where((t) => !t.done).toList();
  int rank(Todo t) => switch (t.bucketOf(today)) {
    TodoBucket.current => 0,
    TodoBucket.upcoming => 1,
    _ => 2,
  };
  DateTime key(Todo t) => t.span?.$1 ?? DateTime(9999);
  final indexed = open.indexed.toList()
    ..sort((a, b) {
      final r = rank(a.$2).compareTo(rank(b.$2));
      if (r != 0) return r;
      final k = key(a.$2).compareTo(key(b.$2));
      return k != 0 ? k : a.$1.compareTo(b.$1);
    });
  return [for (final e in indexed) e.$2];
}

/// 待辦清單：未完成的依日期排序，已完成的預設收起。
/// 勾選交給 [onToggle]，點內容交給 [onEdit]，新增交給 [onAdd]。
class TodoSectionView extends StatefulWidget {
  final List<Todo> todos;
  final DateTime Function() clock;
  final Future<void> Function(Todo todo, bool done) onToggle;
  final Future<void> Function(Todo todo) onEdit;
  final Future<void> Function() onAdd;

  const TodoSectionView({
    super.key,
    required this.todos,
    required this.onToggle,
    required this.onEdit,
    required this.onAdd,
    this.clock = DateTime.now,
  });

  @override
  State<TodoSectionView> createState() => _TodoSectionViewState();
}

class _TodoSectionViewState extends State<TodoSectionView> {
  bool _showDone = false;

  @override
  Widget build(BuildContext context) {
    final today = widget.clock();
    final open = sortedOpenTodos(widget.todos, today);
    final done = widget.todos.where((t) => t.done).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (open.isEmpty && done.isEmpty)
          const Padding(
            padding: EdgeInsets.only(bottom: 4),
            child: Text('還沒有待辦事項。', style: TextStyle(color: Colors.grey)),
          ),
        for (final todo in open) _row(context, todo, today),
        if (done.isNotEmpty) ...[
          TextButton.icon(
            key: const Key('todo-done-toggle'),
            style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
            onPressed: () => setState(() => _showDone = !_showDone),
            icon: Icon(
              _showDone ? Icons.expand_less : Icons.expand_more,
              size: 18,
            ),
            label: Text('已完成（${done.length}）'),
          ),
          if (_showDone)
            for (final todo in done) _row(context, todo, today),
        ],
        TextButton.icon(
          key: const Key('todo-add'),
          onPressed: widget.onAdd,
          icon: const Icon(Icons.add),
          label: const Text('新增待辦'),
        ),
      ],
    );
  }

  Widget _row(BuildContext context, Todo todo, DateTime today) {
    final theme = Theme.of(context);
    final label = todoDateLabel(todo);
    final overdue = todo.isOverdue(today);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Checkbox(
          key: Key('todo-check-${todo.index}'),
          value: todo.done,
          onChanged: (v) => widget.onToggle(todo, v ?? false),
        ),
        Expanded(
          child: InkWell(
            key: Key('todo-${todo.index}'),
            onTap: () => widget.onEdit(todo),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: todo.text.isEmpty ? '（沒有內容）' : todo.text,
                      style: todo.done
                          ? TextStyle(
                              decoration: TextDecoration.lineThrough,
                              color: muted,
                            )
                          : null,
                    ),
                    if (label != null)
                      TextSpan(
                        text: overdue ? '  $label 已逾期' : '  $label',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: overdue ? theme.colorScheme.error : muted,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/services/reminders/reminder_time.dart';
import 'package:vault_trip/services/schema/reminder_zones.dart';
import 'package:vault_trip/services/schema/todo_list.dart';
import 'package:vault_trip/l10n/active_l10n.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 待辦的日期標籤：`10/18`、`10/15–10/18`；沒有日期為 null
String? todoDateLabel(Todo todo) {
  final range = todo.span;
  if (range == null) return null;
  String md(DateTime d) => '${d.month}/${d.day}';
  return range.$1 == range.$2
      ? md(range.$1)
      : '${md(range.$1)}–${md(range.$2)}';
}

/// 提醒標籤：`10/16 08:30`；標了時區就加簡稱與對應的台灣時間，
/// 例如 `1/25 10:00 JST（台灣 09:00）`（台灣的日期不同時連日期一起寫）
String reminderText(DateTime d, {String? zone}) {
  String hm(DateTime x) =>
      '${x.hour.toString().padLeft(2, '0')}:${x.minute.toString().padLeft(2, '0')}';
  final base = '${d.month}/${d.day} ${hm(d)}';
  final label = reminderZoneLabel(zone);
  if (label == null) return base;
  final home = toHomeWallTime(d, zone!);
  if (home == null || zone == homeZoneId) return '$base $label';
  final sameDay =
      home.year == d.year && home.month == d.month && home.day == d.day;
  final homeText = sameDay ? hm(home) : '${home.month}/${home.day} ${hm(home)}';
  return activeL10n.homeTimeNote('$base $label', homeText);
}

/// 依顯示順序排列 [items]（每個含一筆待辦）：進行中（逾期的在前）→ 還沒到（日期近的在前）→
/// 沒有日期（原順序）。已完成的不處理，呼叫端先濾掉。
List<T> sortTodoEntries<T>(
  List<T> items,
  Todo Function(T item) todoOf,
  DateTime today,
) {
  int rank(Todo t) => switch (t.bucketOf(today)) {
    TodoBucket.current => 0,
    TodoBucket.upcoming => 1,
    _ => 2,
  };
  DateTime key(Todo t) => t.span?.$1 ?? DateTime(9999);
  final indexed = items.indexed.toList()
    ..sort((a, b) {
      final ta = todoOf(a.$2), tb = todoOf(b.$2);
      final r = rank(ta).compareTo(rank(tb));
      if (r != 0) return r;
      final k = key(ta).compareTo(key(tb));
      return k != 0 ? k : a.$1.compareTo(b.$1);
    });
  return [for (final e in indexed) e.$2];
}

/// 顯示順序的未完成待辦，見 [sortTodoEntries]
List<Todo> sortedOpenTodos(List<Todo> todos, DateTime today) =>
    sortTodoEntries(todos.where((t) => !t.done).toList(), (t) => t, today);

/// 待辦清單：未完成的依日期排序，已完成的預設收起。
/// 勾選交給 [onToggle]，點內容交給 [onEdit]，新增交給 [onAdd]。
class TodoSectionView extends StatefulWidget {
  final List<Todo> todos;
  final Future<void> Function(Todo todo, bool done) onToggle;
  final Future<void> Function(Todo todo) onEdit;
  final Future<void> Function() onAdd;

  const TodoSectionView({
    super.key,
    required this.todos,
    required this.onToggle,
    required this.onEdit,
    required this.onAdd,
  });

  @override
  State<TodoSectionView> createState() => _TodoSectionViewState();
}

class _TodoSectionViewState extends State<TodoSectionView> {
  bool _showDone = false;

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final open = sortedOpenTodos(widget.todos, today);
    final done = widget.todos.where((t) => t.done).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (open.isEmpty && done.isEmpty)
          Padding(
            padding: EdgeInsets.only(bottom: 4),
            child: Text(
              AppLocalizations.of(context).todoEmpty,
              style: TextStyle(color: Colors.grey),
            ),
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
            label: Text(
              AppLocalizations.of(context).todoDoneCount(done.length),
            ),
          ),
          if (_showDone)
            for (final todo in done) _row(context, todo, today),
        ],
        TextButton.icon(
          key: const Key('todo-add'),
          onPressed: widget.onAdd,
          icon: const Icon(Icons.add),
          label: Text(AppLocalizations.of(context).todoAdd),
        ),
      ],
    );
  }

  Widget _row(BuildContext context, Todo todo, DateTime today) => TodoRow(
    todo: todo,
    today: today,
    checkKey: Key('todo-check-${todo.index}'),
    rowKey: Key('todo-${todo.index}'),
    onToggle: (done) => widget.onToggle(todo, done),
    onEdit: () => widget.onEdit(todo),
  );
}

/// 一列待辦：核取方塊、內容、日期標籤（逾期紅字）、可選的來源（首頁用來標示哪份行程）
class TodoRow extends StatelessWidget {
  final Todo todo;
  final DateTime today;
  final Key checkKey;
  final Key rowKey;
  final String? source;
  final ValueChanged<bool> onToggle;
  final VoidCallback onEdit;

  const TodoRow({
    super.key,
    required this.todo,
    required this.today,
    required this.checkKey,
    required this.rowKey,
    required this.onToggle,
    required this.onEdit,
    this.source,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final label = todoDateLabel(todo);
    final overdue = todo.isOverdue(today);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Checkbox(
          key: checkKey,
          value: todo.done,
          onChanged: (v) => onToggle(v ?? false),
        ),
        Expanded(
          child: InkWell(
            key: rowKey,
            onTap: onEdit,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: todo.text.isEmpty
                              ? AppLocalizations.of(context).commonNoContent
                              : todo.text,
                          style: todo.done
                              ? TextStyle(
                                  decoration: TextDecoration.lineThrough,
                                  color: muted,
                                )
                              : null,
                        ),
                        if (label != null)
                          TextSpan(
                            text: overdue
                                ? '  ${AppLocalizations.of(context).overdueLabel(label)}'
                                : '  $label',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: overdue ? theme.colorScheme.error : muted,
                            ),
                          ),
                        if (todo.reminder != null && !todo.done)
                          TextSpan(
                            text:
                                '  ⏰ ${reminderText(todo.reminder!, zone: todo.reminderZone)}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: muted,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (source != null)
                    Text(
                      source!,
                      style: theme.textTheme.labelSmall?.copyWith(color: muted),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

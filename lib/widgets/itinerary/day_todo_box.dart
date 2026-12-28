import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_trip/providers/pending_todo_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/services/itinerary/note_todos.dart';
import 'package:vault_trip/views/itinerary/todo_actions.dart';
import 'package:vault_trip/widgets/itinerary/todo_section.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 某一天涵蓋到的待辦（單日或跨多日），放在當天內容的上方。
/// 可直接勾選、點內容編輯；[showSource] 為 true 時標示來自哪份行程（月曆的選取日會混合多份）。
/// 沒有待辦就不佔空間。已完成的排在後面並劃線。
class DayTodoBox extends ConsumerWidget {
  final List<NoteTodo> todos;
  final bool showSource;

  const DayTodoBox({super.key, required this.todos, this.showSource = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (todos.isEmpty) return const SizedBox.shrink();
    final schema = ref.watch(activeSchemaProvider);
    final pending = ref.watch(pendingTodoDoneProvider);
    final theme = Theme.of(context);
    final today = DateTime.now();
    final shown = [
      for (final t in todos)
        NoteTodo(t.note, withPendingDone(pending, t.note.filePath, t.todo)),
    ];
    final ordered = [
      ...sortTodoEntries(
        shown.where((t) => !t.todo.done).toList(),
        (t) => t.todo,
        today,
      ),
      ...shown.where((t) => t.todo.done),
    ];
    return Container(
      key: const Key('day-todo-box'),
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(8, 8, 12, 4),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Text(
              AppLocalizations.of(context).todoShort,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          for (final (i, item) in ordered.indexed)
            TodoRow(
              todo: item.todo,
              today: today,
              checkKey: Key('day-todo-check-$i'),
              rowKey: Key('day-todo-$i'),
              source: showSource ? item.note.title : null,
              onToggle: (done) => schema == null
                  ? null
                  : TodoActions(
                      ref: ref,
                      note: item.note,
                      schema: schema,
                    ).toggle(context, item.todo, done),
              onEdit: () => schema == null
                  ? null
                  : TodoActions(
                      ref: ref,
                      note: item.note,
                      schema: schema,
                    ).edit(context, item.todo),
            ),
        ],
      ),
    );
  }
}

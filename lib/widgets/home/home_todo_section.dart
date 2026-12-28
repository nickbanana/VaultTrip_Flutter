import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/providers/pending_todo_provider.dart';
import 'package:vault_trip/services/itinerary/note_todos.dart';
import 'package:vault_trip/services/schema/todo_list.dart';
import 'package:vault_trip/views/itinerary/todo_actions.dart';
import 'package:vault_trip/widgets/itinerary/todo_section.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 首頁的待辦區塊：彙整所有行程筆記的待辦，一處看完。
/// 分組：進行中（含逾期）、還沒到、沒有日期；已完成的預設收起。
/// 可直接勾選、點內容編輯、新增（有多份行程時先選是哪一份）。
class HomeTodoSection extends ConsumerStatefulWidget {
  final List<ItineraryNote> notes;
  final VaultSchema schema;
  final DateTime Function() clock;

  const HomeTodoSection({
    super.key,
    required this.notes,
    required this.schema,
    this.clock = DateTime.now,
  });

  @override
  ConsumerState<HomeTodoSection> createState() => _HomeTodoSectionState();
}

/// 「還沒到」一開始最多顯示幾筆（日期近的在前），其餘折疊
const int homeUpcomingLimit = 5;

class _HomeTodoSectionState extends ConsumerState<HomeTodoSection> {
  bool _showDone = false;
  bool _showAllUpcoming = false;

  TodoActions _actions(ItineraryNote note) =>
      TodoActions(ref: ref, note: note, schema: widget.schema);

  Future<void> _add() async {
    final notes = widget.notes;
    if (notes.isEmpty) return;
    var target = notes.first;
    if (notes.length > 1) {
      final picked = await showDialog<ItineraryNote>(
        context: context,
        builder: (context) => SimpleDialog(
          title: Text(AppLocalizations.of(context).todoWhichItinerary),
          children: [
            for (final (i, note) in notes.indexed)
              SimpleDialogOption(
                key: Key('home-todo-note-$i'),
                onPressed: () => Navigator.pop(context, note),
                child: Text(note.title),
              ),
          ],
        ),
      );
      if (picked == null || !mounted) return;
      target = picked;
    }
    await _actions(target).add(context, initialDate: widget.clock());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final today = widget.clock();
    final pending = ref.watch(pendingTodoDoneProvider);
    final all = [
      for (final e in collectTodos(widget.notes, widget.schema))
        NoteTodo(e.note, withPendingDone(pending, e.note.filePath, e.todo)),
    ];
    final entries = [for (final (i, e) in all.indexed) (i, e)];
    final open = entries.where((e) => !e.$2.todo.done).toList();
    final done = entries.where((e) => e.$2.todo.done).toList();

    List<(int, NoteTodo)> group(TodoBucket bucket) => sortTodoEntries(
      open.where((e) => e.$2.todo.bucketOf(today) == bucket).toList(),
      (e) => e.$2.todo,
      today,
    );

    Widget row((int, NoteTodo) e) {
      final (n, item) = e;
      return TodoRow(
        todo: item.todo,
        today: today,
        checkKey: Key('home-todo-check-$n'),
        rowKey: Key('home-todo-$n'),
        source: item.note.title,
        onToggle: (v) => _actions(item.note).toggle(context, item.todo, v),
        onEdit: () => _actions(item.note).edit(context, item.todo),
      );
    }

    Widget label(String text) => Padding(
      padding: const EdgeInsets.only(top: 8, left: 4),
      child: Text(
        text,
        style: theme.textTheme.labelLarge?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
    );

    final groups = [
      (TodoBucket.current, AppLocalizations.of(context).todoCurrent),
      (TodoBucket.upcoming, AppLocalizations.of(context).todoUpcoming),
      (TodoBucket.undated, AppLocalizations.of(context).todoUndated),
    ];

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              AppLocalizations.of(context).todoSectionTitle,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (all.isEmpty)
                    Padding(
                      padding: EdgeInsets.all(8),
                      child: Text(
                        AppLocalizations.of(context).todoEmpty,
                        style: TextStyle(color: Colors.grey),
                      ),
                    ),
                  for (final (bucket, title, items) in [
                    for (final (b, t) in groups) (b, t, group(b)),
                  ])
                    if (items.isNotEmpty) ...[
                      label(title),
                      // 「還沒到」可能很長：先只顯示日期最近的幾筆
                      for (final e
                          in bucket == TodoBucket.upcoming && !_showAllUpcoming
                              ? items.take(homeUpcomingLimit)
                              : items)
                        row(e),
                      if (bucket == TodoBucket.upcoming &&
                          items.length > homeUpcomingLimit)
                        TextButton(
                          key: const Key('home-todo-upcoming-toggle'),
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: () => setState(
                            () => _showAllUpcoming = !_showAllUpcoming,
                          ),
                          child: Text(
                            _showAllUpcoming
                                ? AppLocalizations.of(
                                    context,
                                  ).homeTodoShowRecent(homeUpcomingLimit)
                                : AppLocalizations.of(
                                    context,
                                  ).homeTodoMoreShowAll(
                                    items.length - homeUpcomingLimit,
                                  ),
                          ),
                        ),
                    ],
                  if (done.isNotEmpty) ...[
                    TextButton.icon(
                      key: const Key('home-todo-done-toggle'),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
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
                      for (final e in done) row(e),
                  ],
                  TextButton.icon(
                    key: const Key('home-todo-add'),
                    onPressed: _add,
                    icon: const Icon(Icons.add),
                    label: Text(AppLocalizations.of(context).todoAdd),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

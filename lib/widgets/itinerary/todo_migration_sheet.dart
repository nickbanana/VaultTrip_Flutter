import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/utils/date_format.dart';
import 'package:vault_trip/services/schema/todo_migration.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 搬入面板的結果：要搬的項目，與替它們（沒有日期的）加上的截止日
class TodoMigrationChoice {
  final List<TodoCandidate> moves;
  final DateTime? due;
  const TodoMigrationChoice(this.moves, this.due);
}

/// 搬入既有核取項目的預覽面板：依來源區塊分組，逐項勾選（預設都不選，可整個區塊全選），
/// 可替沒有日期的待辦加上一個截止日。按「搬入」才回傳；取消回傳 null。
Future<TodoMigrationChoice?> showTodoMigrationSheet(
  BuildContext context, {
  required List<TodoCandidate> candidates,
  required String todoHeading,
}) => showModalBottomSheet<TodoMigrationChoice>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) =>
      _MigrationSheet(candidates: candidates, todoHeading: todoHeading),
);

class _MigrationSheet extends StatefulWidget {
  final List<TodoCandidate> candidates;
  final String todoHeading;

  const _MigrationSheet({required this.candidates, required this.todoHeading});

  @override
  State<_MigrationSheet> createState() => _MigrationSheetState();
}

class _MigrationSheetState extends State<_MigrationSheet> {
  final Set<int> _selected = {};
  DateTime? _due;

  List<String> get _headings => [
    for (final c in widget.candidates)
      if (widget.candidates.indexWhere((o) => o.heading == c.heading) ==
          widget.candidates.indexOf(c))
        c.heading,
  ];

  Iterable<int> _indexesOf(String heading) => [
    for (final (i, c) in widget.candidates.indexed)
      if (c.heading == heading) i,
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppLocalizations.of(
                    context,
                  ).todoMigrateInto(widget.todoHeading),
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  AppLocalizations.of(context).todoMigrateIntro,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final (g, heading) in _headings.indexed) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            AppLocalizations.of(context).moveFrom(heading),
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ),
                        TextButton(
                          key: Key('migrate-all-$g'),
                          onPressed: () => setState(() {
                            final ids = _indexesOf(heading).toList();
                            if (ids.every(_selected.contains)) {
                              _selected.removeAll(ids);
                            } else {
                              _selected.addAll(ids);
                            }
                          }),
                          child: Text(
                            AppLocalizations.of(context).commonSelectAll,
                          ),
                        ),
                      ],
                    ),
                  ),
                  for (final i in _indexesOf(heading))
                    CheckboxListTile(
                      key: Key('migrate-item-$i'),
                      dense: true,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: _selected.contains(i),
                      onChanged: (v) => setState(
                        () =>
                            v == true ? _selected.add(i) : _selected.remove(i),
                      ),
                      title: Text(
                        widget.candidates[i].todo.text.isEmpty
                            ? AppLocalizations.of(context).commonNoContent
                            : widget.candidates[i].todo.text,
                        style: widget.candidates[i].todo.done
                            ? const TextStyle(
                                decoration: TextDecoration.lineThrough,
                              )
                            : null,
                      ),
                      subtitle: widget.candidates[i].todo.children > 0
                          ? Text(
                              AppLocalizations.of(context).todoWithChildren(
                                widget.candidates[i].todo.children,
                              ),
                            )
                          : null,
                    ),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    key: const Key('migrate-due'),
                    icon: const Icon(Icons.event, size: 18),
                    label: Text(
                      _due == null
                          ? AppLocalizations.of(context).todoMigrateDueNone
                          : AppLocalizations.of(
                              context,
                            ).todoMigrateDue(formatDate(_due!)),
                    ),
                    style: OutlinedButton.styleFrom(
                      alignment: Alignment.centerLeft,
                    ),
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: _due ?? DateTime.now(),
                        firstDate: DateTime(2000),
                        lastDate: DateTime(2100),
                      );
                      if (picked != null) setState(() => _due = picked);
                    },
                  ),
                ),
                if (_due != null)
                  IconButton(
                    key: const Key('migrate-due-clear'),
                    tooltip: AppLocalizations.of(context).todoMigrateNoDue,
                    icon: const Icon(Icons.close),
                    onPressed: () => setState(() => _due = null),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(AppLocalizations.of(context).commonCancel),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  key: const Key('migrate-confirm'),
                  onPressed: _selected.isEmpty
                      ? null
                      : () => Navigator.pop(
                          context,
                          TodoMigrationChoice([
                            for (final i in _selected.toList()..sort())
                              widget.candidates[i],
                          ], _due),
                        ),
                  child: Text(
                    AppLocalizations.of(context).moveInCount(_selected.length),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

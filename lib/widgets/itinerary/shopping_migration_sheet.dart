import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/services/itinerary/shopping_migration.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 搬進獨立代購清單筆記的預覽面板：依來源行程筆記分組，逐項勾選
/// （有核取方塊的預設勾選；沒有核取方塊的舊寫法預設不勾，可能是連結或說明）。
/// 按「搬入」才回傳選到的項目；取消回傳 null。
Future<List<ShoppingMoveCandidate>?> showShoppingMigrationSheet(
  BuildContext context, {
  required List<ShoppingMoveCandidate> candidates,
  required String targetLabel,
}) => showModalBottomSheet<List<ShoppingMoveCandidate>>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) =>
      _MigrationSheet(candidates: candidates, targetLabel: targetLabel),
);

class _MigrationSheet extends StatefulWidget {
  final List<ShoppingMoveCandidate> candidates;
  final String targetLabel;

  const _MigrationSheet({required this.candidates, required this.targetLabel});

  @override
  State<_MigrationSheet> createState() => _MigrationSheetState();
}

class _MigrationSheetState extends State<_MigrationSheet> {
  late final Set<int> _selected = {
    for (final (i, c) in widget.candidates.indexed)
      if (c.item.hasCheckbox) i,
  };

  /// 來源筆記：路徑 → 標題（標題可能相同，所以依路徑分組）
  Map<String, String> get _sources => {
    for (final c in widget.candidates) c.path: c.noteTitle,
  };

  Iterable<int> _indexesOf(String path) => [
    for (final (i, c) in widget.candidates.indexed)
      if (c.path == path) i,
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
                  ).shopMigrateInto(widget.targetLabel),
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  '選擇要從行程筆記搬走的代購項目：原位置會移除，內容、狀態與子行原樣搬過去。'
                  '修改前會先把原檔備份到 .vault_trip/backups/。',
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
                for (final (g, MapEntry(key: path, value: title))
                    in _sources.entries.indexed) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            AppLocalizations.of(context).moveFrom(title),
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ),
                        TextButton(
                          key: Key('shopping-migrate-all-$g'),
                          onPressed: () => setState(() {
                            final ids = _indexesOf(path).toList();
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
                  for (final i in _indexesOf(path))
                    CheckboxListTile(
                      key: Key('shopping-migrate-item-$i'),
                      dense: true,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: _selected.contains(i),
                      onChanged: (v) => setState(
                        () =>
                            v == true ? _selected.add(i) : _selected.remove(i),
                      ),
                      title: Text(
                        widget.candidates[i].item.name.isEmpty
                            ? AppLocalizations.of(context).commonNoContent
                            : widget.candidates[i].item.name,
                        style: widget.candidates[i].item.done
                            ? const TextStyle(
                                decoration: TextDecoration.lineThrough,
                              )
                            : null,
                      ),
                      subtitle: Text(
                        [
                          if (!widget.candidates[i].item.hasCheckbox)
                            AppLocalizations.of(context).shopMigrateOldStyle,
                          if (widget.candidates[i].item.client != null)
                            widget.candidates[i].item.client!,
                        ].join('　'),
                      ),
                    ),
                ],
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
                  key: const Key('shopping-migrate-confirm'),
                  onPressed: _selected.isEmpty
                      ? null
                      : () => Navigator.pop(context, [
                          for (final i in _selected.toList()..sort())
                            widget.candidates[i],
                        ]),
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

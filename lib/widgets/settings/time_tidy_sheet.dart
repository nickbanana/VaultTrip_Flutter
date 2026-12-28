import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/services/storage/time_tidy_files.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 整理時間寫法的預覽面板：依行程、單日分組，逐行勾選（預設全選）。
/// 每行顯示「原本 → 整理後」。按「整理」才回傳選到的行（沒有選到的行程不列）；
/// 取消回傳 null。[standard] 是標準寫法的說明，例如 `HH:mm，範圍用「-」`。
Future<List<TimeTidyFile>?> showTimeTidySheet(
  BuildContext context, {
  required List<TimeTidyFile> files,
  required String standard,
}) => showModalBottomSheet<List<TimeTidyFile>>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => _TimeTidySheet(files: files, standard: standard),
);

class _TimeTidySheet extends StatefulWidget {
  final List<TimeTidyFile> files;
  final String standard;
  const _TimeTidySheet({required this.files, required this.standard});

  @override
  State<_TimeTidySheet> createState() => _TimeTidySheetState();
}

class _TimeTidySheetState extends State<_TimeTidySheet> {
  /// 取消勾選的行：(檔案編號, 行編號)
  final Set<(int, int)> _off = {};

  int get _selectedCount => [
    for (final (f, file) in widget.files.indexed)
      for (var c = 0; c < file.changes.length; c++)
        if (!_off.contains((f, c))) 1,
  ].length;

  List<TimeTidyFile> get _result => [
    for (final (f, file) in widget.files.indexed)
      if (file.changes.indexed.any((e) => !_off.contains((f, e.$1))))
        TimeTidyFile(
          path: file.path,
          title: file.title,
          changes: [
            for (final (c, change) in file.changes.indexed)
              if (!_off.contains((f, c))) change,
          ],
        ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    var n = 0;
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
                  AppLocalizations.of(context).timeTidyTitle,
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  '把行首的時間統一成 ${widget.standard}。只改時間那一段，其他文字不動；'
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
                for (final (f, file) in widget.files.indexed) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            file.title,
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ),
                        TextButton(
                          key: Key('tidy-file-$f'),
                          onPressed: () => setState(() {
                            final all = [
                              for (var c = 0; c < file.changes.length; c++)
                                (f, c),
                            ];
                            if (all.every(_off.contains)) {
                              _off.removeAll(all);
                            } else {
                              _off.addAll(all);
                            }
                          }),
                          child: Text(
                            AppLocalizations.of(context).selectAllNone,
                          ),
                        ),
                      ],
                    ),
                  ),
                  for (final (c, change) in file.changes.indexed)
                    Builder(
                      builder: (context) {
                        final index = n++;
                        return CheckboxListTile(
                          key: Key('tidy-item-$index'),
                          dense: true,
                          controlAffinity: ListTileControlAffinity.leading,
                          value: !_off.contains((f, c)),
                          onChanged: (v) => setState(
                            () => v == true
                                ? _off.remove((f, c))
                                : _off.add((f, c)),
                          ),
                          title: Text('${change.before}  →  ${change.after}'),
                          subtitle: Text(
                            '${change.dayTitle.replaceFirst(RegExp(r'^#+\s*'), '')}'
                            '${change.rest.isEmpty ? '' : '：${change.rest}'}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        );
                      },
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
                  key: const Key('tidy-confirm'),
                  onPressed: _selectedCount == 0
                      ? null
                      : () => Navigator.pop(context, _result),
                  child: Text(
                    AppLocalizations.of(context).timeTidyCount(_selectedCount),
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

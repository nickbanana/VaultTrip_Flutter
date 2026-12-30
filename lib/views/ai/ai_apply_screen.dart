import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/services/diagnostics/error_log.dart';
import 'package:vault_trip/providers/ai_provider.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/services/ai/ai_apply.dart';
import 'package:vault_trip/services/ai/ai_diff.dart';
import 'package:vault_trip/services/ai/ai_export.dart';
import 'package:vault_trip/services/ai/ai_reply.dart';
import 'package:vault_trip/services/ai/ai_segment.dart';
import 'package:vault_trip/services/storage/ai_apply_files.dart';
import 'package:vault_trip/services/storage/new_note.dart';
import 'package:vault_trip/widgets/common/centered_message.dart';
import 'package:vault_trip/widgets/common/messages.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 看過 AI 改了什麼，勾選後才寫進筆記
class AiApplyScreen extends ConsumerStatefulWidget {
  static const routeName = 'ai-apply';

  /// AI 的回覆，可以是整則聊天內容
  final String reply;
  const AiApplyScreen({super.key, required this.reply});

  static Route<void> route(String reply) => MaterialPageRoute<void>(
    settings: const RouteSettings(name: routeName),
    builder: (_) => AiApplyScreen(reply: reply),
  );

  /// 讀剪貼簿再開啟；使用者按了才呼叫。[replace] 是換掉目前這頁，返回時不會看到它
  static Future<void> openFromClipboard(
    BuildContext context, {
    bool replace = false,
  }) async {
    final navigator = Navigator.of(context, rootNavigator: true);
    final current = ModalRoute.of(context);
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!navigator.mounted) return;
    final apply = route(data?.text ?? '');
    // 讀剪貼簿時使用者可能已經返回，那就不是目前這頁了
    if (replace && (current?.isCurrent ?? false)) {
      await navigator.pushReplacement(apply);
    } else {
      await navigator.push(apply);
    }
  }

  @override
  ConsumerState<AiApplyScreen> createState() => _AiApplyScreenState();
}

class _AiApplyScreenState extends ConsumerState<AiApplyScreen> {
  late final List<AiReplySegment> _all = parseAiReplyParts(widget.reply);

  /// 各段的代號，用來記住移除過哪些（[aiRemovedProvider]）
  late final List<String> _keys = aiSegmentKeys(_all);

  /// 各段在已移除清單上的名稱
  late final List<({String title, String? detail})> _labels = aiSegmentLabels(
    _all,
  );

  /// 已移除清單有沒有展開
  bool _showRemoved = false;

  /// 使用者自己改過的勾選，與當時看到的警告；警告變了就不算數
  final _chosen = <int, (bool, String)>{};
  final _placements = <int, AiPlacement>{};
  final _fileNames = <int, TextEditingController>{};

  /// 展開的「沒有變動」（段落、第幾處）
  final _expanded = <(int, int)>{};

  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    for (final c in _fileNames.values) {
      c.dispose();
    }
    super.dispose();
  }

  /// 勾選的段落（在 [changes] 的位置）
  Set<int> _selectedOf(List<int> ids, List<AiChange> changes) => {
    for (var i = 0; i < changes.length; i++)
      if (changes[i].state == AiChangeState.ready &&
          (_choiceOf(ids[i], changes[i]) ?? changes[i].selectedByDefault))
        i,
  };

  bool? _choiceOf(int index, AiChange change) {
    final chosen = _chosen[index];
    return chosen != null && chosen.$2 == change.warnings.join('\n')
        ? chosen.$1
        : null;
  }

  @override
  Widget build(BuildContext context) {
    if (_all.isEmpty) {
      return _scaffold(
        CenteredMessage(
          widget.reply.trim().isEmpty
              ? AppLocalizations.of(context).aiApplyClipboardEmpty
              : AppLocalizations.of(context).aiApplyNothingFound(aiSegmentMark),
        ),
      );
    }
    final removedAsync = ref.watch(aiRemovedProvider);
    if (!removedAsync.hasValue && !removedAsync.hasError) {
      return _scaffold(const Center(child: CircularProgressIndicator()));
    }
    final removed = removedAsync.value ?? const <String>{};
    // 還在清單上的段落在 [_all] 的位置。以段落為 key 的狀態都用這個位置，
    // 移除別段時不會跟錯。
    final ids = [
      for (var i = 0; i < _all.length; i++)
        if (!removed.contains(_keys[i])) i,
    ];
    if (ids.isEmpty) {
      return _scaffold(
        ListView(
          padding: const EdgeInsets.all(12),
          children: [
            const SizedBox(height: 48),
            CenteredMessage(AppLocalizations.of(context).aiApplyAllRemoved),
            _removedList(removed),
          ],
        ),
      );
    }
    final settings = ref.watch(settingsProvider).value;
    if (settings != null && (settings.vaultPath ?? '').isEmpty) {
      return _scaffold(
        CenteredMessage(AppLocalizations.of(context).shareChooseFolderFirst),
      );
    }
    final async = ref.watch(aiVaultDataProvider);
    final data = async.value;
    if (data == null) {
      final error = async.error ?? ref.watch(parsedNotesProvider).error;
      return _scaffold(
        error != null
            ? CenteredMessage(
                AppLocalizations.of(context).shareReadFailed(error),
              )
            : const Center(child: CircularProgressIndicator()),
      );
    }

    final segments = markDuplicates([for (final id in ids) _all[id]]);
    final placements = {for (final (i, id) in ids.indexed) i: ?_placements[id]};
    final defaults = reviewAiReply(data, segments, placements: placements);
    final selected = _selectedOf(ids, defaults);
    final changes = reviewAiReply(
      data,
      segments,
      placements: placements,
      selected: selected,
    );
    final warned = selected.where((i) => changes[i].warnings.isNotEmpty).length;
    // 筆記正在重新讀取時，畫面上可能是舊內容，先不能套用
    final busy = _saving || async.isLoading;
    return PopScope(
      canPop: !_saving,
      child: _scaffold(
        ListView(
          padding: const EdgeInsets.all(12),
          children: [
            if (_error case final error?)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  error,
                  key: const Key('ai-apply-error'),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            for (var i = 0; i < changes.length; i++)
              _card(ids[i], changes[i], selected.contains(i)),
            if (ids.length < _all.length) _removedList(removed),
          ],
        ),
        bottom: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (warned > 0)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      AppLocalizations.of(context).aiApplyWarned(warned),
                      key: const Key('ai-selected-warned'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                Row(
                  children: [
                    if (changes.length > 1) ...[
                      _selectAll(ids, changes, selected),
                      const SizedBox(width: 12),
                    ],
                    Expanded(
                      child: FilledButton(
                        key: const Key('ai-apply'),
                        onPressed: busy || selected.isEmpty
                            ? null
                            : () =>
                                  _apply(data, segments, placements, selected),
                        child: Text(
                          _saving
                              ? AppLocalizations.of(context).aiApplyWriting
                              : selected.isEmpty
                              ? AppLocalizations.of(context).aiApplyNoneSelected
                              : AppLocalizations.of(
                                  context,
                                ).aiApplyCount(selected.length),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 全選，已經全選就全部取消。能套用的都算，包含有警告、預設不勾的
  Widget _selectAll(List<int> ids, List<AiChange> changes, Set<int> selected) {
    final ready = [
      for (final (i, c) in changes.indexed)
        if (c.state == AiChangeState.ready) i,
    ];
    final all = ready.isNotEmpty && selected.length == ready.length;
    void toggle() => setState(() {
      for (final i in ready) {
        _chosen[ids[i]] = (!all, changes[i].warnings.join('\n'));
      }
    });
    final onTap = _saving || ready.isEmpty ? null : toggle;
    return InkWell(
      key: const Key('ai-select-all'),
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Checkbox(
            tristate: true,
            value: all ? true : (selected.isEmpty ? false : null),
            onChanged: onTap == null ? null : (_) => toggle(),
          ),
          Text(AppLocalizations.of(context).commonSelectAll),
          const SizedBox(width: 8),
        ],
      ),
    );
  }

  Widget _scaffold(Widget body, {Widget? bottom}) => Scaffold(
    appBar: AppBar(title: Text(AppLocalizations.of(context).aiApplyTitle)),
    body: body,
    bottomNavigationBar: bottom,
  );

  /// [index] 是段落在 [_all] 的位置
  Widget _card(int index, AiChange change, bool selected) {
    final theme = Theme.of(context);
    final ready = change.state == AiChangeState.ready;
    int count(AiDiffKind kind) =>
        change.diff.where((d) => d.kind == kind).length;
    final path = change.notePath;
    final placement = change.placement;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Checkbox(
                  key: Key('ai-change-$index'),
                  value: selected,
                  semanticLabel: AppLocalizations.of(
                    context,
                  ).aiApplySemantic(change.title),
                  onChanged: ready && !_saving
                      ? (v) => setState(
                          () => _chosen[index] = (
                            v ?? false,
                            change.warnings.join('\n'),
                          ),
                        )
                      : null,
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(change.title, style: theme.textTheme.titleMedium),
                      if (path != null)
                        Text(
                          '${aiNoteName(path)}'
                          '${ready ? '　+${count(AiDiffKind.added)} −${count(AiDiffKind.removed)}' : ''}',
                          style: theme.textTheme.bodySmall,
                        ),
                    ],
                  ),
                ),
                IconButton(
                  key: Key('ai-remove-$index'),
                  tooltip: AppLocalizations.of(context).aiApplyRemoveFromList,
                  icon: const Icon(Icons.delete_outline),
                  onPressed: _saving
                      ? null
                      : () => _remove(index, change.title),
                ),
              ],
            ),
            if (change.problem case final problem?)
              _message(Icons.block, problem, theme.colorScheme.error),
            if (change.state == AiChangeState.unchanged)
              _message(
                Icons.check,
                AppLocalizations.of(context).aiApplyNoChange,
                theme.colorScheme.onSurfaceVariant,
              ),
            for (final w in change.warnings)
              _message(Icons.warning_amber_rounded, w, theme.colorScheme.error),
            for (final n in change.notes)
              _message(
                Icons.info_outline,
                n,
                theme.colorScheme.onSurfaceVariant,
              ),
            if (placement != null) _placementPicker(index, change, placement),
            if (change.state != AiChangeState.unchanged) ...[
              const SizedBox(height: 8),
              ..._diff(index, change.diff),
            ],
          ],
        ),
      ),
    );
  }

  Widget _message(IconData icon, String text, Color color) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 6),
        Expanded(
          child: Text(text, style: TextStyle(color: color)),
        ),
      ],
    ),
  );

  /// 新的一天放哪份筆記、新景點放哪個類別
  Widget _placementPicker(int index, AiChange change, AiPlacement placement) {
    void set(AiPlacement value) => setState(() => _placements[index] = value);
    const createNew = '';
    if (change.sectionOptions.isNotEmpty) {
      final target = change.segment.target! as AiPlaceTarget;
      return Column(
        children: [
          // 清單還不存在才問：建立新的，或改放進既有的
          if (change.noteOptions.isNotEmpty || placement.newFileStem != null)
            _dropdown(
              index,
              name: 'ai-list',
              label: AppLocalizations.of(context).aiApplyPutIn,
              value: placement.notePath ?? createNew,
              options: {
                createNew: AppLocalizations.of(
                  context,
                ).aiApplyNewList(target.list.split('/').last),
                for (final path in change.noteOptions) path: aiNoteName(path),
              },
              onChanged: (v) =>
                  set(AiPlacement(notePath: v == createNew ? null : v)),
            ),
          _dropdown(
            index,
            label: AppLocalizations.of(context).aiApplyCategory,
            value: placement.placeSection!,
            options: {for (final s in change.sectionOptions) s: s},
            onChanged: (v) =>
                set(AiPlacement(placeSection: v, notePath: placement.notePath)),
          ),
        ],
      );
    }
    final date = (change.segment.target! as AiDayTarget).date;
    final stem = itineraryStem(date);
    final isNew = placement.newFileStem != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _dropdown(
          index,
          label: AppLocalizations.of(context).aiApplyPutIn,
          value: isNew ? createNew : placement.notePath!,
          options: {
            for (final path in change.noteOptions) path: aiNoteName(path),
            createNew: AppLocalizations.of(context).aiApplyCreateNote,
          },
          onChanged: (v) => set(
            v == createNew
                ? AiPlacement(newFileStem: _fileNames[index]?.text ?? stem)
                : AiPlacement(notePath: v),
          ),
        ),
        if (isNew)
          TextField(
            key: Key('ai-file-$index'),
            controller: _fileNames[index] ??= TextEditingController(
              text: placement.newFileStem,
            ),
            enabled: !_saving,
            decoration: InputDecoration(
              labelText: AppLocalizations.of(context).aiApplyNewFileName,
              suffixText: '.md',
            ),
            onChanged: (v) => set(AiPlacement(newFileStem: v)),
          ),
      ],
    );
  }

  Widget _dropdown(
    int index, {
    required String label,
    required String value,
    String name = 'ai-place',
    required Map<String, String> options,
    required ValueChanged<String> onChanged,
  }) => Row(
    children: [
      Text('$label：'),
      Expanded(
        child: DropdownButton<String>(
          key: Key('$name-$index'),
          isExpanded: true,
          value: value,
          items: [
            for (final MapEntry(:key, value: text) in options.entries)
              DropdownMenuItem(value: key, child: Text(text)),
          ],
          onChanged: _saving
              ? null
              : (v) {
                  if (v != null) onChanged(v);
                },
        ),
      ),
    ],
  );

  /// 連續沒改的行超過這麼多就收合，前後各留一行
  static const int _foldFrom = 4;

  List<Widget> _diff(int index, List<AiDiffLine> diff) {
    final rows = <Widget>[];
    var fold = 0;
    for (var i = 0; i < diff.length;) {
      if (diff[i].kind != AiDiffKind.same) {
        rows.add(_line(diff[i++]));
        continue;
      }
      var end = i;
      while (end < diff.length && diff[end].kind == AiDiffKind.same) {
        end++;
      }
      final id = (index, fold++);
      if (end - i < _foldFrom || _expanded.contains(id)) {
        rows.addAll(diff.sublist(i, end).map(_line));
      } else {
        // 開頭留標題那一行；修改的前後留一行看得出位置
        final from = i + 1;
        final to = end == diff.length ? end : end - 1;
        rows
          ..add(_line(diff[i]))
          ..add(
            InkWell(
              key: Key('ai-fold-$index-${id.$2}'),
              onTap: () => setState(() => _expanded.add(id)),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  AppLocalizations.of(context).aiUnchangedLines(to - from),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ),
          )
          ..addAll(diff.sublist(to, end).map(_line));
      }
      i = end;
    }
    return rows;
  }

  Widget _line(AiDiffLine line) {
    final colors = Theme.of(context).colorScheme;
    final (sign, background, foreground) = switch (line.kind) {
      AiDiffKind.same => ('  ', null, colors.onSurface),
      AiDiffKind.removed => (
        '− ',
        colors.errorContainer,
        colors.onErrorContainer,
      ),
      AiDiffKind.added => (
        '+ ',
        colors.primaryContainer,
        colors.onPrimaryContainer,
      ),
    };
    return Container(
      width: double.infinity,
      color: background,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      child: Text('$sign${line.text}', style: TextStyle(color: foreground)),
    );
  }

  /// 移除過的不會再出現，所以留一個找回來的地方
  /// 已移除的段落：平常收成一行，點開可以逐段復原。
  /// app 沒有存內容，只記得哪些不要顯示，所以沒有「真的刪除」。
  Widget _removedList(Set<String> removed) {
    final theme = Theme.of(context);
    final ids = [
      for (var i = 0; i < _all.length; i++)
        if (removed.contains(_keys[i])) i,
    ];
    void restore(Iterable<int> ids) {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ref.read(aiRemovedProvider.notifier).restore([
        for (final id in ids) _keys[id],
      ]);
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: TextButton.icon(
                key: const Key('ai-removed-toggle'),
                onPressed: () => setState(() => _showRemoved = !_showRemoved),
                icon: Icon(
                  _showRemoved ? Icons.expand_less : Icons.expand_more,
                ),
                label: Text(
                  AppLocalizations.of(context).aiRemovedCount(ids.length),
                ),
              ),
            ),
            TextButton(
              onPressed: _saving ? null : () => restore(ids),
              child: Text(AppLocalizations.of(context).aiApplyUndoAll),
            ),
          ],
        ),
        if (_showRemoved)
          for (final id in ids)
            ListTile(
              key: Key('ai-removed-$id'),
              dense: true,
              title: Text(_labels[id].title),
              subtitle: _labels[id].detail == null
                  ? null
                  : Text(
                      _labels[id].detail!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
              trailing: TextButton(
                key: Key('ai-restore-$id'),
                onPressed: _saving ? null : () => restore([id]),
                child: Text(AppLocalizations.of(context).aiApplyUndo),
              ),
            ),
      ],
    );
  }

  /// 從清單移除一段；不動筆記，可以復原
  void _remove(int id, String title) {
    final removed = ref.read(aiRemovedProvider.notifier);
    removed.remove(_keys[id]);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context).aiRemovedTitle(title)),
          action: SnackBarAction(
            label: AppLocalizations.of(context).aiApplyUndo,
            onPressed: () => removed.restore([_keys[id]]),
          ),
        ),
      );
  }

  Future<void> _apply(
    AiVaultData data,
    List<AiReplySegment> segments,
    Map<int, AiPlacement> placements,
    Set<int> selected,
  ) async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final l10n = AppLocalizations.of(context);
    final notes = ref.read(parsedNotesProvider.notifier);
    String? error;
    try {
      final files = buildAiFiles(
        data,
        segments,
        selected: selected,
        placements: placements,
      );
      await writeAiFiles(
        storage: await ref.read(vaultStorageProvider.future),
        before: {
          for (final n in data.notes)
            if (files.updated.containsKey(n.filePath))
              n.filePath: data.contentOf(n)!,
        },
        files: files,
      );
    } on AiApplyOutdated {
      error = l10n.aiApplyChangedRecheck;
      _chosen.clear();
    } on AiApplyInterrupted catch (e) {
      recordError(e.cause);
      String names(List<String> paths) => paths.isEmpty
          ? l10n.commonNone
          : paths.map(aiNoteName).join(l10n.listSeparator);
      error =
          l10n.aiApplyInterrupted(
            '${e.cause}',
            names(e.written),
            names(e.remaining),
          ) +
          (e.backupFolder == null
              ? ''
              : '\n${l10n.aiApplyBackupAt('${e.backupFolder}')}');
    } catch (e) {
      recordError(e);
      error = l10n.aiNotWritten(e);
    }
    await notes.updateAfterWrite();
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _saving = false;
        _error = error;
      });
      return;
    }
    setState(() => _saving = false);
    popWithMessage(context, l10n.aiApplied(selected.length));
  }
}

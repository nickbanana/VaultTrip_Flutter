import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/services/diagnostics/error_log.dart';
import 'package:vault_trip/services/schema/schema_change.dart';
import 'package:vault_trip/widgets/itinerary/details_input.dart';
import 'package:vault_trip/views/itinerary/day_item_actions.dart';
import 'package:vault_trip/widgets/common/confirm_dialog.dart';
import 'package:vault_trip/widgets/common/messages.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/services/itinerary/place_reference.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/day_patcher.dart';
import 'package:vault_trip/services/schema/section_patcher.dart';
import 'package:vault_trip/services/storage/place_editor.dart';
import 'package:vault_trip/widgets/itinerary/place_picker_sheet.dart';
import 'package:vault_trip/widgets/itinerary/time_sheet.dart';
import 'package:vault_trip/l10n/active_l10n.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 文字區塊無法定位時的說明（標題或內容已被改過）
String get sectionNotEditableMessage => activeL10n.errSectionNotEditable;

/// 單日無法定位時的說明（內容已被改過）
String get dayNotEditableMessage => activeL10n.errDayNotEditable;

/// 編輯單日標題底下的內容（儲存成功 pop(true)）。
///
/// 預設以 block 清單編輯：一行 bullet 是一個項目，整行只有景點連結的項目顯示成景點引用，
/// 其他看不懂的內容（表格、段落…）是「已原樣保留」的原文。右上角可切換成原文模式。
/// 只換掉這一天標題之後的文字，檔案其他地方不動；沒動過的 block 逐字不變。
class EditDayScreen extends ConsumerStatefulWidget {
  /// 行程筆記的路徑（相對於旅途資料夾）
  final String filePath;

  /// 單日標題，例如 `### 📆 2025/10/18（六）`；文字區塊則是區塊標題
  final String title;

  /// 要編輯的單日；與 [section] 二選一
  final DayRef? day;

  /// 要編輯的文字區塊（行程的航班、交通…）；與 [day] 二選一
  final SectionRef? section;

  /// 標題行之後的現有內容
  final String initialBody;

  const EditDayScreen({
    super.key,
    required this.filePath,
    required this.title,
    required DayRef this.day,
    required this.initialBody,
  }) : section = null;

  /// 編輯單日以外的文字區塊
  const EditDayScreen.section({
    super.key,
    required this.filePath,
    required this.title,
    required SectionRef this.section,
    required this.initialBody,
  }) : day = null;

  @override
  ConsumerState<EditDayScreen> createState() => _EditDayScreenState();
}

class _EditDayScreenState extends ConsumerState<EditDayScreen> {
  late DayBody _body = DayBody.parse(widget.initialBody);
  late final TextEditingController _raw = TextEditingController();
  final FocusNode _rawFocus = FocusNode();
  bool _rawMode = false;

  /// 最後選取（輸入框取得焦點或點選）的 block；新增與引用景點插在它之後
  int? _selectedId;

  /// 新增後要取得焦點的項目
  int? _focusId;

  bool _saving = false;

  /// 使用者已確認放棄修改；讓返回不再被攔截
  bool _discarded = false;

  String get _text => _rawMode ? _raw.text : _body.toText();
  bool get _dirty => _text != widget.initialBody;

  /// 編輯的是單日（項目行首可以有時間）；文字區塊（航班、交通…）沒有時間的概念
  bool get _dayMode => widget.day != null;

  @override
  void initState() {
    super.initState();
    _raw.addListener(() {
      if (_rawMode) setState(() {});
    });
  }

  @override
  void dispose() {
    _raw.dispose();
    _rawFocus.dispose();
    super.dispose();
  }

  void _toggleRaw() => setState(() {
    if (_rawMode) {
      _body = DayBody.parse(_raw.text);
      _selectedId = null;
    } else {
      _raw.text = _body.toText();
    }
    _rawMode = !_rawMode;
  });

  int? get _selectedIndex {
    final id = _selectedId;
    if (id == null) return null;
    final index = _body.blocks.indexWhere((b) => b.id == id);
    return index == -1 ? null : index;
  }

  void _update(DayBody next, {int? focusId}) => setState(() {
    _body = next;
    _focusId = focusId;
  });

  /// 在選取的 block 之後新增項目 [text]（沒有選取就接在最後）
  void _addItem(String text, {int? after}) {
    final at = after ?? _selectedIndex;
    final next = _body.insertItemAfter(at, text);
    final created = next.blocks[_body.insertedIndex(at)];
    setState(() {
      _body = next;
      _selectedId = created.id;
      _focusId = text.isEmpty ? created.id : null;
    });
  }

  Future<void> _pickPlace() async {
    final link = await showPlacePicker(context);
    if (!mounted) return;
    if (link != null) {
      if (_rawMode) {
        _raw.value = insertAtSelection(_raw.value, link);
      } else {
        _addItem(link);
      }
    }
    if (_rawMode) _rawFocus.requestFocus();
  }

  Future<void> _replacePlace(int index) async {
    final link = await showPlacePicker(context);
    if (!mounted || link == null) return;
    _update(
      _dayMode
          ? _body.setItemBody(index, link)
          : _body.setItemText(index, link),
    );
  }

  Future<void> _editTime(int index) async {
    final result = await showTimeSheet(
      context,
      initial: _body.blocks[index].time,
      suggestedStart: _body.suggestedStart(index),
    );
    if (!mounted || result == null) return;
    final entryTime =
        ref.read(activeSchemaProvider)?.dayItem.entryTime ??
        EntryTimeSchema.defaults;
    _update(_body.setTime(index, result.time, entryTime: entryTime));
  }

  Future<void> _delete(int index) async {
    final children = _body.childCount(index);
    if (children > 0) {
      final confirmed = await confirmDialog(
        context,
        title: AppLocalizations.of(context).editDeleteWithChildren(children),
        confirmLabel: AppLocalizations.of(context).commonDelete,
      );
      if (!confirmed || !mounted) return;
    }
    _update(_body.deleteUnit(index));
  }

  Future<void> _save() async {
    if (_saving) return;
    final schema = ref.read(activeSchemaProvider);
    if (schema == null) return;
    setState(() => _saving = true);
    try {
      final notes = ref.read(parsedNotesProvider.notifier);
      final storage = await ref.read(vaultStorageProvider.future);
      final section = widget.section;
      if (section != null) {
        await editSectionBody(
          storage: storage,
          path: widget.filePath,
          schema: schema,
          ref: section,
          body: _text,
        );
      } else {
        await editDayBody(
          storage: storage,
          path: widget.filePath,
          schema: schema,
          ref: widget.day!,
          body: _text,
        );
      }
      await notes.updateAfterWrite();
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        showDayEditError(
          ScaffoldMessenger.of(context),
          e,
          AppLocalizations.of(context).saveFailed,
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _confirmDiscard() async {
    final discard = await confirmDiscardDialog(context);
    if (!discard || !mounted) return;
    setState(() => _discarded = true);
    // 等 PopScope 以 canPop: true 重建之後再返回
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop();
    });
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_dirty || _saving || _discarded,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmDiscard();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.title.replaceFirst(RegExp(r'^#+\s*'), '')),
          actions: [
            IconButton(
              tooltip: _rawMode
                  ? AppLocalizations.of(context).editBlockMode
                  : AppLocalizations.of(context).editShowSource,
              onPressed: _saving ? null : _toggleRaw,
              icon: Icon(_rawMode ? Icons.view_agenda_outlined : Icons.code),
            ),
            IconButton(
              tooltip: AppLocalizations.of(context).commonSave,
              onPressed: _saving ? null : _save,
              icon: _saving
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check),
            ),
          ],
        ),
        body: Column(
          children: [
            Expanded(child: _rawMode ? _buildRaw() : _buildBlocks()),
            if (_dayMode && !_rawMode) _buildTimeHints(),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Row(
                  children: [
                    if (!_rawMode)
                      TextButton.icon(
                        onPressed: _saving ? null : () => _addItem(''),
                        icon: const Icon(Icons.add),
                        label: Text(AppLocalizations.of(context).itemAdd),
                      ),
                    TextButton.icon(
                      onPressed: _saving ? null : _pickPlace,
                      icon: const Icon(Icons.place_outlined),
                      label: Text(AppLocalizations.of(context).editCitePlace),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 時間的提示：有時間的項目沒有依開始時間排好、或時間範圍重疊
  Widget _buildTimeHints() {
    final overlaps = _body.findOverlaps().length;
    final unsorted = !_body.isSortedByTime();
    if (overlaps == 0 && !unsorted) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      child: Row(
        children: [
          if (overlaps > 0)
            Expanded(
              child: Text(
                AppLocalizations.of(context).editOverlapCount(overlaps),
                key: const Key('time-overlap-hint'),
                style: TextStyle(color: scheme.error),
              ),
            )
          else
            const Spacer(),
          if (unsorted)
            TextButton.icon(
              key: const Key('sort-by-time'),
              onPressed: _saving ? null : () => _update(_body.sortByTime()),
              icon: const Icon(Icons.swap_vert),
              label: Text(AppLocalizations.of(context).editSortByTime),
            ),
        ],
      ),
    );
  }

  Widget _buildRaw() => Padding(
    padding: const EdgeInsets.all(16),
    child: TextField(
      controller: _raw,
      focusNode: _rawFocus,
      enabled: !_saving,
      maxLines: null,
      expands: true,
      textAlignVertical: TextAlignVertical.top,
      keyboardType: TextInputType.multiline,
      decoration: InputDecoration(
        hintText: _dayMode
            ? AppLocalizations.of(context).editDayMarkdown
            : AppLocalizations.of(context).editBlockMarkdown,
        border: const OutlineInputBorder(),
      ),
    ),
  );

  Widget _buildBlocks() {
    final blocks = _body.blocks;
    if (blocks.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            AppLocalizations.of(context).editEmpty(
              _dayMode
                  ? AppLocalizations.of(context).thisDay
                  : AppLocalizations.of(context).thisBlock,
            ),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    // 景點引用要對照旅途的景點清單；清單還沒載入時，連結行當作一般項目顯示
    final notes = ref.watch(parsedNotesProvider).value;
    final schema = ref.watch(activeSchemaProvider);
    final index = ref.watch(wikiLinkIndexProvider).value;
    final overlapping = {
      for (final (a, b) in _body.findOverlaps()) ...[a, b],
    };
    final candidates = notes == null || schema == null || index == null
        ? const <PlaceCandidate>[]
        : collectPlaceCandidates(
            notes: notes.notes,
            schema: schema,
            index: index,
          );

    Widget rowAt(BuildContext context, int i) {
      final block = blocks[i];
      final link = block.wholeWikilink;
      final place = link == null || index == null
          ? null
          : findPlaceCandidate(link, candidates, index);
      final selected = block.id == _selectedId;
      final menu = _menu(i, isPlace: place != null);
      final timeButton = _dayMode && block.isItem
          ? _timeButton(i, overlapping: overlapping.contains(i))
          : null;
      final hasTime = _dayMode && block.time != null;
      // 有沒有時間改變時（含輸入文字時行首變成時間），輸入框要依新的內容重建
      final key = ValueKey('${block.id}:$hasTime');

      if (!block.isItem) {
        return _RawRow(
          key: key,
          lines: block.lines,
          selected: selected,
          onTap: () => setState(() => _selectedId = block.id),
          menu: menu,
        );
      }
      if (place != null) {
        return _PlaceRow(
          key: key,
          depth: _body.depthOf(i),
          place: place,
          selected: selected,
          onTap: () => setState(() => _selectedId = block.id),
          timeButton: timeButton,
          menu: menu,
        );
      }
      return _ItemRow(
        key: key,
        depth: _body.depthOf(i),
        text: _dayMode ? block.body : block.text,
        autofocus: block.id == _focusId,
        enabled: !_saving,
        onFocus: () => _selectedId = block.id,
        onChanged: (text) {
          // 輸入框自己持有游標與文字，這裡只把內容同步進 block 模型
          final at = _body.blocks.indexWhere((b) => b.id == block.id);
          if (at == -1) return;
          final next = _dayMode
              ? _body.setItemBody(at, text)
              : _body.setItemText(at, text);
          final timeChanged =
              _dayMode &&
              (_body.blocks[at].time != null) != (next.blocks[at].time != null);
          setState(() {
            _body = next;
            // 輸入的文字讓行首變成（或不再是）時間：重建後要接著輸入
            if (timeChanged) _focusId = block.id;
          });
        },
        onSubmitted: () => _addItem('', after: i),
        timeButton: timeButton,
        menu: menu,
      );
    }

    final list = ListView(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 16),
      children: [for (var i = 0; i < blocks.length; i++) rowAt(context, i)],
    );
    // 點項目以外的空白處：取消選取並收起鍵盤（項目自己的點擊會先被處理）
    return GestureDetector(
      key: const Key('edit-day-blank'),
      behavior: HitTestBehavior.opaque,
      onTap: () {
        FocusManager.instance.primaryFocus?.unfocus();
        if (_selectedId != null) setState(() => _selectedId = null);
      },
      child: list,
    );
  }

  /// 項目的時間：有時間顯示時間，點了開啟設定；沒有時間（全日）顯示一個時鐘圖示
  Widget _timeButton(int i, {bool overlapping = false}) {
    final time = _body.blocks[i].time;
    final onTap = _saving ? null : () => _editTime(i);
    if (time == null) {
      return IconButton(
        key: const Key('time-button'),
        tooltip: AppLocalizations.of(context).editSetTime,
        visualDensity: VisualDensity.compact,
        icon: const Icon(Icons.schedule, size: 20),
        onPressed: onTap,
      );
    }
    final end = time.end;
    final scheme = Theme.of(context).colorScheme;
    return ActionChip(
      key: const Key('time-button'),
      visualDensity: VisualDensity.compact,
      backgroundColor: overlapping ? scheme.errorContainer : null,
      tooltip: overlapping
          ? AppLocalizations.of(context).editTimeOverlap
          : null,
      label: Text(end == null ? '${time.start}' : '${time.start}–$end'),
      onPressed: onTap,
    );
  }

  Widget _menu(int i, {required bool isPlace}) {
    final block = _body.blocks[i];
    return PopupMenuButton<String>(
      tooltip: AppLocalizations.of(context).commonMore,
      enabled: !_saving,
      onSelected: (action) {
        switch (action) {
          case 'up':
            _update(_body.moveUp(i));
          case 'down':
            _update(_body.moveDown(i));
          case 'indent':
            _update(_body.indent(i));
          case 'outdent':
            _update(_body.outdent(i));
          case 'time':
            _editTime(i);
          case 'replace':
            _replacePlace(i);
          case 'delete':
            _delete(i);
        }
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          value: 'up',
          enabled: _body.canMoveUp(i),
          child: Text(AppLocalizations.of(context).editMoveUp),
        ),
        PopupMenuItem(
          value: 'down',
          enabled: _body.canMoveDown(i),
          child: Text(AppLocalizations.of(context).editMoveDown),
        ),
        if (block.isItem) ...[
          PopupMenuItem(
            value: 'indent',
            enabled: _body.canIndent(i),
            child: Text(AppLocalizations.of(context).editIndent),
          ),
          PopupMenuItem(
            value: 'outdent',
            enabled: _body.canOutdent(i),
            child: Text(AppLocalizations.of(context).editOutdent),
          ),
        ],
        if (_dayMode && block.isItem)
          PopupMenuItem(
            value: 'time',
            child: Text(AppLocalizations.of(context).editSetTime),
          ),
        if (isPlace)
          PopupMenuItem(
            value: 'replace',
            child: Text(AppLocalizations.of(context).editChangePlace),
          ),
        PopupMenuItem(
          value: 'delete',
          child: Text(AppLocalizations.of(context).commonDelete),
        ),
      ],
    );
  }
}

const double _indentWidth = 20;

class _ItemRow extends StatelessWidget {
  final int depth;
  final String text;
  final bool autofocus;
  final bool enabled;
  final VoidCallback onFocus;
  final ValueChanged<String> onChanged;
  final VoidCallback onSubmitted;
  final Widget? timeButton;
  final Widget menu;

  const _ItemRow({
    super.key,
    required this.depth,
    required this.text,
    required this.autofocus,
    required this.enabled,
    required this.onFocus,
    required this.onChanged,
    required this.onSubmitted,
    required this.timeButton,
    required this.menu,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(left: depth * _indentWidth, bottom: 4),
      child: Row(
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 8),
            child: Icon(Icons.circle, size: 6),
          ),
          Expanded(
            child: Focus(
              onFocusChange: (focused) {
                if (focused) onFocus();
              },
              child: TextFormField(
                initialValue: text,
                autofocus: autofocus,
                enabled: enabled,
                minLines: 1,
                maxLines: null,
                keyboardType: TextInputType.text,
                textInputAction: TextInputAction.next,
                inputFormatters: [
                  FilteringTextInputFormatter.deny(RegExp(r'[\r\n]')),
                ],
                decoration: InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  hintText: AppLocalizations.of(context).editItem,
                ),
                onChanged: onChanged,
                onFieldSubmitted: (_) => onSubmitted(),
              ),
            ),
          ),
          ?timeButton,
          menu,
        ],
      ),
    );
  }
}

class _PlaceRow extends StatelessWidget {
  final int depth;
  final PlaceCandidate place;
  final bool selected;
  final VoidCallback onTap;
  final Widget? timeButton;
  final Widget menu;

  const _PlaceRow({
    super.key,
    required this.depth,
    required this.place,
    required this.selected,
    required this.onTap,
    required this.timeButton,
    required this.menu,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.only(left: depth * _indentWidth, bottom: 4),
      child: Card(
        margin: EdgeInsets.zero,
        color: selected ? scheme.secondaryContainer : null,
        child: ListTile(
          dense: true,
          leading: const Icon(Icons.place_outlined),
          title: Text(place.name),
          subtitle: Text('${place.noteTitle} · ${place.section}'),
          trailing: timeButton == null
              ? menu
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [timeButton!, menu],
                ),
          onTap: onTap,
        ),
      ),
    );
  }
}

class _RawRow extends StatelessWidget {
  final List<String> lines;
  final bool selected;
  final VoidCallback onTap;
  final Widget menu;

  const _RawRow({
    super.key,
    required this.lines,
    required this.selected,
    required this.onTap,
    required this.menu,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Card(
        margin: EdgeInsets.zero,
        color: selected
            ? theme.colorScheme.secondaryContainer
            : theme.colorScheme.surfaceContainerHighest,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        AppLocalizations.of(context).editKeptAsIs,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        lines.join('\n'),
                        maxLines: 6,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontFamily: 'monospace',
                        ),
                      ),
                    ],
                  ),
                ),
                menu,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 在最新的檔案內容裡定位 [heading] 這個文字區塊，找到才開啟編輯畫面。
///
/// 同名區塊出現多次時解析結果是合併的，無法單獨編輯。行程頁與景點清單頁共用。
Future<void> openSectionEditor({
  required BuildContext context,
  required WidgetRef ref,
  required String filePath,
  required String heading,
  SchemaNoteKind note = SchemaNoteKind.itinerary,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final l10n = AppLocalizations.of(context);
  final navigator = Navigator.of(context, rootNavigator: true);
  void say(String message) => messenger.showMessage(message);
  try {
    final schema = ref.read(activeSchemaProvider);
    if (schema == null) return;
    final storage = await ref.read(vaultStorageProvider.future);
    final content = await storage.readString(filePath);
    if (countSections(content, schema, heading, note: note) > 1) {
      say(l10n.editBlockDuplicated);
      return;
    }
    final section = locateSection(
      content: content,
      schema: schema,
      heading: heading,
      note: note,
    );
    final block = section == null
        ? null
        : resolveSection(content, schema, section);
    if (section == null || block == null) {
      say(sectionNotEditableMessage);
      return;
    }
    await navigator.push<bool>(
      MaterialPageRoute(
        builder: (_) => EditDayScreen.section(
          filePath: filePath,
          title: heading,
          section: section,
          initialBody: sectionBodyOf(block),
        ),
      ),
    );
  } catch (e) {
    recordError(e);
    say(l10n.cantReadWithError(e));
  }
}

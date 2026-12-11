import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/services/itinerary/place_reference.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/day_patcher.dart';
import 'package:vault_trip/services/schema/day_time.dart';
import 'package:vault_trip/services/schema/section_patcher.dart';
import 'package:vault_trip/services/storage/place_editor.dart';
import 'package:vault_trip/widgets/itinerary/place_picker_sheet.dart';
import 'package:vault_trip/widgets/itinerary/time_sheet.dart';

/// 文字區塊無法定位時的說明（標題或內容已被改過）
const sectionNotEditableMessage = '這個區塊無法在此修改：內容已變更。請回行程頁下拉重新整理，或到 Obsidian 修改';

/// 單日無法定位時的說明（內容已被改過）
const dayNotEditableMessage = '這一天無法在此修改：內容已變更。請回行程頁下拉重新整理，或到 Obsidian 修改';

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

  /// 開啟時要選到並捲到的 block（從時間軸點項目進來時用），沒有就不選
  final int? focusIndex;

  /// 開啟時先在這一天的最後新增一個從這個時間（午夜起算的分鐘）開始的項目，
  /// 並讓它取得焦點（從時間軸點空白處進來時用）；只用於單日
  final int? newItemStartMinutes;

  const EditDayScreen({
    super.key,
    required this.filePath,
    required this.title,
    required DayRef this.day,
    required this.initialBody,
    this.focusIndex,
    this.newItemStartMinutes,
  }) : section = null;

  /// 編輯單日以外的文字區塊
  const EditDayScreen.section({
    super.key,
    required this.filePath,
    required this.title,
    required SectionRef this.section,
    required this.initialBody,
  }) : day = null,
       focusIndex = null,
       newItemStartMinutes = null;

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

  /// 開啟時要捲到的項目；捲動靠它的 [_scrollKey]
  int? _scrollToId;
  final GlobalKey _scrollKey = GlobalKey();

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
    _openAtItem();
  }

  /// 從時間軸點項目（[EditDayScreen.focusIndex]）或點空白處新增
  /// （[EditDayScreen.newItemStartMinutes]）進來：選到那個項目、讓它取得焦點並捲到可見
  void _openAtItem() {
    var target = widget.focusIndex;
    final start = widget.newItemStartMinutes;
    final entryTime = ref.read(activeSchemaProvider)?.dayItem.entryTime;
    if (start != null && entryTime != null) {
      final last = _body.lastUnitStart;
      final at = _body.insertedIndex(last);
      _body = _body
          .insertItemAfter(last, '')
          .setTime(at, TimeRange(ClockTime(start)), entryTime: entryTime);
      target = at;
    }
    if (target == null || target < 0 || target >= _body.blocks.length) return;
    final id = _body.blocks[target].id;
    _selectedId = id;
    _focusId = id;
    _scrollToId = id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = _scrollKey.currentContext;
      if (context != null) {
        Scrollable.ensureVisible(
          context,
          alignment: 0.3,
          duration: const Duration(milliseconds: 200),
        );
      }
    });
  }

  @override
  void dispose() {
    _raw.dispose();
    _rawFocus.dispose();
    super.dispose();
  }

  void _showMessage(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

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

  /// 原文模式：在游標處插入 [text]（有選取就取代選取的文字）；沒有游標時接在最後
  void _insertAtCursor(String text) {
    final value = _raw.value;
    final selection = value.selection;
    final start = selection.isValid ? selection.start : value.text.length;
    final end = selection.isValid ? selection.end : value.text.length;
    _raw.value = TextEditingValue(
      text: value.text.replaceRange(start, end, text),
      selection: TextSelection.collapsed(offset: start + text.length),
    );
  }

  Future<void> _pickPlace() async {
    final link = await showPlacePicker(context);
    if (!mounted) return;
    if (link != null) {
      if (_rawMode) {
        _insertAtCursor(link);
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
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text('刪除這個項目與它的 $children 個子項目？'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('刪除'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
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
      // 已經寫入成功；重新載入失敗不算儲存失敗（行程頁可以下拉重整）
      try {
        await notes.updateNotes();
      } catch (e) {
        debugPrint('重新載入筆記失敗: $e');
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on DayNotFoundException {
      if (mounted) _showMessage(dayNotEditableMessage);
    } on SectionNotFoundException {
      if (mounted) _showMessage(sectionNotEditableMessage);
    } on VaultEditConflict {
      if (mounted) _showMessage('檔案剛被修改，請再試一次');
    } catch (e) {
      if (mounted) _showMessage('儲存失敗：$e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _confirmDiscard() async {
    final discard = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('放棄修改？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('繼續編輯'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('放棄'),
          ),
        ],
      ),
    );
    if (discard != true || !mounted) return;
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
              tooltip: _rawMode ? '區塊編輯' : '顯示原文',
              onPressed: _saving ? null : _toggleRaw,
              icon: Icon(_rawMode ? Icons.view_agenda_outlined : Icons.code),
            ),
            IconButton(
              tooltip: '儲存',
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
                        label: const Text('新增項目'),
                      ),
                    TextButton.icon(
                      onPressed: _saving ? null : _pickPlace,
                      icon: const Icon(Icons.place_outlined),
                      label: const Text('引用景點'),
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
                '有 $overlaps 組時間重疊',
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
              label: const Text('依時間排序'),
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
      decoration: const InputDecoration(
        hintText: '這一天的行程（Markdown）',
        border: OutlineInputBorder(),
      ),
    ),
  );

  Widget _buildBlocks() {
    final blocks = _body.blocks;
    if (blocks.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            '這一天還沒有內容。\n按「新增項目」或「引用景點」開始。',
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

    // 日子的項目不多，不用 builder 延遲建立：要捲到的項目一定已經建好、找得到
    final list = ListView(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 16),
      children: [
        for (var i = 0; i < blocks.length; i++)
          blocks[i].id == _scrollToId
              ? KeyedSubtree(key: _scrollKey, child: rowAt(context, i))
              : rowAt(context, i),
      ],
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
        tooltip: '設定時間',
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
      tooltip: overlapping ? '與其他項目的時間重疊' : null,
      label: Text(end == null ? '${time.start}' : '${time.start}–$end'),
      onPressed: onTap,
    );
  }

  Widget _menu(int i, {required bool isPlace}) {
    final block = _body.blocks[i];
    return PopupMenuButton<String>(
      tooltip: '更多',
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
          child: const Text('上移'),
        ),
        PopupMenuItem(
          value: 'down',
          enabled: _body.canMoveDown(i),
          child: const Text('下移'),
        ),
        if (block.isItem) ...[
          PopupMenuItem(
            value: 'indent',
            enabled: _body.canIndent(i),
            child: const Text('縮排'),
          ),
          PopupMenuItem(
            value: 'outdent',
            enabled: _body.canOutdent(i),
            child: const Text('取消縮排'),
          ),
        ],
        if (_dayMode && block.isItem)
          const PopupMenuItem(value: 'time', child: Text('設定時間')),
        if (isPlace) const PopupMenuItem(value: 'replace', child: Text('換景點')),
        const PopupMenuItem(value: 'delete', child: Text('刪除')),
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
                decoration: const InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  hintText: '項目',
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
                        '已原樣保留',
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
  SectionNote note = SectionNote.itinerary,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  void say(String message) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
  try {
    final schema = ref.read(activeSchemaProvider);
    if (schema == null) return;
    final storage = await ref.read(vaultStorageProvider.future);
    final content = await storage.readString(filePath);
    if (countSections(content, schema, heading, note: note) > 1) {
      say('這個區塊在檔案裡出現多次，請到 Obsidian 修改');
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
    say('無法讀取：$e');
  }
}

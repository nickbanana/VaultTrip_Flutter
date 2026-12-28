import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/views/itinerary/day_item_actions.dart';
import 'package:vault_trip/widgets/common/confirm_dialog.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/services/itinerary/expenses.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/day_patcher.dart';
import 'package:vault_trip/services/schema/day_time.dart';
import 'package:vault_trip/services/schema/day_timeline.dart';
import 'package:vault_trip/services/schema/item_draft.dart';
import 'package:vault_trip/services/storage/place_editor.dart';
import 'package:vault_trip/views/itinerary/edit_day_screen.dart';
import 'package:vault_trip/widgets/itinerary/details_input.dart';
import 'package:vault_trip/widgets/itinerary/expense_dialog.dart';
import 'package:vault_trip/widgets/itinerary/place_picker_sheet.dart';
import 'package:vault_trip/widgets/itinerary/time_sheet.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 編輯單日裡的一個項目（儲存成功 pop(true)）：景點、標題、時間（可全日）、說明。
///
/// 不用手動縮排：說明一行一點，行首多打空白就是下一層（存檔時正規化）。
/// 只換掉這一天標題之後的文字；沒改的欄位（連子項目的原本寫法）逐字不變。
/// 整天排序與大量修改仍用 [EditDayScreen]。
class EditItemScreen extends ConsumerStatefulWidget {
  /// 行程筆記的路徑（相對於旅途資料夾）
  final String filePath;

  /// 單日標題，例如 `### 📆 2025/10/18（六）`
  final String title;
  final DayRef day;

  /// 這一天標題之後的內容（原文）
  final String initialBody;

  /// 要編輯的項目在內容裡的 block 位置；與 [newItemStartMinutes] 二選一
  final int? index;

  /// 新增項目：時間預填成這個開始時間（午夜起算的分鐘）；與 [index] 二選一
  final int? newItemStartMinutes;

  /// 按「新增待辦」時呼叫，帶目前畫面上的內容；沒有就不顯示按鈕
  final Future<void> Function(BuildContext context, ItemDraft draft)? onAddTodo;

  const EditItemScreen({
    super.key,
    required this.filePath,
    required this.title,
    required this.day,
    required this.initialBody,
    this.index,
    this.newItemStartMinutes,
    this.onAddTodo,
  }) : assert((index == null) != (newItemStartMinutes == null));

  @override
  ConsumerState<EditItemScreen> createState() => _EditItemScreenState();
}

class _EditItemScreenState extends ConsumerState<EditItemScreen> {
  late DayBody _body;
  late int _index;
  late ItemDraft _original;
  late final TextEditingController _titleCtl;
  late final TextEditingController _detailsCtl;
  String? _place;
  TimeRange? _time;
  bool _saving = false;
  bool _discarded = false;

  bool get _isNew => widget.index == null;

  @override
  void initState() {
    super.initState();
    final parsed = DayBody.parse(widget.initialBody);
    if (_isNew) {
      final last = parsed.lastUnitStart;
      _index = parsed.insertedIndex(last);
      _body = parsed.insertItemAfter(last, '');
      _original = ItemDraft(
        time: TimeRange(
          ClockTime(widget.newItemStartMinutes!.clamp(0, 24 * 60 - 1).toInt()),
        ),
      );
    } else {
      _body = parsed;
      _index = widget.index!;
      _original = draftFromItem(parsed, _index);
    }
    _place = _original.place;
    _time = _original.time;
    _titleCtl = TextEditingController(text: _original.title)
      ..addListener(_changed);
    _detailsCtl = TextEditingController(text: _original.details)
      ..addListener(_changed);
  }

  @override
  void dispose() {
    _titleCtl.dispose();
    _detailsCtl.dispose();
    super.dispose();
  }

  void _changed() => setState(() {});

  ItemDraft get _draft => ItemDraft(
    place: _place,
    title: _titleCtl.text,
    time: _time,
    details: _detailsCtl.text,
  );

  bool get _dirty => _draft != _original;
  bool get _canSave => !_saving && !_draft.isEmpty && (_isNew || _dirty);

  Future<void> _pickPlace() async {
    final link = await showPlacePicker(context);
    if (!mounted || link == null) return;
    setState(() => _place = link.substring(2, link.length - 2));
  }

  Future<void> _pickTime() async {
    final result = await showTimeSheet(
      context,
      initial: _time,
      suggestedStart: _body.suggestedStart(_index),
    );
    if (!mounted || result == null) return;
    setState(() => _time = result.time);
  }

  void _toggleAllDay(bool allDay) => setState(
    () => _time = allDay ? null : TimeRange(_body.suggestedStart(_index)),
  );

  void _applyToDetails(TextEditingValue Function(TextEditingValue) change) {
    _detailsCtl.value = change(_detailsCtl.value);
  }

  /// 在說明框游標處引用景點：插入 `[[景點]]`
  Future<void> _insertPlaceInDetails() async {
    final link = await showPlacePicker(context);
    if (!mounted || link == null) return;
    _detailsCtl.value = insertAtSelection(_detailsCtl.value, link);
  }

  /// 記一筆花費：問金額與品項，加在說明最後一行（`花費：金額 品項`）
  Future<void> _addExpense() async {
    final expenses =
        ref.read(activeSchemaProvider)?.dayItem.expenses ??
        ExpenseSchema.defaults;
    final entered = await showExpenseDialog(context, expenses);
    if (!mounted || entered == null) return;
    final line = expenseLineText(
      expenses,
      entered.amount,
      entered.label,
      category: entered.category,
    );
    final current = _detailsCtl.text.trimRight();
    final text = current.isEmpty ? line : '$current\n$line';
    _detailsCtl.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  Future<void> _write(String body) async {
    final schema = ref.read(activeSchemaProvider);
    if (schema == null) return;
    // 儲存途中可能按返回離開，之後就不能再用 ref
    final notes = ref.read(parsedNotesProvider.notifier);
    final storage = await ref.read(vaultStorageProvider.future);
    await editDayBody(
      storage: storage,
      path: widget.filePath,
      schema: schema,
      ref: widget.day,
      body: body,
    );
    await notes.updateAfterWrite();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await action();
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

  Future<void> _save() => _run(() async {
    final entryTime =
        ref.read(activeSchemaProvider)?.dayItem.entryTime ??
        EntryTimeSchema.defaults;
    final edited = applyItemDraft(
      _body,
      _index,
      _draft,
      original: _isNew ? null : _original,
      entryTime: entryTime,
    );
    await _write(edited.toText());
  });

  Future<void> _delete() async {
    final children = _body.childCount(_index);
    final confirmed = await confirmDialog(
      context,
      title: children > 0
          ? AppLocalizations.of(context).itemDeleteWithChildren(children)
          : AppLocalizations.of(context).itemDeleteTitle,
      confirmLabel: AppLocalizations.of(context).commonDelete,
      confirmKey: const Key('item-edit-delete-confirm'),
    );
    if (!confirmed || !mounted) return;
    await _run(() => _write(_body.deleteUnit(_index).toText()));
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
    final theme = Theme.of(context);
    final place = _place;
    final time = _time;
    final dirty = _isNew ? !_draft.isEmpty : _dirty;
    return PopScope(
      canPop: !dirty || _saving || _discarded,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmDiscard();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            _isNew
                ? AppLocalizations.of(context).itemAdd
                : AppLocalizations.of(context).itemEdit,
          ),
          actions: [
            IconButton(
              tooltip: AppLocalizations.of(context).commonSave,
              onPressed: _canSave ? _save : null,
              icon: _saving
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              widget.title.replaceFirst(RegExp(r'^#+\s*'), ''),
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            Card(
              margin: EdgeInsets.zero,
              child: ListTile(
                key: const Key('item-edit-place'),
                leading: const Icon(Icons.place_outlined),
                title: place == null
                    ? Text(
                        AppLocalizations.of(context).itemChoosePlace,
                        style: TextStyle(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      )
                    : Text(
                        plainEventTitle('[[$place]]'),
                        style: TextStyle(
                          color: theme.colorScheme.primary,
                          decoration: TextDecoration.underline,
                          decorationColor: theme.colorScheme.primary,
                        ),
                      ),
                trailing: place == null
                    ? const Icon(Icons.chevron_right)
                    : IconButton(
                        key: const Key('item-edit-place-clear'),
                        tooltip: AppLocalizations.of(context).itemClearPlace,
                        icon: const Icon(Icons.close),
                        onPressed: () => setState(() => _place = null),
                      ),
                onTap: _pickPlace,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('item-edit-title'),
              controller: _titleCtl,
              decoration: InputDecoration(
                labelText: place == null
                    ? AppLocalizations.of(context).itemTitle
                    : AppLocalizations.of(context).itemTitleOptional,
                border: const OutlineInputBorder(),
              ),
              textInputAction: TextInputAction.next,
              inputFormatters: [
                FilteringTextInputFormatter.deny(RegExp(r'[\r\n]')),
              ],
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              key: const Key('item-edit-all-day'),
              contentPadding: EdgeInsets.zero,
              title: Text(AppLocalizations.of(context).itemAllDay),
              subtitle: Text(AppLocalizations.of(context).itemNoTime),
              value: time == null,
              onChanged: _toggleAllDay,
            ),
            if (time != null)
              ListTile(
                key: const Key('item-edit-time'),
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.schedule),
                title: Text(formatTimeRange(time, separator: '–')),
                subtitle: time.end == null
                    ? Text(AppLocalizations.of(context).itemNoEndTime)
                    : null,
                trailing: const Icon(Icons.chevron_right),
                onTap: _pickTime,
              ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('item-edit-details'),
              controller: _detailsCtl,
              minLines: 5,
              maxLines: null,
              keyboardType: TextInputType.multiline,
              inputFormatters: const [KeepIndentFormatter()],
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).itemNotes,
                helperText: AppLocalizations.of(context).itemNotesHelp,
                alignLabelWithHint: true,
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 4),
            Wrap(
              children: [
                TextButton.icon(
                  key: const Key('item-edit-indent'),
                  onPressed: () => _applyToDetails(indentSelectedLines),
                  icon: const Icon(Icons.format_indent_increase),
                  label: Text(AppLocalizations.of(context).editIndent),
                ),
                TextButton.icon(
                  key: const Key('item-edit-outdent'),
                  onPressed: () => _applyToDetails(outdentSelectedLines),
                  icon: const Icon(Icons.format_indent_decrease),
                  label: Text(AppLocalizations.of(context).editOutdent),
                ),
                TextButton.icon(
                  key: const Key('item-edit-details-place'),
                  onPressed: _insertPlaceInDetails,
                  icon: const Icon(Icons.place_outlined),
                  label: Text(AppLocalizations.of(context).editCitePlace),
                ),
                TextButton.icon(
                  key: const Key('item-edit-add-expense'),
                  onPressed: _addExpense,
                  icon: const Icon(Icons.payments_outlined),
                  label: Text(AppLocalizations.of(context).itemAddExpense),
                ),
              ],
            ),
            if (widget.onAddTodo != null && !_draft.isEmpty) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                key: const Key('item-edit-add-todo'),
                onPressed: _saving
                    ? null
                    : () => widget.onAddTodo!(context, _draft),
                icon: const Icon(Icons.checklist),
                label: Text(AppLocalizations.of(context).todoAdd),
              ),
            ],
            if (!_isNew) ...[
              const SizedBox(height: 16),
              OutlinedButton.icon(
                key: const Key('item-edit-delete'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: theme.colorScheme.error,
                ),
                onPressed: _saving ? null : _delete,
                icon: const Icon(Icons.delete_outline),
                label: Text(AppLocalizations.of(context).itemDelete),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

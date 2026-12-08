import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/widgets/itinerary/place_picker_sheet.dart';
import 'package:vault_trip/widgets/itinerary/time_sheet.dart';

/// 開啟單日項目的編輯面板：改內容、時間（含全日）、引用景點、刪除。
///
/// 完成回傳改過的 [DayBody]（整天的內容，只動 [index] 這個項目）；
/// 取消、或結果與 [original] 相同（沒有任何修改）回傳 null。
/// [index] 必須是 [body] 裡的項目（不是原文 block）。
/// [original] 預設就是 [body]；新增項目時 [body] 已經含有新項目，要傳入新增之前的內容，
/// 這樣直接按完成也會寫入。
Future<DayBody?> showItemEditSheet(
  BuildContext context, {
  required DayBody body,
  required int index,
  required EntryTimeSchema entryTime,
  DayBody? original,
}) {
  return showModalBottomSheet<DayBody>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => ItemEditSheet(
      body: body,
      index: index,
      entryTime: entryTime,
      original: original ?? body,
    ),
  );
}

class ItemEditSheet extends StatefulWidget {
  final DayBody body;
  final int index;
  final EntryTimeSchema entryTime;

  /// 沒有修改時的內容：完成時結果和它相同就回傳 null
  final DayBody original;

  const ItemEditSheet({
    super.key,
    required this.body,
    required this.index,
    required this.entryTime,
    required this.original,
  });

  @override
  State<ItemEditSheet> createState() => _ItemEditSheetState();
}

class _ItemEditSheetState extends State<ItemEditSheet> {
  late DayBody _body = widget.body;
  late final TextEditingController _text = TextEditingController(
    text: widget.body.blocks[widget.index].body,
  );

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  DayBodyBlock get _block => _body.blocks[widget.index];

  Future<void> _editTime() async {
    final result = await showTimeSheet(
      context,
      initial: _block.time,
      suggestedStart: _body.suggestedStart(widget.index),
    );
    if (!mounted || result == null) return;
    setState(
      () => _body = _body.setTime(
        widget.index,
        result.time,
        entryTime: widget.entryTime,
      ),
    );
  }

  /// 整行只有一個景點連結時換成新的；否則接在內容後面
  Future<void> _pickPlace() async {
    final link = await showPlacePicker(context);
    if (!mounted || link == null) return;
    final current = _block.body.trim();
    final text = current.isEmpty || _block.wholeWikilink != null
        ? link
        : '$current $link';
    _text.text = text;
    setState(() => _body = _body.setItemBody(widget.index, text));
  }

  Future<void> _delete() async {
    final children = _body.childCount(widget.index);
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
    Navigator.pop(context, _body.deleteUnit(widget.index));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final time = _block.time;
    final children = _body.childCount(widget.index);
    return SingleChildScrollView(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const Key('item-body'),
              controller: _text,
              autofocus: false,
              minLines: 1,
              maxLines: 3,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(
                labelText: '內容',
                border: OutlineInputBorder(),
              ),
              onChanged: (text) =>
                  setState(() => _body = _body.setItemBody(widget.index, text)),
            ),
            const SizedBox(height: 8),
            ListTile(
              key: const Key('item-time'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.schedule),
              title: const Text('時間'),
              trailing: Text(
                time == null
                    ? '全日'
                    : (time.end == null
                          ? '${time.start}'
                          : '${time.start}–${time.end}'),
                style: theme.textTheme.titleMedium,
              ),
              onTap: _editTime,
            ),
            ListTile(
              key: const Key('item-place'),
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.place_outlined),
              title: const Text('引用景點'),
              onTap: _pickPlace,
            ),
            if (children > 0)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  '含 $children 個子項目（在這裡不會改動）',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            Row(
              children: [
                TextButton.icon(
                  key: const Key('item-delete'),
                  onPressed: _delete,
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('刪除'),
                  style: TextButton.styleFrom(
                    foregroundColor: theme.colorScheme.error,
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('取消'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  key: const Key('item-save'),
                  onPressed: () => Navigator.pop(
                    context,
                    _body.toText() == widget.original.toText() ? null : _body,
                  ),
                  child: const Text('完成'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

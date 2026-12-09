import 'package:material_ui/material_ui.dart';

/// 待辦編輯面板的結果：存檔（內容與日期）或刪除
class TodoEditResult {
  final bool delete;
  final String text;
  final DateTime? start;
  final DateTime? due;

  const TodoEditResult.save({
    required this.text,
    required this.start,
    required this.due,
  }) : delete = false;

  const TodoEditResult.delete()
    : delete = true,
      text = '',
      start = null,
      due = null;
}

String _ymd(DateTime d) =>
    '${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';

/// 開待辦編輯面板：內容、開始日、截止日（日期都可清除）。
/// [existing] 為 false 是新增（沒有刪除鈕）；[childCount] > 0 時刪除前先確認。
/// 取消回傳 null。
Future<TodoEditResult?> showTodoEditSheet(
  BuildContext context, {
  String text = '',
  DateTime? start,
  DateTime? due,
  bool existing = true,
  int childCount = 0,
  DateTime? initialDate,
}) => showModalBottomSheet<TodoEditResult>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => _TodoEditSheet(
    text: text,
    start: start,
    due: due,
    existing: existing,
    childCount: childCount,
    initialDate: initialDate,
  ),
);

class _TodoEditSheet extends StatefulWidget {
  final String text;
  final DateTime? start;
  final DateTime? due;
  final bool existing;
  final int childCount;
  final DateTime? initialDate;

  const _TodoEditSheet({
    required this.text,
    required this.start,
    required this.due,
    required this.existing,
    required this.childCount,
    required this.initialDate,
  });

  @override
  State<_TodoEditSheet> createState() => _TodoEditSheetState();
}

class _TodoEditSheetState extends State<_TodoEditSheet> {
  late final TextEditingController _text = TextEditingController(
    text: widget.text,
  );
  late DateTime? _start = widget.start;
  late DateTime? _due = widget.due;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<DateTime?> _pick(DateTime? current) => showDatePicker(
    context: context,
    initialDate: current ?? widget.initialDate ?? DateTime.now(),
    firstDate: DateTime(2000),
    lastDate: DateTime(2100),
  );

  bool get _reversed =>
      _start != null && _due != null && _start!.isAfter(_due!);

  Future<void> _confirmDelete() async {
    if (widget.childCount > 0) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          content: Text('刪除這個待辦與它的 ${widget.childCount} 個子項目？'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('刪除'),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    if (mounted) Navigator.pop(context, const TodoEditResult.delete());
  }

  Widget _dateRow({
    required String label,
    required Key key,
    required Key clearKey,
    required DateTime? value,
    required ValueChanged<DateTime?> onChanged,
  }) => Row(
    children: [
      Expanded(
        child: OutlinedButton.icon(
          key: key,
          icon: const Icon(Icons.event, size: 18),
          label: Text(value == null ? '$label：沒有' : '$label：${_ymd(value)}'),
          style: OutlinedButton.styleFrom(alignment: Alignment.centerLeft),
          onPressed: () async {
            final picked = await _pick(value);
            if (picked != null) onChanged(picked);
          },
        ),
      ),
      if (value != null)
        IconButton(
          key: clearKey,
          tooltip: '清除$label',
          icon: const Icon(Icons.close),
          onPressed: () => onChanged(null),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        16 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const Key('todo-text'),
              controller: _text,
              autofocus: !widget.existing,
              decoration: const InputDecoration(labelText: '待辦內容'),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            _dateRow(
              label: '開始日',
              key: const Key('todo-start'),
              clearKey: const Key('todo-start-clear'),
              value: _start,
              onChanged: (d) => setState(() => _start = d),
            ),
            const SizedBox(height: 8),
            _dateRow(
              label: '截止日',
              key: const Key('todo-due'),
              clearKey: const Key('todo-due-clear'),
              value: _due,
              onChanged: (d) => setState(() => _due = d),
            ),
            if (_reversed)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '開始日晚於截止日',
                  key: const Key('todo-date-error'),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            const SizedBox(height: 16),
            Row(
              children: [
                if (widget.existing)
                  TextButton.icon(
                    key: const Key('todo-delete'),
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('刪除'),
                    onPressed: _confirmDelete,
                  ),
                const Spacer(),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('取消'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  key: const Key('todo-save'),
                  onPressed: _reversed || _text.text.trim().isEmpty
                      ? null
                      : () => Navigator.pop(
                          context,
                          TodoEditResult.save(
                            text: _text.text.trim(),
                            start: _start,
                            due: _due,
                          ),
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

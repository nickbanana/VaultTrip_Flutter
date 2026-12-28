import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/utils/date_format.dart';
import 'package:vault_trip/widgets/common/confirm_dialog.dart';
import 'package:vault_trip/services/reminders/reminder_time.dart';
import 'package:vault_trip/services/schema/reminder_zones.dart';
import 'package:vault_trip/services/schema/todo_list.dart';
import 'package:vault_trip/widgets/itinerary/todo_section.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 待辦編輯面板的結果：存檔（內容與日期）或刪除
class TodoEditResult {
  final bool delete;
  final String text;
  final DateTime? start;
  final DateTime? due;
  final DateTime? reminder;
  final String? reminderZone;

  const TodoEditResult.save({
    required this.text,
    required this.start,
    required this.due,
    this.reminder,
    this.reminderZone,
  }) : delete = false;

  const TodoEditResult.delete()
    : delete = true,
      text = '',
      start = null,
      due = null,
      reminder = null,
      reminderZone = null;
}

/// 開待辦編輯面板：內容、開始日、截止日（日期都可清除）。
/// [existing] 為 false 是新增（沒有刪除鈕）；[childCount] > 0 時刪除前先確認。
/// 取消回傳 null。
Future<TodoEditResult?> showTodoEditSheet(
  BuildContext context, {
  String text = '',
  DateTime? start,
  DateTime? due,
  DateTime? reminder,
  String? reminderZone,
  bool existing = true,
  int childCount = 0,
  DateTime? initialDate,
  PhoneAlarmCallback? onPhoneAlarm,
}) => showModalBottomSheet<TodoEditResult>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => _TodoEditSheet(
    text: text,
    start: start,
    due: due,
    reminder: reminder,
    reminderZone: reminderZone,
    existing: existing,
    childCount: childCount,
    initialDate: initialDate,
    onPhoneAlarm: onPhoneAlarm,
  ),
);

/// 把提醒加到手機內建鬧鐘。[at]、[zone] 是提醒的時間與時區，[label] 是待辦內容。
/// 回傳要顯示給使用者的一句話
typedef PhoneAlarmCallback =
    Future<String> Function(DateTime at, String? zone, String label);

class _TodoEditSheet extends StatefulWidget {
  final String text;
  final DateTime? start;
  final DateTime? due;
  final DateTime? reminder;
  final String? reminderZone;
  final bool existing;
  final int childCount;
  final DateTime? initialDate;
  final PhoneAlarmCallback? onPhoneAlarm;

  const _TodoEditSheet({
    required this.text,
    required this.start,
    required this.due,
    required this.reminder,
    required this.reminderZone,
    required this.existing,
    required this.childCount,
    required this.initialDate,
    this.onPhoneAlarm,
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
  late DateTime? _reminder = widget.reminder;
  late String? _reminderZone = widget.reminderZone;

  /// 「加到手機鬧鐘」的結果；顯示在按鈕旁（SnackBar 會被 bottom sheet 蓋住）
  String? _alarmMessage;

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

  /// 先選日期再選時間；時間取消就放棄這次的選擇
  Future<void> _pickReminder() async {
    final current = _reminder;
    final day = await _pick(current);
    if (day == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: current != null
          ? TimeOfDay(hour: current.hour, minute: current.minute)
          : const TimeOfDay(hour: defaultReminderHour, minute: 0),
    );
    if (time == null || !mounted) return;
    setState(() {
      _alarmMessage = null;
      _reminder = DateTime(
        day.year,
        day.month,
        day.day,
        time.hour,
        time.minute,
      );
    });
  }

  void _setZone(String? zone) => setState(() {
    _alarmMessage = null; // 加過的鬧鐘是照舊時區算的
    _reminderZone = zone;
  });

  Widget _reminderRow() {
    final value = _reminder;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _reminderButtons(value),
        if (value != null && widget.onPhoneAlarm != null)
          _phoneAlarmButton(value),
        if (value != null)
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                key: const Key('todo-reminder-zone-local'),
                label: Text(AppLocalizations.of(context).todoPhoneZone),
                selected: _reminderZone == null,
                onSelected: (_) => _setZone(null),
              ),
              for (final z in reminderZones)
                ChoiceChip(
                  key: Key('todo-reminder-zone-${z.label}'),
                  label: Text(z.label),
                  selected: _reminderZone == z.id,
                  onSelected: (_) => _setZone(z.id),
                ),
            ],
          ),
      ],
    );
  }

  /// 「加到手機鬧鐘」：內建鬧鐘只有時和分，所以只有 24 小時內的提醒能按
  Widget _phoneAlarmButton(DateTime value) {
    final inRange =
        phoneAlarmTime(value, _reminderZone, DateTime.now()) != null;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          TextButton.icon(
            key: const Key('todo-reminder-alarm'),
            icon: const Icon(Icons.alarm_add_outlined, size: 18),
            label: Text(AppLocalizations.of(context).todoAddPhoneAlarm),
            onPressed: inRange
                ? () async {
                    final message = await widget.onPhoneAlarm!(
                      value,
                      _reminderZone,
                      _text.text.trim(),
                    );
                    // 不用 SnackBar：它會被這個 bottom sheet 蓋住，看不到
                    if (mounted) setState(() => _alarmMessage = message);
                  }
                : null,
          ),
          if (!inRange)
            Expanded(
              child: Text(
                AppLocalizations.of(context).alarmWithin24h,
                key: Key('todo-reminder-alarm-hint'),
              ),
            )
          else if (_alarmMessage != null)
            Expanded(
              child: Text(
                _alarmMessage!,
                key: const Key('todo-reminder-alarm-result'),
              ),
            ),
        ],
      ),
    );
  }

  Widget _reminderButtons(DateTime? value) {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            key: const Key('todo-reminder'),
            icon: const Icon(Icons.notifications_outlined, size: 18),
            label: Text(
              value == null
                  ? AppLocalizations.of(context).todoReminderNone
                  : AppLocalizations.of(
                      context,
                    ).todoReminderAt(reminderText(value, zone: _reminderZone)),
            ),
            style: OutlinedButton.styleFrom(alignment: Alignment.centerLeft),
            onPressed: _pickReminder,
          ),
        ),
        if (value != null)
          IconButton(
            key: const Key('todo-reminder-clear'),
            tooltip: AppLocalizations.of(context).todoClearReminder,
            icon: const Icon(Icons.close),
            onPressed: () => setState(() {
              _reminder = null;
              _reminderZone = null;
            }),
          ),
      ],
    );
  }

  bool get _reversed =>
      _start != null && _due != null && _start!.isAfter(_due!);

  Future<void> _confirmDelete() async {
    if (widget.childCount > 0) {
      final ok = await confirmDialog(
        context,
        message: AppLocalizations.of(
          context,
        ).todoDeleteWithChildren(widget.childCount),
        confirmLabel: AppLocalizations.of(context).commonDelete,
      );
      if (!ok) return;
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
          label: Text(
            AppLocalizations.of(context).labelValue(
              label,
              value == null
                  ? AppLocalizations.of(context).commonNone
                  : formatDate(value),
            ),
          ),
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
          tooltip: AppLocalizations.of(context).clearNamed(label),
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
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).todoContent,
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            _dateRow(
              label: AppLocalizations.of(context).todoStartDate,
              key: const Key('todo-start'),
              clearKey: const Key('todo-start-clear'),
              value: _start,
              onChanged: (d) => setState(() => _start = d),
            ),
            const SizedBox(height: 8),
            _dateRow(
              label: AppLocalizations.of(context).todoDueDate,
              key: const Key('todo-due'),
              clearKey: const Key('todo-due-clear'),
              value: _due,
              onChanged: (d) => setState(() => _due = d),
            ),
            const SizedBox(height: 8),
            _reminderRow(),
            if (_reversed)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  AppLocalizations.of(context).todoStartAfterDue,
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
                    label: Text(AppLocalizations.of(context).commonDelete),
                    onPressed: _confirmDelete,
                  ),
                const Spacer(),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(AppLocalizations.of(context).commonCancel),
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
                            reminder: _reminder,
                            reminderZone: _reminder == null
                                ? null
                                : _reminderZone,
                          ),
                        ),
                  child: Text(AppLocalizations.of(context).commonDone),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

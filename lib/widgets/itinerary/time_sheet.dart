import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/services/schema/day_time.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 時間設定的結果；[time] 為 null 表示全日（項目沒有時間）
class TimeSheetResult {
  final TimeRange? time;
  const TimeSheetResult(this.time);
}

/// 開啟項目的時間設定。完成回傳 [TimeSheetResult]，取消（關閉）回傳 null。
///
/// 「全日」打開就忽略開始與結束（項目不帶時間）；關掉才要設定開始，結束可以不設。
/// [initial] 為 null 表示目前沒有時間（全日）；剛關掉全日時開始時間用 [suggestedStart]。
Future<TimeSheetResult?> showTimeSheet(
  BuildContext context, {
  TimeRange? initial,
  required ClockTime suggestedStart,
}) {
  return showModalBottomSheet<TimeSheetResult>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) =>
        _TimeSheet(initial: initial, suggestedStart: suggestedStart),
  );
}

class _TimeSheet extends StatefulWidget {
  final TimeRange? initial;
  final ClockTime suggestedStart;

  const _TimeSheet({required this.initial, required this.suggestedStart});

  @override
  State<_TimeSheet> createState() => _TimeSheetState();
}

class _TimeSheetState extends State<_TimeSheet> {
  late bool _allDay = widget.initial == null;
  late ClockTime _start = widget.initial?.start ?? widget.suggestedStart;
  late ClockTime? _end = widget.initial?.end;

  /// showTimePicker 選不出 24:00，已經是 24:00 的當作 23:59 開啟
  TimeOfDay _toTimeOfDay(ClockTime time) => time.minutes >= 24 * 60
      ? const TimeOfDay(hour: 23, minute: 59)
      : TimeOfDay(hour: time.hour, minute: time.minute);

  Future<ClockTime?> _pick(ClockTime initial) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _toTimeOfDay(initial),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    return picked == null ? null : ClockTime.hm(picked.hour, picked.minute);
  }

  Future<void> _pickStart() async {
    final picked = await _pick(_start);
    if (picked != null && mounted) setState(() => _start = picked);
  }

  Future<void> _pickEnd() async {
    final fallback = ClockTime(
      (_start.minutes + 60).clamp(0, 23 * 60 + 59).toInt(),
    );
    final picked = await _pick(_end ?? fallback);
    if (picked != null && mounted) setState(() => _end = picked);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final end = _end;
    final crosses = !_allDay && end != null && end < _start;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SwitchListTile(
              key: const Key('time-all-day'),
              title: Text(AppLocalizations.of(context).itemAllDay),
              subtitle: Text(AppLocalizations.of(context).itemNoTime),
              value: _allDay,
              onChanged: (value) => setState(() => _allDay = value),
            ),
            if (!_allDay) ...[
              ListTile(
                key: const Key('time-start'),
                leading: const Icon(Icons.schedule),
                title: Text(AppLocalizations.of(context).timeStart),
                trailing: Text(
                  _start.format(),
                  style: theme.textTheme.titleMedium,
                ),
                onTap: _pickStart,
              ),
              ListTile(
                key: const Key('time-end'),
                leading: const Icon(Icons.schedule_outlined),
                title: Text(AppLocalizations.of(context).timeEnd),
                trailing: end == null
                    ? Text(
                        AppLocalizations.of(context).timeNotSet,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      )
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            end.format(),
                            style: theme.textTheme.titleMedium,
                          ),
                          IconButton(
                            key: const Key('time-end-clear'),
                            tooltip: AppLocalizations.of(context).timeClearEnd,
                            icon: const Icon(Icons.close),
                            onPressed: () => setState(() => _end = null),
                          ),
                        ],
                      ),
                onTap: _pickEnd,
              ),
              if (crosses)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Text(
                    AppLocalizations.of(context).timeEndNextDay,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(AppLocalizations.of(context).commonCancel),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    key: const Key('time-done'),
                    onPressed: () => Navigator.pop(
                      context,
                      TimeSheetResult(_allDay ? null : TimeRange(_start, _end)),
                    ),
                    child: Text(AppLocalizations.of(context).commonDone),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

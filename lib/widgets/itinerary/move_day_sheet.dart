import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/services/itinerary/reschedule.dart';
import 'package:vault_trip/services/schema/day_time.dart';
import 'package:vault_trip/widgets/itinerary/day_picker_list.dart';
import 'package:vault_trip/widgets/itinerary/itinerary_calendar.dart';
import 'package:vault_trip/l10n/app_localizations.dart';
import 'package:vault_trip/utils/date_format.dart';

/// 選移到哪一天與要不要保留時間；取消回傳 null。
Future<({CalendarDay day, bool keepTime})?> showMoveDaySheet(
  BuildContext context, {
  required UnitSummary summary,
  required DateTime? date,
  required bool Function(CalendarDay) isCurrent,
}) => showModalBottomSheet<({CalendarDay day, bool keepTime})>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) =>
      _MoveDaySheet(summary: summary, date: date, isCurrent: isCurrent),
);

class _MoveDaySheet extends StatefulWidget {
  final UnitSummary summary;
  final DateTime? date;
  final bool Function(CalendarDay) isCurrent;

  const _MoveDaySheet({
    required this.summary,
    required this.date,
    required this.isCurrent,
  });

  @override
  State<_MoveDaySheet> createState() => _MoveDaySheetState();
}

class _MoveDaySheetState extends State<_MoveDaySheet> {
  CalendarDay? _day;
  bool _keepTime = true;
  bool _submitted = false;

  String? _originText() {
    final l10n = AppLocalizations.of(context);
    final d = widget.date;
    final t = widget.summary.time;
    final date = d == null ? null : shortDateWithWeekday(l10n, d);
    final time = t == null ? null : formatTimeRange(t);
    final origin = date != null && time != null
        ? l10n.dateThenTime(date, time)
        : date ?? time;
    return origin == null ? null : l10n.originalLabel(origin);
  }

  void _confirm() {
    final picked = _day;
    if (_submitted || picked == null) return;
    setState(() => _submitted = true);
    Navigator.of(
      context,
    ).pop((day: picked, keepTime: widget.summary.time == null || _keepTime));
  }

  @override
  Widget build(BuildContext context) {
    final summary = widget.summary;
    final theme = Theme.of(context);
    final picked = _day;
    final hasTime = summary.time != null;
    final keep = hasTime && _keepTime;
    final carried = [
      if (summary.detailCount > 0)
        AppLocalizations.of(context).summaryDetailLines(summary.detailCount),
      if (summary.expenseCount > 0)
        AppLocalizations.of(context).summaryExpenseCount(summary.expenseCount),
      if (summary.departure != null && (!hasTime || keep))
        AppLocalizations.of(context).leaveReminder,
    ];
    final deleteDeparture = summary.departure != null && hasTime && !keep;
    final origin = _originText();

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.8,
      child: Column(
        children: [
          ListTile(
            title: Text(
              AppLocalizations.of(context).moveDayTitle(summary.title),
            ),
            subtitle: origin == null ? null : Text(origin),
          ),
          Expanded(
            child: ListView(
              children: [
                DayPickerList(
                  selected: picked,
                  onChanged: (v) => setState(() => _day = v),
                  exclude: widget.isCurrent,
                  keyPrefix: 'move',
                ),
                if (hasTime)
                  CheckboxListTile(
                    key: const Key('move-keep-time'),
                    dense: true,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: _keepTime,
                    title: Text(
                      AppLocalizations.of(
                        context,
                      ).moveDayKeepTime(formatTimeRange(summary.time!)),
                    ),
                    onChanged: (v) => setState(() => _keepTime = v ?? true),
                  ),
                if (carried.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                    child: Text(
                      AppLocalizations.of(context).moveCarried(
                        carried.join(
                          AppLocalizations.of(context).listSeparator,
                        ),
                      ),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                if (deleteDeparture)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
                    child: Text(
                      AppLocalizations.of(context).moveDayLeaveDeleted,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  key: const Key('move-confirm'),
                  onPressed: picked == null || _submitted ? null : _confirm,
                  child: Text(
                    picked == null
                        ? AppLocalizations.of(context).moveToOtherDay
                        : AppLocalizations.of(context).moveToDate(
                            '${picked.date.month}/${picked.date.day}',
                          ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

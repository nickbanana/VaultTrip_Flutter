import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/services/itinerary/reschedule.dart';
import 'package:vault_trip/services/schema/day_time.dart';
import 'package:vault_trip/l10n/app_localizations.dart';
import 'package:vault_trip/utils/date_format.dart';

/// 面板上別天的一項
typedef PickOneRow = ({DateTime date, String noteTitle, UnitSummary summary});

/// `3/14（日）`
String _dayLabel(BuildContext context, DateTime d) =>
    shortDateWithWeekday(AppLocalizations.of(context), d);

String _withTime(String label, TimeRange? time) =>
    time == null ? label : '$label ${formatTimeRange(time)}';

/// 「就選這天」面板：選要從哪幾天拿掉；取消回傳 null。回傳的是 [rows] 的位置。
/// 有花費的預設不勾。
Future<Set<int>?> showPickOneSheet(
  BuildContext context, {
  required UnitSummary keep,
  required DateTime? date,
  required List<PickOneRow> rows,
}) => showModalBottomSheet<Set<int>>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => _PickOneSheet(keep: keep, date: date, rows: rows),
);

class _PickOneSheet extends StatefulWidget {
  final UnitSummary keep;
  final DateTime? date;
  final List<PickOneRow> rows;

  const _PickOneSheet({
    required this.keep,
    required this.date,
    required this.rows,
  });

  @override
  State<_PickOneSheet> createState() => _PickOneSheetState();
}

class _PickOneSheetState extends State<_PickOneSheet> {
  late final Set<int> _picked = {
    for (final (i, row) in widget.rows.indexed)
      if (row.summary.expenseCount == 0) i,
  };
  bool _submitted = false;

  void _confirm() {
    if (_submitted) return;
    setState(() => _submitted = true);
    Navigator.of(context).pop(_picked);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final date = widget.date;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          title: Text(
            AppLocalizations.of(context).pickOneTitle(widget.keep.title),
          ),
          subtitle: Text(
            AppLocalizations.of(context).pickOneKeep(
              _withTime(
                date == null
                    ? AppLocalizations.of(context).thisDay
                    : _dayLabel(context, date),
                widget.keep.time,
              ),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: Text(AppLocalizations.of(context).pickOneRemoveFrom),
        ),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final (i, row) in widget.rows.indexed)
                CheckboxListTile(
                  key: Key('pick-one-$i'),
                  controlAffinity: ListTileControlAffinity.leading,
                  value: _picked.contains(i),
                  onChanged: (v) =>
                      setState(() => v! ? _picked.add(i) : _picked.remove(i)),
                  title: Text(
                    _withTime(_dayLabel(context, row.date), row.summary.time),
                  ),
                  subtitle: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: [
                            row.summary.title,
                            row.noteTitle,
                            if (row.summary.detailCount > 0)
                              AppLocalizations.of(
                                context,
                              ).summaryDetailLines(row.summary.detailCount),
                          ].join('・'),
                        ),
                        for (final warning in [
                          if (row.summary.expenseCount > 0)
                            AppLocalizations.of(
                              context,
                            ).pickOneExpenses(row.summary.expenseCount),
                          if (row.summary.departure != null)
                            AppLocalizations.of(context).pickOneLeaveDeleted,
                        ])
                          TextSpan(
                            text: '\n$warning',
                            style: TextStyle(color: theme.colorScheme.error),
                          ),
                      ],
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
                key: const Key('pick-one-confirm'),
                onPressed: _picked.isEmpty || _submitted ? null : _confirm,
                child: Text(
                  _picked.isEmpty
                      ? AppLocalizations.of(context).pickOneNothingToRemove
                      : AppLocalizations.of(
                          context,
                        ).pickOneRemoveCount(_picked.length),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

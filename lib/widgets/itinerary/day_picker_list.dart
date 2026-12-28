import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/widgets/itinerary/itinerary_calendar.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

bool _sameDaySlot(CalendarDay a, CalendarDay b) =>
    a.note.filePath == b.note.filePath &&
    a.section == b.section &&
    a.index == b.index;

/// 可編輯的行程日期清單（跨行程筆記、依日期排序），供待選排程與移到別天共用。
class DayPickerList extends ConsumerWidget {
  final CalendarDay? selected;
  final ValueChanged<CalendarDay?> onChanged;
  final bool Function(CalendarDay)? exclude;
  final String keyPrefix;

  const DayPickerList({
    super.key,
    required this.selected,
    required this.onChanged,
    this.exclude,
    this.keyPrefix = 'wishlist',
  });

  String _dateLabel(DateTime d) => '${d.month}/${d.day}';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final schema = ref.watch(activeSchemaProvider);
    final notes = ref.watch(parsedNotesProvider).value?.notes;
    final days = schema == null || notes == null
        ? const <CalendarDay>[]
        : [
            for (final d in collectCalendarDays(
              notes.whereType<ItineraryNote>(),
              schema,
            ))
              if (d.editable && !(exclude?.call(d) ?? false)) d,
          ];
    final current = selected == null
        ? null
        : days.where((d) => _sameDaySlot(d, selected!)).firstOrNull;
    if (days.isEmpty) {
      return ListTile(
        key: Key('$keyPrefix-no-days'),
        title: Text(AppLocalizations.of(context).pickDayNone),
      );
    }
    return RadioGroup<CalendarDay>(
      groupValue: current,
      onChanged: onChanged,
      child: Column(
        children: [
          for (final d in days)
            RadioListTile<CalendarDay>(
              key: Key(
                '$keyPrefix-day-${d.note.title}-${d.date.month}-${d.date.day}',
              ),
              dense: true,
              value: d,
              title: Text(
                '${_dateLabel(d.date)}　${d.view.title.replaceFirst(RegExp(r'^#+\s*'), '')}',
              ),
              subtitle: Text(d.note.title),
            ),
        ],
      ),
    );
  }
}

import 'package:vault_trip/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/services/itinerary/closed_days.dart';
import 'package:vault_trip/services/itinerary/day_places.dart';
import 'package:vault_trip/services/schema/day_body.dart';

/// 單日頁的「公休提醒」：當天引用的景點裡，公休日剛好是這天星期幾的。
/// 沒有就不顯示；景點的 `公休：週一` 由自己填，只比對星期幾。
class DayClosedBox extends ConsumerWidget {
  final DayBody body;

  /// 這一天的日期
  final DateTime date;

  const DayClosedBox({super.key, required this.body, required this.date});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final schema = ref.watch(activeSchemaProvider);
    final notes = ref.watch(parsedNotesProvider).value?.notes;
    final index = ref.watch(wikiLinkIndexProvider).value;
    if (schema == null || notes == null || index == null) {
      return const SizedBox.shrink();
    }
    final closed = closedPlacesOn(
      date,
      placesOnDay(body: body, notes: notes, schema: schema, index: index),
    );
    if (closed.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Container(
      key: const Key('day-closed-box'),
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.event_busy, size: 20, color: scheme.onErrorContainer),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              [
                for (final p in closed)
                  AppLocalizations.of(context).closedOn(
                    p.name,
                    AppLocalizations.of(
                      context,
                    ).weekdayShort('${date.weekday}'),
                  ),
              ].join('\n'),
              style: TextStyle(color: scheme.onErrorContainer),
            ),
          ),
        ],
      ),
    );
  }
}

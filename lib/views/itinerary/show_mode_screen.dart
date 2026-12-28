import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/widgets/common/centered_message.dart';
import 'package:vault_trip/models/item_views.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/services/itinerary/day_places.dart';
import 'package:vault_trip/services/itinerary/day_sections.dart';
import 'package:vault_trip/services/itinerary/note_stays.dart';
import 'package:vault_trip/services/itinerary/note_transports.dart';
import 'package:vault_trip/services/itinerary/show_cards.dart';
import 'package:vault_trip/services/itinerary/trip_notes.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 開某一天的出示模式
Future<void> openShowModeScreen(
  BuildContext context, {
  required ItineraryNote note,
  required VaultSchema schema,
  required Map<String, dynamic> dayItem,
}) => Navigator.of(context, rootNavigator: true).push(
  MaterialPageRoute<void>(
    builder: (_) =>
        ShowModeScreen(note: note, schema: schema, dayItem: dayItem),
  ),
);

/// 出示模式：把當天的訂房代碼、地址、航班用大字列出來，給櫃台或司機看。
/// 點一行會全螢幕放大那段文字（可橫放手機）。只讀現有欄位，離線可用。
class ShowModeScreen extends ConsumerWidget {
  final ItineraryNote note;
  final VaultSchema schema;
  final Map<String, dynamic> dayItem;

  const ShowModeScreen({
    super.key,
    required this.note,
    required this.schema,
    required this.dayItem,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final day = DayItemView(schema.dayItem, dayItem);
    final date = day.date;
    final notes = ref.watch(parsedNotesProvider).value?.notes ?? const [];
    final index = ref.watch(wikiLinkIndexProvider).value;
    final cards = date == null
        ? const <ShowCard>[]
        : buildShowCards(
            date: date,
            stays: [
              for (final s in uniqueStays(
                collectStays(tripNotesWith(notes, note), schema),
              ))
                s.stay,
            ],
            transports: [
              for (final t in uniqueTransports(
                collectTransports(tripNotesWith(notes, note), schema),
              ))
                t.transport,
            ],
            places: index == null
                ? const []
                : placesOnDay(
                    body: DayBody.parse(day.content ?? ''),
                    notes: notes,
                    schema: schema,
                    index: index,
                  ),
            sections: daySections(note, schema, date),
          );
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          AppLocalizations.of(context).showModeTitle,
          key: Key('show-mode-title'),
        ),
      ),
      body: cards.isEmpty
          ? CenteredMessage(
              AppLocalizations.of(context).showModeEmpty,
              key: Key('show-mode-empty'),
            )
          : ListView(
              padding: const EdgeInsets.all(12),
              children: [
                for (final (i, card) in cards.indexed)
                  Card(
                    key: Key('show-card-$i'),
                    margin: const EdgeInsets.only(bottom: 12),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        // 整列都可以點，不只有字的地方
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            card.kind,
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          if (card.kind !=
                              AppLocalizations.of(context).showModeFlights)
                            InkWell(
                              key: Key('show-title-$i'),
                              onTap: () => _openFull(
                                context,
                                ShowEntry(card.kind, card.title),
                              ),
                              child: Text(
                                card.title,
                                style: theme.textTheme.headlineSmall,
                              ),
                            ),
                          for (final (j, e) in card.entries.indexed)
                            InkWell(
                              key: Key('show-entry-$i-$j'),
                              onTap: () => _openFull(context, e),
                              child: Padding(
                                padding: const EdgeInsets.only(top: 12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (card.kind !=
                                        AppLocalizations.of(
                                          context,
                                        ).showModeFlights)
                                      Text(
                                        e.label,
                                        style: theme.textTheme.labelMedium,
                                      ),
                                    Text(
                                      e.value,
                                      style: e.isCode
                                          ? theme.textTheme.displaySmall
                                                ?.copyWith(
                                                  fontWeight: FontWeight.bold,
                                                  letterSpacing: 2,
                                                )
                                          : theme.textTheme.headlineMedium,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                Center(
                  child: Text(
                    AppLocalizations.of(context).showModeTapToZoom,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
            ),
    );
  }
}

void _openFull(BuildContext context, ShowEntry entry) => Navigator.of(
  context,
).push(MaterialPageRoute<void>(builder: (_) => _FullScreenText(entry: entry)));

/// 全螢幕顯示一段文字，盡量放大
class _FullScreenText extends StatelessWidget {
  final ShowEntry entry;
  const _FullScreenText({required this.entry});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(entry.label)),
      body: GestureDetector(
        key: const Key('show-full'),
        onTap: () => Navigator.of(context).pop(),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.sizeOf(context).width - 32,
                ),
                child: Text(
                  entry.value,
                  key: const Key('show-full-text'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 96,
                    fontWeight: FontWeight.bold,
                    letterSpacing: entry.isCode ? 4 : 0,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

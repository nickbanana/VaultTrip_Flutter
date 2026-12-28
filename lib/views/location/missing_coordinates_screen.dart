import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/widgets/common/centered_message.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/services/itinerary/day_places.dart';
import 'package:vault_trip/views/location/place_coordinates_actions.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 列出所有沒有座標的景點；點一個就開地圖選點，選了寫回筆記，清單隨即少一筆。
class MissingCoordinatesScreen extends ConsumerWidget {
  const MissingCoordinatesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final schema = ref.watch(activeSchemaProvider);
    final notes = ref.watch(parsedNotesProvider).value?.notes;
    return Scaffold(
      appBar: AppBar(
        title: Text(AppLocalizations.of(context).missingCoordsTitle),
      ),
      body: Builder(
        builder: (context) {
          if (schema == null || notes == null) {
            return const Center(child: CircularProgressIndicator());
          }
          if (!canWriteCoordinates(schema)) {
            return CenteredMessage(
              AppLocalizations.of(context).missingCoordsNoFields,
            );
          }
          final missing = placesMissingCoordinates(notes, schema);
          if (missing.isEmpty) {
            return CenteredMessage(
              AppLocalizations.of(context).missingCoordsAllDone,
              key: Key('missing-coordinates-empty'),
            );
          }
          final all = [
            for (final note in notes)
              if (note is LocationNote) ...listedPlacesOf(note, schema),
          ];
          return ListView(
            key: const Key('missing-coordinates-list'),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text(
                  AppLocalizations.of(
                    context,
                  ).missingCoordsIntro(missing.length),
                ),
              ),
              for (final place in missing)
                ListTile(
                  key: Key('missing-${place.identity}'),
                  leading: const Icon(Icons.location_off_outlined),
                  title: Text(place.name),
                  subtitle: Text('${place.noteTitle} · ${place.section}'),
                  trailing: const Icon(Icons.add_location_alt_outlined),
                  onTap: () => pickAndSaveCoordinates(
                    context,
                    ref,
                    place,
                    fallbackCenter: firstPointCenter(
                      all.where((t) => t.filePath == place.filePath),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

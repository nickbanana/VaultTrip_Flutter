import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/services/itinerary/day_places.dart';
import 'package:vault_trip/views/location/place_coordinates_actions.dart';

/// 列出所有沒有座標的景點；點一個就開地圖選點，選了寫回筆記，清單隨即少一筆。
class MissingCoordinatesScreen extends ConsumerWidget {
  const MissingCoordinatesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final schema = ref.watch(activeSchemaProvider);
    final notes = ref.watch(parsedNotesProvider).value?.notes;
    return Scaffold(
      appBar: AppBar(title: const Text('補上缺的座標')),
      body: Builder(
        builder: (context) {
          if (schema == null || notes == null) {
            return const Center(child: CircularProgressIndicator());
          }
          if (!canWriteCoordinates(schema)) {
            return const _Message('這份 schema 的景點沒有經緯度欄位，無法補座標。');
          }
          final missing = placesMissingCoordinates(notes, schema);
          if (missing.isEmpty) {
            return const _Message(
              '所有景點都有座標了。',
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
                  '${missing.length} 個景點沒有座標。點一個，在地圖上點選位置，'
                  '座標會寫進筆記。',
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

class _Message extends StatelessWidget {
  final String text;
  const _Message(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text(text, textAlign: TextAlign.center),
    ),
  );
}

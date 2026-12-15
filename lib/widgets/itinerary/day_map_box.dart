import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/services/itinerary/day_places.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/views/location/place_coordinates_actions.dart';
import 'package:vault_trip/widgets/map/day_map_widget.dart';

/// 單日頁的「當天地圖」：單日內容裡 `[[景點清單#景點]]` 引用的景點，
/// 有座標的標在地圖上，沒有座標的列在下面、可以直接選點補上。
/// 收合時不建立地圖；當天沒有引用任何景點就整塊不顯示。
class DayMapBox extends ConsumerWidget {
  /// 要畫的單日內容（有方案時已採用的方案；沒有採用就是全部）
  final DayBody body;

  const DayMapBox({super.key, required this.body});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final schema = ref.watch(activeSchemaProvider);
    final notes = ref.watch(parsedNotesProvider).value?.notes;
    final index = ref.watch(wikiLinkIndexProvider).value;
    if (schema == null || notes == null || index == null) {
      return const SizedBox.shrink();
    }
    final places = placesOnDay(
      body: body,
      notes: notes,
      schema: schema,
      index: index,
    );
    if (places.isEmpty) return const SizedBox.shrink();

    final stops = <DayMapStop>[];
    final missing = <(int, ListedPlace)>[];
    for (final (i, place) in places.indexed) {
      final point = place.point;
      if (point == null) {
        missing.add((i + 1, place));
      } else {
        stops.add((
          number: i + 1,
          name: place.name,
          position: LatLng(point.latitude, point.longitude),
        ));
      }
    }
    final canFix = canWriteCoordinates(schema);
    final subtitle = missing.isEmpty ? null : Text('${missing.length} 個景點沒有座標');

    return Card(
      key: const Key('day-map-box'),
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        key: const Key('day-map-tile'),
        leading: const Icon(Icons.map_outlined),
        title: Text('當天地圖（${places.length} 個景點）'),
        subtitle: subtitle,
        shape: const Border(),
        collapsedShape: const Border(),
        children: [
          if (stops.isNotEmpty)
            DayMapWidget(key: const Key('day-map'), stops: stops),
          for (final (number, place) in missing)
            ListTile(
              key: Key('day-map-missing-$number'),
              dense: true,
              leading: const Icon(Icons.location_off_outlined),
              title: Text('$number ${place.name}'),
              subtitle: const Text('沒有座標'),
              trailing: canFix
                  ? TextButton.icon(
                      icon: const Icon(Icons.add_location_alt_outlined),
                      label: const Text('選點'),
                      onPressed: () => pickAndSaveCoordinates(
                        context,
                        ref,
                        place,
                        fallbackCenter: firstPointCenter(
                          places.where((p) => p.filePath == place.filePath),
                        ),
                      ),
                    )
                  : null,
            ),
        ],
      ),
    );
  }
}

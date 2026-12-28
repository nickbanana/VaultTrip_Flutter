import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/day_nearby_on_map_provider.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/services/itinerary/day_places.dart';
import 'package:vault_trip/services/itinerary/nearby_places.dart';
import 'package:vault_trip/services/maps_url.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/views/location/place_coordinates_actions.dart';
import 'package:vault_trip/views/location/location_detail_screen.dart';
import 'package:vault_trip/widgets/itinerary/day_nearby_box.dart';
import 'package:vault_trip/widgets/map/day_map_widget.dart';
import 'package:vault_trip/widgets/map/map_parts.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 單日頁的「當天地圖」：單日內容裡 `[[景點清單#景點]]` 引用的景點，
/// 有座標的標在地圖上（依當天順序連成虛線），沒有座標的列在下面、可以直接選點補上。
/// 點標記的氣泡進景點詳情；下面可以把整天路線（走路或開車）交給 Google 地圖，
/// 或一段一段開大眾運輸。「這附近還有」展開時，附近還沒排的景點也標成藍色，
/// 點氣泡就加進當天。
/// 收合時不建立地圖；當天沒有引用任何景點就整塊不顯示。
class DayMapBox extends ConsumerStatefulWidget {
  /// 要畫的單日內容（有方案時已採用的方案；沒有採用就是全部）
  final DayBody body;

  /// 這一天的 key（和 [DayNearbyBox] 同一個），用來知道「這附近還有」有沒有展開
  final String dayKey;

  /// 點候選點的氣泡：參數是要寫進這一天的 wikilink
  final void Function(String wikilink) onAdd;

  const DayMapBox({
    super.key,
    required this.body,
    required this.dayKey,
    required this.onAdd,
  });

  @override
  ConsumerState<DayMapBox> createState() => _DayMapBoxState();
}

class _DayMapBoxState extends ConsumerState<DayMapBox> {
  /// 整天路線的交通方式：`walking` 或 `driving`（大眾運輸不支援中途點）
  String _mode = 'walking';

  void _openDetail(ListedPlace place, List<ParsedNote> notes) {
    final note = notes
        .whereType<LocationNote>()
        .where((n) => n.filePath == place.filePath)
        .firstOrNull;
    if (note == null) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => LocationDetailScreen(note: note, focusName: place.name),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final schema = ref.watch(activeSchemaProvider);
    final notes = ref.watch(parsedNotesProvider).value?.notes;
    final index = ref.watch(wikiLinkIndexProvider).value;
    final showCandidates = ref
        .watch(dayNearbyOnMapProvider)
        .contains(widget.dayKey);
    if (schema == null || notes == null || index == null) {
      return const SizedBox.shrink();
    }
    final places = placesOnDay(
      body: widget.body,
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
          onTap: () => _openDetail(place, notes),
        ));
      }
    }
    final candidates = <DayMapCandidate>[
      if (showCandidates)
        for (final n in nearbyPlaces(
          dayPlaces: places,
          notes: notes,
          schema: schema,
          index: index,
        ).take(DayNearbyBox.maxShown))
          (
            name: n.place.name,
            position: LatLng(n.place.point!.latitude, n.place.point!.longitude),
            onAdd: () => widget.onAdd(n.wikilink),
          ),
    ];
    final canFix = canWriteCoordinates(schema);
    final subtitle = missing.isEmpty
        ? null
        : Text(AppLocalizations.of(context).mapMissingCount(missing.length));
    final segments = routeSegments(stops.length);

    return Card(
      key: const Key('day-map-box'),
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        key: const Key('day-map-tile'),
        leading: const Icon(Icons.map_outlined),
        title: Text(AppLocalizations.of(context).mapDayMap(places.length)),
        subtitle: subtitle,
        shape: const Border(),
        collapsedShape: const Border(),
        children: [
          if (stops.isNotEmpty)
            DayMapWidget(
              key: const Key('day-map'),
              stops: stops,
              candidates: candidates,
            ),
          if (segments.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Row(
                children: [
                  Text(AppLocalizations.of(context).mapDayRoute),
                  const SizedBox(width: 12),
                  SegmentedButton<String>(
                    key: Key('day-route-mode'),
                    showSelectedIcon: false,
                    segments: [
                      ButtonSegment(
                        value: 'walking',
                        icon: Icon(Icons.directions_walk),
                        label: Text(AppLocalizations.of(context).mapWalking),
                      ),
                      ButtonSegment(
                        value: 'driving',
                        icon: Icon(Icons.directions_car),
                        label: Text(AppLocalizations.of(context).mapDriving),
                      ),
                    ],
                    selected: {_mode},
                    onSelectionChanged: (v) => setState(() => _mode = v.first),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: Wrap(
                spacing: 8,
                children: [
                  for (final (i, seg) in segments.indexed)
                    TextButton.icon(
                      key: Key('day-route-open-$i'),
                      icon: const Icon(Icons.alt_route),
                      label: Text(
                        segments.length == 1
                            ? AppLocalizations.of(context).mapOpenDayRoute
                            : AppLocalizations.of(context).mapStopsRange(
                                stops[seg.from].number,
                                stops[seg.to].number,
                              ),
                      ),
                      onPressed: () {
                        final uri = googleMapsRouteUri([
                          for (final s in stops.sublist(seg.from, seg.to + 1))
                            (
                              latitude: s.position.latitude,
                              longitude: s.position.longitude,
                            ),
                        ], travelMode: _mode);
                        if (uri != null) openDirectionsOrTell(context, uri);
                      },
                    ),
                ],
              ),
            ),
            ExpansionTile(
              key: const Key('day-legs-tile'),
              dense: true,
              title: Text(
                AppLocalizations.of(context).mapTransitLegs(stops.length - 1),
              ),
              shape: const Border(),
              collapsedShape: const Border(),
              children: [
                for (var i = 0; i < stops.length - 1; i++)
                  ListTile(
                    key: Key('day-leg-$i'),
                    dense: true,
                    title: Text(
                      '${stops[i].number} ${stops[i].name} → '
                      '${stops[i + 1].number} ${stops[i + 1].name}',
                    ),
                    trailing: IconButton(
                      key: Key('day-leg-transit-$i'),
                      tooltip: AppLocalizations.of(context).mapNextStopTransit,
                      icon: const Icon(Icons.train_outlined),
                      onPressed: () {
                        final uri = googleMapsDirectionsUri(
                          origin: (
                            latitude: stops[i].position.latitude,
                            longitude: stops[i].position.longitude,
                          ),
                          coordinates: (
                            latitude: stops[i + 1].position.latitude,
                            longitude: stops[i + 1].position.longitude,
                          ),
                        );
                        if (uri != null) openDirectionsOrTell(context, uri);
                      },
                    ),
                  ),
              ],
            ),
          ],
          for (final (number, place) in missing)
            ListTile(
              key: Key('day-map-missing-$number'),
              dense: true,
              leading: const Icon(Icons.location_off_outlined),
              title: Text('$number ${place.name}'),
              subtitle: Text(AppLocalizations.of(context).placeNoCoords),
              trailing: canFix
                  ? TextButton.icon(
                      icon: const Icon(Icons.add_location_alt_outlined),
                      label: Text(AppLocalizations.of(context).mapPickPoint),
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

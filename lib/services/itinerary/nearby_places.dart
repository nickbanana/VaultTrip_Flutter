import 'package:flutter/foundation.dart';

import '../../models/item_views.dart';
import '../../models/parsed_notes.dart';
import '../../models/place_proximity.dart';
import '../../models/vault_schema.dart';
import '../../providers/wikilink_index_provider.dart';
import '../schema/day_body.dart';
import 'day_places.dart';
import 'place_reference.dart';

/// 預設的「附近」範圍（公尺）
const double nearbyRadiusMeters = 1000;

/// 當天景點附近、還沒排進任何一天的一個景點
@immutable
class NearbyPlace {
  final ListedPlace place;

  /// 離當天哪個景點最近（名稱）與距離（公尺）
  final String nearName;
  final double meters;

  /// 加進行程時要寫的 wikilink（`[[檔名#景點|景點]]`）
  final String wikilink;

  const NearbyPlace({
    required this.place,
    required this.nearName,
    required this.meters,
    required this.wikilink,
  });
}

/// 旅途所有行程筆記的所有單日裡引用過的景點（[ListedPlace.identity]）
Set<String> placesUsedAnywhere({
  required List<ParsedNote> notes,
  required VaultSchema schema,
  required VaultLinkIndex index,
}) {
  final used = <String>{};
  for (final note in notes.whereType<ItineraryNote>()) {
    for (final value in note.data.values) {
      if (value is! List) continue;
      for (final item in value.whereType<Map<String, dynamic>>()) {
        final content = DayItemView(schema.dayItem, item).content;
        if (content == null || content.isEmpty) continue;
        for (final p in placesOnDay(
          body: DayBody.parse(content),
          notes: notes,
          schema: schema,
          index: index,
        )) {
          used.add(p.identity);
        }
      }
    }
  }
  return used;
}

/// 景點清單裡有座標、還沒被任何一天引用的景點；
/// `wikilink` 是加進行程時要寫的連結（`[[檔名#景點|景點]]`）
typedef UnscheduledPlace = ({ListedPlace place, String wikilink});

List<UnscheduledPlace> unscheduledPlaces({
  required List<ParsedNote> notes,
  required VaultSchema schema,
  required VaultLinkIndex index,
}) {
  final used = placesUsedAnywhere(notes: notes, schema: schema, index: index);
  return [
    for (final note in notes.whereType<LocationNote>())
      for (final place in listedPlacesOf(note, schema))
        if (place.point != null && !used.contains(place.identity))
          (
            place: place,
            wikilink: buildPlaceWikilink(
              filePath: place.filePath,
              name: place.name,
              index: index,
            ),
          ),
  ];
}

/// 以 [dayPlaces]（當天的景點）為基準，列出 [radius] 公尺內、
/// 景點清單裡還沒被任何一天引用的景點，由近到遠。
/// 當天沒有任何有座標的景點、或景點沒有座標，都不會出現。
List<NearbyPlace> nearbyPlaces({
  required List<ListedPlace> dayPlaces,
  required List<ParsedNote> notes,
  required VaultSchema schema,
  required VaultLinkIndex index,
  double radius = nearbyRadiusMeters,
}) {
  final anchors = [
    for (final p in dayPlaces)
      if (p.point != null) (name: p.name, point: p.point!),
  ];
  if (anchors.isEmpty) return const [];
  final found = <NearbyPlace>[];
  for (final (:place, :wikilink) in unscheduledPlaces(
    notes: notes,
    schema: schema,
    index: index,
  )) {
    String? nearName;
    var nearest = double.infinity;
    for (final a in anchors) {
      final d = distanceMeters(a.point, place.point!);
      if (d < nearest) {
        nearest = d;
        nearName = a.name;
      }
    }
    if (nearest > radius) continue;
    found.add(
      NearbyPlace(
        place: place,
        nearName: nearName!,
        meters: nearest,
        wikilink: wikilink,
      ),
    );
  }
  found.sort((a, b) => a.meters.compareTo(b.meters));
  return found;
}

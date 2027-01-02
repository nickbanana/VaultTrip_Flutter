import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/wikilink_index_provider.dart';
import 'package:vault_trip/services/itinerary/day_places.dart';
import 'package:vault_trip/services/itinerary/nearby_places.dart';

/// 單日頁「地圖」檢視要的景點：[lookup] 把連結對到景點、[unscheduled] 是還沒排進
/// 任何一天的、[all] 是所有有座標的、[listed] 連沒有座標的也算。要走過整個旅途的每一天，所以只在筆記改變時重算。
typedef TripPlaces = ({
  PlaceLookup lookup,
  List<UnscheduledPlace> unscheduled,
  List<ListedPlace> all,
  List<ListedPlace> listed,
});

/// 筆記還沒載入時為 null
final tripPlacesProvider = Provider<TripPlaces?>((ref) {
  final schema = ref.watch(activeSchemaProvider);
  final notes = ref.watch(parsedNotesProvider).value?.notes;
  final index = ref.watch(wikiLinkIndexProvider).value;
  if (schema == null || notes == null || index == null) return null;
  final listed = [
    for (final note in notes.whereType<LocationNote>())
      ...listedPlacesOf(note, schema),
  ];
  return (
    lookup: buildPlaceLookup(notes: notes, schema: schema, index: index),
    unscheduled: unscheduledPlaces(notes: notes, schema: schema, index: index),
    all: [
      for (final place in listed)
        if (place.point != null) place,
    ],
    listed: listed,
  );
});

import 'dart:math';

import 'item_views.dart';
import 'parsed_notes.dart';
import 'vault_schema.dart';

/// 兩點的距離（公尺，haversine）
double distanceMeters(GeoPoint a, GeoPoint b) {
  double rad(double degrees) => degrees * pi / 180;
  final h =
      pow(sin(rad(b.latitude - a.latitude) / 2), 2) +
      cos(rad(a.latitude)) *
          cos(rad(b.latitude)) *
          pow(sin(rad(b.longitude - a.longitude) / 2), 2);
  return 2 * 6371000 * asin(sqrt(h));
}

Iterable<PlaceItemView> _places(LocationNote note, ItemSchema item) => note
    .data
    .values
    .whereType<List>()
    .expand((items) => items.cast<Map<String, dynamic>>())
    .map((data) => PlaceItemView(item, data));

GeoPoint? _pointOf(PlaceItemView place) =>
    place.coordinates ?? place.coordinatesFromMapsUrl;

/// 清單中最近景點的距離（公尺）；沒有任何座標回傳 null
double? nearestDistance(LocationNote note, ItemSchema item, GeoPoint point) {
  double? nearest;
  for (final place in _places(note, item)) {
    final other = _pointOf(place);
    if (other == null) continue;
    final distance = distanceMeters(point, other);
    if (nearest == null || distance < nearest) nearest = distance;
  }
  return nearest;
}

/// 清單裡是否已經有這個地點：地圖ID 相同、名稱相同，或相距 50 公尺以內
bool isLikelyDuplicate(
  LocationNote note,
  ItemSchema item, {
  required String name,
  required String placeId,
  GeoPoint? point,
}) {
  final wanted = name.trim().toLowerCase();
  return _places(note, item).any((place) {
    if (placeId.isNotEmpty && place.placeId == placeId) return true;
    if (wanted.isNotEmpty && place.name?.trim().toLowerCase() == wanted) {
      return true;
    }
    final other = _pointOf(place);
    return point != null &&
        other != null &&
        distanceMeters(point, other) <= 50;
  });
}

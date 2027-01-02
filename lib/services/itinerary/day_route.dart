import 'package:flutter/foundation.dart';

import '../schema/day_body.dart';
import '../schema/day_timeline.dart';
import '../wikilink/wikilink_resolver.dart';
import 'day_hotels.dart';
import 'day_places.dart';

/// 當天路線上的一站。去兩次同一個景點是兩站；中間沒有別站的連續兩個項目合併成一站。
@immutable
class RouteStop {
  /// 編號，從 1 起；沒有座標的站也佔號
  final int number;

  /// 這一站來自哪些最上層項目（傳給 [buildDayRoute] 的內容裡的 block index）
  final List<int> blockIndexes;

  /// 開始與結束（午夜起算的分鐘，和時間軸畫的一樣）；整天都沒寫時間時為 null
  final int? start;
  final int? end;
  final ListedPlace place;

  const RouteStop({
    required this.number,
    required this.blockIndexes,
    required this.start,
    required this.end,
    required this.place,
  });
}

/// 當天的站與其他的點
@immutable
class DayRoute {
  /// 依時間排的站；整天都沒寫時間時依檔案順序
  final List<RouteStop> stops;

  /// 沒有先後順序的景點（全日項目、方案標題），不含已經是站的
  final List<ListedPlace> loose;

  /// 最上層項目（block index）連到的景點
  final Map<int, List<ListedPlace>> placesByBlock;

  /// 早上出發與晚上回去的飯店，不編號
  final DayHotels hotels;

  const DayRoute({
    required this.stops,
    required this.loose,
    required this.placesByBlock,
    this.hotels = noHotels,
  });

  /// 第一站之前的起點。第一站就是它、或分不出是哪一間時為 null
  ListedPlace? get startHotel => _single(hotels.starts, stops.firstOrNull);

  /// 最後一站之後要回去的飯店。最後一站就是它、或分不出是哪一間時為 null
  ListedPlace? get endHotel => _single(hotels.ends, stops.lastOrNull);

  static ListedPlace? _single(List<ListedPlace> hotels, RouteStop? stop) =>
      hotels.length == 1 && hotels.single.identity != stop?.place.identity
      ? hotels.single
      : null;

  /// 要用飯店標記畫的：有座標、而且不是當天的站（站用編號標記）
  List<ListedPlace> get hotelPins {
    final numbered = {for (final s in stops) s.place.identity};
    return _unique([
      for (final p in [...hotels.starts, ...hotels.ends])
        if (p.point != null && !numbered.contains(p.identity)) p,
    ]);
  }

  /// 依序連線的點，頭尾是飯店；沒有座標的略過
  List<ListedPlace> get path {
    final points = [
      for (final p in [?startHotel, for (final s in stops) s.place, ?endHotel])
        if (p.point != null) p,
    ];
    // 都在同一間飯店，沒有線可畫
    return _unique(points).length < 2 ? const [] : points;
  }

  /// 站有沒有時間（沒有就不能推算位置）
  bool get timed => stops.any((s) => s.start != null);

  /// 有座標、畫得出來的站
  List<RouteStop> get located => [
    for (final s in stops)
      if (s.place.point != null) s,
  ];

  /// 沒有座標的景點，同一個只列一次
  List<ListedPlace> get missing => _unique([
    for (final p in [
      for (final s in stops) s.place,
      ...loose,
      ...hotels.starts,
      ...hotels.ends,
    ])
      if (p.point == null) p,
  ]);

  /// 項目的編號（`2`，有好幾站時 `2–4`）；沒有站為 null
  String? labelOf(int blockIndex) {
    final numbers = [
      for (final s in stops)
        if (s.blockIndexes.contains(blockIndex)) s.number,
    ];
    if (numbers.isEmpty) return null;
    return numbers.length == 1
        ? '${numbers.first}'
        : '${numbers.first}–${numbers.last}';
  }
}

List<ListedPlace> _unique(Iterable<ListedPlace> places) =>
    {for (final p in places) p.identity: p}.values.toList();

/// 從 [body]（有方案時是選到的方案的檢視）排出當天的站。
/// 項目的標題與子項目裡連到景點的都算，備案底下的不算。
/// [headings] 是選到的方案標題：檢視不含那一行，裡面的景點另外列進 [DayRoute.loose]。
DayRoute buildDayRoute({
  required DayBody body,
  required PlaceLookup lookup,
  String? sourcePath,
  List<String> headings = const [],
  DayHotels hotels = noHotels,
}) {
  Iterable<ListedPlace> placesIn(String text) => wikilinkPattern
      .allMatches(text)
      .map((m) => lookup(parseLinktext(m.group(1)!), sourcePath: sourcePath))
      .nonNulls;

  final placesByBlock = <int, List<ListedPlace>>{};
  for (final start in body.topLevelStarts) {
    final alternatives = {
      for (final a in body.alternativesOf(start))
        for (var i = a.index; i < body.unitEnd(a.index); i++) i,
    };
    final places = [
      for (var i = start; i < body.unitEnd(start); i++)
        if (body.blocks[i].isItem && !alternatives.contains(i))
          ...placesIn(body.blocks[i].text),
    ];
    if (places.isNotEmpty) placesByBlock[start] = places;
  }

  final events =
      [
        for (final e in timelineEventsOf(body))
          if (placesByBlock.containsKey(e.index)) e,
      ]..sort((a, b) {
        final byStart = a.startMinutes.compareTo(b.startMinutes);
        return byStart != 0 ? byStart : a.index.compareTo(b.index);
      });
  final timed = {for (final e in events) e.index};
  // 有任何一站寫了時間，沒寫時間的就沒有先後
  final visits = events.isEmpty
      ? [for (final i in placesByBlock.keys) (index: i, start: null, end: null)]
      : [
          for (final e in events)
            (index: e.index, start: e.startMinutes, end: e.endMinutes),
        ];

  final stops = <RouteStop>[];
  for (final visit in visits) {
    for (final place in placesByBlock[visit.index]!) {
      final last = stops.lastOrNull;
      if (last != null && last.place.identity == place.identity) {
        final ends = [?last.end, ?visit.end];
        stops.last = RouteStop(
          number: last.number,
          blockIndexes: {...last.blockIndexes, visit.index}.toList(),
          start: last.start,
          end: ends.isEmpty ? null : ends.reduce((a, b) => a > b ? a : b),
          place: place,
        );
        continue;
      }
      stops.add(
        RouteStop(
          number: stops.length + 1,
          blockIndexes: [visit.index],
          start: visit.start,
          end: visit.end,
          place: place,
        ),
      );
    }
  }

  final used = {for (final s in stops) s.place.identity};
  return DayRoute(
    stops: stops,
    loose: _unique([
      if (events.isNotEmpty)
        for (final MapEntry(:key, :value) in placesByBlock.entries)
          if (!timed.contains(key)) ...value,
      for (final h in headings) ...placesIn(h),
    ]).where((p) => !used.contains(p.identity)).toList(),
    placesByBlock: placesByBlock,
    hotels: hotels,
  );
}

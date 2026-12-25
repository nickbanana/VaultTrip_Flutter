import 'package:flutter/foundation.dart';

import '../../models/item_views.dart';
import '../../models/parsed_notes.dart';
import '../../models/vault_schema.dart';
import '../../providers/wikilink_index_provider.dart';
import '../schema/day_body.dart';
import '../wikilink/wikilink_resolver.dart';

/// 景點清單裡的一個景點，連同能在檔案裡找回它的資訊（補座標、對地圖用）
@immutable
class ListedPlace {
  /// 景點清單筆記的路徑（相對於旅途資料夾）
  final String filePath;

  /// 景點清單筆記的標題
  final String noteTitle;

  /// 景點所在的區塊（H2）標題
  final String section;

  /// 解析器產生的原始資料
  final Map<String, dynamic> data;

  /// 同區塊中資料相同者的第幾個（從 0 起），定位用
  final int occurrence;

  final PlaceItemView view;

  const ListedPlace({
    required this.filePath,
    required this.noteTitle,
    required this.section,
    required this.data,
    required this.occurrence,
    required this.view,
  });

  String get name => view.name?.trim() ?? '';

  /// 座標：先用座標欄位，沒有再從連結取得；都沒有為 null
  GeoPoint? get point => view.coordinates ?? view.coordinatesFromMapsUrl;

  /// 同一個景點（不同次引用）
  String get identity => '$filePath|$section|$occurrence|$name';
}

/// [note] 裡所有放景點的區塊的景點（依檔案順序）；沒有名稱的項目略過
List<ListedPlace> listedPlacesOf(LocationNote note, VaultSchema schema) {
  final targets = <ListedPlace>[];
  for (final section in schema.placeList.sections) {
    if (!section.hasItems) continue;
    final items = note.data[section.heading];
    if (items is! List) continue;
    final list = items.whereType<Map<String, dynamic>>().toList();
    for (var i = 0; i < list.length; i++) {
      final view = PlaceItemView(schema.placeItem, list[i]);
      if ((view.name ?? '').trim().isEmpty) continue;
      targets.add(
        ListedPlace(
          filePath: note.filePath,
          noteTitle: note.title,
          section: section.heading,
          data: list[i],
          occurrence: list.take(i).where((d) => mapEquals(d, list[i])).length,
          view: view,
        ),
      );
    }
  }
  return targets;
}

/// schema 有座標欄位，才能把補上的座標寫回筆記
bool canWriteCoordinates(VaultSchema schema) =>
    (schema.placeItem.roles[ItemRole.coordinates]?.length ?? 0) >= 2;

/// 這個景點有名稱、但座標欄位和連結都取不到座標
bool isMissingCoordinates(PlaceItemView view) =>
    (view.name ?? '').trim().isNotEmpty &&
    (view.coordinates ?? view.coordinatesFromMapsUrl) == null;

/// 所有景點清單裡沒有座標（座標欄位空白、連結也取不到）的景點，
/// 依筆記檔名、區塊與檔案內的順序
List<ListedPlace> placesMissingCoordinates(
  List<ParsedNote> notes,
  VaultSchema schema,
) {
  final locationNotes = notes.whereType<LocationNote>().toList()
    ..sort((a, b) => a.filePath.compareTo(b.filePath));
  return [
    for (final note in locationNotes)
      for (final target in listedPlacesOf(note, schema))
        if (target.point == null) target,
  ];
}

/// 把 `[[…]]` 裡的文字對到景點清單裡的景點；對不到回傳 null。
/// [sourcePath] 是連結所在的筆記，同名檔案時用來決定指到哪一份。
typedef PlaceLookup =
    ListedPlace? Function(WikiLinkTarget target, {String? sourcePath});

/// 依旅途所有景點清單建立 [PlaceLookup]
PlaceLookup buildPlaceLookup({
  required List<ParsedNote> notes,
  required VaultSchema schema,
  required VaultLinkIndex index,
}) {
  final byFile = <String, List<ListedPlace>>{
    for (final note in notes.whereType<LocationNote>())
      note.filePath: listedPlacesOf(note, schema),
  };
  return (target, {sourcePath}) {
    if (!target.subpath.startsWith('#')) return null;
    final heading = target.subpath.substring(1);
    return byFile[index.resolve(target.path, sourcePath: sourcePath)]
        ?.where((p) => headingMatches(p.name, heading))
        .firstOrNull;
  };
}

/// 單日內容裡引用的景點（`[[景點-東京#淺草寺]]`），依出現順序，同一個景點只算一次。
/// 連結要指到景點清單裡的景點標題；指不到的略過。
List<ListedPlace> placesOnDay({
  required DayBody body,
  required List<ParsedNote> notes,
  required VaultSchema schema,
  required VaultLinkIndex index,
}) {
  final lookup = buildPlaceLookup(notes: notes, schema: schema, index: index);
  final found = <String, ListedPlace>{};
  for (final block in body.blocks) {
    if (!block.isItem) continue;
    for (final match in wikilinkPattern.allMatches(block.text)) {
      final place = lookup(parseLinktext(match.group(1)!));
      if (place != null) found.putIfAbsent(place.identity, () => place);
    }
  }
  return found.values.toList();
}

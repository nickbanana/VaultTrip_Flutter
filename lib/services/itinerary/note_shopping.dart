import 'package:path/path.dart' as p;

import '../../models/parsed_notes.dart';
import '../../models/vault_schema.dart';
import '../schema/section_patcher.dart';
import '../schema/shopping_list.dart';
import '../wikilink/wikilink_resolver.dart';
import '../../providers/wikilink_index_provider.dart';
import 'day_sections.dart';

/// 預設建立的獨立代購清單筆記檔名（之後靠內容辨識，不看檔名）
const String defaultShoppingNotePath = '代購清單.md';

/// 某份筆記裡的一筆代購項目
class NoteShopping {
  /// 項目所在的筆記：行程筆記（區塊寫在行程裡的舊寫法）或獨立的代購清單筆記
  final ParsedNote note;
  final ShoppingItem item;

  const NoteShopping(this.note, this.item);

  /// 是不是獨立的代購清單筆記
  bool get standalone => note is GenericNote;
}

/// 筆記 [note] 裡代購區塊的內容（標題之後的文字）。
/// 行程筆記讀解析結果；獨立的代購清單筆記（沒有單日、也不是景點清單，但有代購區塊標題）讀原文。
/// 其他筆記或沒有這個區塊回傳 null。
String? shoppingBodyOf(ParsedNote note, VaultSchema schema) {
  final heading = schema.itinerary.shoppingHeading;
  if (heading == null) return null;
  if (note is ItineraryNote) {
    final body = note.data[heading];
    return body is String ? body : null;
  }
  if (note is GenericNote) {
    final section = findTextSections(
      note.rawContent,
      schema,
    ).where((s) => s.heading == heading).firstOrNull;
    return section == null ? null : sectionBodyOf(section);
  }
  return null;
}

/// 獨立的代購清單筆記（依檔案順序）
List<GenericNote> shoppingNotes(
  Iterable<ParsedNote> notes,
  VaultSchema schema,
) => [
  for (final n in notes)
    if (n is GenericNote && shoppingBodyOf(n, schema) != null) n,
];

/// 旅途裡所有代購項目：先獨立的代購清單筆記，再各行程筆記（依傳入順序）
List<NoteShopping> collectShopping(
  Iterable<ParsedNote> notes,
  VaultSchema schema,
) {
  final list = notes.toList();
  return [
    for (final n in [
      ...list.whereType<GenericNote>(),
      ...list.whereType<ItineraryNote>(),
    ])
      for (final i in shoppingItemsOfSection(shoppingBodyOf(n, schema)))
        NoteShopping(n, i),
  ];
}

/// 獨立代購清單筆記裡寫到 [date] 的項目，做成單日頁「其他資訊」的區塊（沒有就不列）
List<DaySection> shoppingNoteSections(
  Iterable<ParsedNote> notes,
  VaultSchema schema,
  DateTime date,
) {
  final heading = schema.itinerary.shoppingHeading;
  if (heading == null) return const [];
  return [
    for (final n in shoppingNotes(notes, schema))
      if (linesMentioning(shoppingBodyOf(n, schema)!, date) case final m?)
        DaySection(
          heading,
          shoppingBodyOf(n, schema)!.trim(),
          m,
          isShopping: true,
        ),
  ];
}

/// 地點連到景點 [placeName]（在 [filePath] 的景點清單裡）的項目
List<NoteShopping> shoppingAtPlace(
  Iterable<NoteShopping> all, {
  required String filePath,
  required String placeName,
  required VaultLinkIndex index,
}) => [
  for (final s in all)
    if (_pointsAt(s.item.place, filePath, placeName, index)) s,
];

/// 當天經過的景點 [places] 裡有要買的：地點連到其中一個景點、還沒買的項目（依景點出現順序）。
/// 地點連到整份景點清單（`[[景點-箱根]]`，只知道在那一帶買）的，經過清單裡任何一個景點都算，
/// 名稱是清單的檔名。沒有核取方塊的舊寫法不算。
List<({String placeName, NoteShopping shopping})> shoppingOnRoute(
  Iterable<NoteShopping> all, {
  required List<({String filePath, String name})> places,
  required VaultLinkIndex index,
}) {
  final names = <NoteShopping, List<String>>{};
  final items = all.toList();
  for (final place in places) {
    for (final s in items) {
      if (!s.item.hasCheckbox || s.item.done) continue;
      final name = _pointsAt(s.item.place, place.filePath, place.name, index)
          ? place.name
          : _pointsAtList(s.item.place, place.filePath, index)
          ? p.basenameWithoutExtension(place.filePath)
          : null;
      if (name == null) continue;
      final at = names[s] ??= [];
      if (!at.contains(name)) at.add(name);
    }
  }
  return [
    for (final MapEntry(key: s, value: at) in names.entries)
      (placeName: at.join('、'), shopping: s),
  ];
}

/// 地點有沒有連到整份景點清單 [filePath]（連結不含 `#景點`）
bool _pointsAtList(String? place, String filePath, VaultLinkIndex index) =>
    wikilinkPattern.allMatches(place ?? '').any((m) {
      final target = parseLinktext(m.group(1)!);
      return target.subpath.isEmpty &&
          target.path.isNotEmpty &&
          index.resolve(target.path) == filePath;
    });

bool _pointsAt(
  String? place,
  String filePath,
  String placeName,
  VaultLinkIndex index,
) {
  if (place == null) return false;
  for (final m in wikilinkPattern.allMatches(place)) {
    final target = parseLinktext(m.group(1)!);
    if (!target.subpath.startsWith('#')) continue;
    if (index.resolve(target.path) != filePath) continue;
    if (headingMatches(placeName, target.subpath.substring(1))) return true;
  }
  return false;
}

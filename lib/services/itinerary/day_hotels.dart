import '../wikilink/wikilink_resolver.dart';
import 'day_places.dart';
import 'note_stays.dart';

/// 當天早上出發與晚上回去的飯店。同一晚對到好幾間不同的就全部列出來，
/// 分不出是哪一間，呼叫端只標點、不連線。
typedef DayHotels = ({List<ListedPlace> starts, List<ListedPlace> ends});

const DayHotels noHotels = (starts: [], ends: []);

/// [date] 的起點（前一晚住的）與終點（這一晚住的）。
/// 住宿沒有座標，要對到景點清單 [listed] 裡的景點；對不到的略過。
DayHotels hotelsOfDay({
  required DateTime date,
  required Iterable<NoteStay> stays,
  required List<ListedPlace> listed,
  required PlaceLookup lookup,
}) {
  List<ListedPlace> on(DateTime night) {
    final places = staysOnNight(
      stays,
      night,
    ).map((s) => placeOfStay(s, listed, lookup)).nonNulls;
    return {for (final p in places) p.identity: p}.values.toList();
  }

  return (
    starts: on(DateTime(date.year, date.month, date.day - 1)),
    ends: on(date),
  );
}

final RegExp _parenthesized = RegExp('[（(][^（）()]*[）)]');

/// 住宿對到景點清單的哪個景點，對不到為 null。
/// 名稱是連結就用連結，否則比對名稱（忽略括號裡的字）；有好幾個同名的當作對不到
ListedPlace? placeOfStay(
  NoteStay stay,
  List<ListedPlace> listed,
  PlaceLookup lookup,
) {
  for (final m in wikilinkPattern.allMatches(stay.stay.linkedName ?? '')) {
    final place = lookup(
      parseLinktext(m.group(1)!),
      sourcePath: stay.note.filePath,
    );
    if (place != null) return place;
  }
  String bare(String name) => name.replaceAll(_parenthesized, '').trim();
  ListedPlace? only(String name, String Function(String) of) {
    if (name.isEmpty) return null;
    final found = listed.where((p) => headingMatches(of(p.name), name));
    return found.length == 1 ? found.single : null;
  }

  // 「飯店（本館）」「飯店（別館）」都在清單裡時，先看整個名稱
  return only(stay.stay.name, (n) => n) ?? only(bare(stay.stay.name), bare);
}

import '../schema/shopping_list.dart' show cleanLinks;
import '../schema/stay_list.dart';
import '../schema/transport_list.dart';
import 'day_places.dart';
import 'day_sections.dart';

/// 出示模式卡片上的一行：標籤加要給人看的文字（地址、訂房代碼、訂位代號…）
class ShowEntry {
  final String label;
  final String value;

  /// 代碼類（訂房代碼）：用最大的字顯示
  final bool isCode;

  const ShowEntry(this.label, this.value, {this.isCode = false});
}

/// 出示模式的一張卡片：一間住宿、一個景點、一段有訂位的交通或舊寫法的航班
class ShowCard {
  /// 種類：住宿、景點、交通、航班
  final String kind;
  final String title;
  final List<ShowEntry> entries;

  const ShowCard(this.kind, this.title, this.entries);
}

/// 區塊標題看起來是航班（`✈️ 航班資訊`、`Flights`）
bool isFlightHeading(String heading) {
  final h = heading.toLowerCase();
  return h.contains('航班') || h.contains('✈') || h.contains('flight');
}

final RegExp _bullet = RegExp(r'^\s*(?:[-*+]\s+(?:\[[ xX]\]\s+)?|\d+[.)]\s+)');

/// 把當天要給櫃台或司機看的資料整理成卡片：今晚住宿（和當天退房的住宿）、
/// 當天搭的有訂位的交通、當天引用的景點、寫到當天的航班。全部讀現有欄位，沒有的就不列；沒有任何資料回空清單。
List<ShowCard> buildShowCards({
  required DateTime date,
  required List<Stay> stays,
  List<Transport> transports = const [],
  required List<ListedPlace> places,
  required List<DaySection> sections,
}) {
  final day = DateTime(date.year, date.month, date.day);
  bool checksOutToday(Stay s) {
    final out = s.checkOut;
    return out != null && DateTime(out.year, out.month, out.day) == day;
  }

  final cards = <ShowCard>[];
  for (final s in stays) {
    if (!s.coversNight(date) && !checksOutToday(s)) continue;
    final name = s.name.trim();
    if (name.isEmpty) continue;
    final entries = [
      if (s.address != null && s.address!.trim().isNotEmpty)
        ShowEntry('地址', cleanLinks(s.address!)),
      if (s.confirmation != null && s.confirmation!.trim().isNotEmpty)
        ShowEntry('訂房代碼', s.confirmation!.trim(), isCode: true),
    ];
    cards.add(ShowCard('住宿', name, entries));
  }
  for (final t in transports) {
    if (!t.coversDate(date)) continue;
    final name = t.name.trim();
    if (name.isEmpty) continue;
    String point(TransportPoint p) => [
      transportTimeText(p, viewing: date),
      if (p.place != null) cleanLinks(p.place!),
    ].join(' ');
    cards.add(
      ShowCard('交通', name, [
        if (t.departure case final p?) ShowEntry('出發', point(p)),
        if (t.arrival case final p?) ShowEntry('抵達', point(p)),
        if (t.confirmation != null && t.confirmation!.trim().isNotEmpty)
          ShowEntry('訂位代號', t.confirmation!.trim(), isCode: true),
        if (t.seat != null) ShowEntry('座位', t.seat!),
        if (t.luggage != null) ShowEntry('行李', t.luggage!),
      ]),
    );
  }
  for (final p in places) {
    final address = p.view.address?.trim() ?? '';
    cards.add(
      ShowCard('景點', p.name, [
        if (address.isNotEmpty) ShowEntry('地址', address),
      ]),
    );
  }
  for (final section in sections) {
    final matched = section.matched;
    if (matched == null || !isFlightHeading(section.heading)) continue;
    final lines = [
      for (final raw in matched.split('\n'))
        if (raw.replaceFirst(_bullet, '').trim().isNotEmpty)
          raw.replaceFirst(_bullet, '').trim(),
    ];
    if (lines.isEmpty) continue;
    cards.add(
      ShowCard('航班', '航班', [for (final l in lines) ShowEntry('航班', l)]),
    );
  }
  return cards;
}

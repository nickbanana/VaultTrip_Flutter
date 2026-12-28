import '../../models/parsed_notes.dart';
import '../../models/vault_schema.dart';
import '../schema/day_body.dart';
import '../schema/transport_list.dart';

/// 行程筆記裡的一個自由文字區塊（航班、交通、住宿、備註等）在某一天的樣子
class DaySection {
  final String heading;

  /// 區塊全文
  final String text;

  /// 區塊裡寫到這一天的項目（含子項目）原文；沒有項目寫到這一天為 null
  final String? matched;

  /// 是不是代購區塊：匯出時不輸出原文（避免帶出委託人與金額），改用選項控制的代購清單
  final bool isShopping;

  const DaySection(
    this.heading,
    this.text,
    this.matched, {
    this.isShopping = false,
  });
}

/// [date] 在文字裡的常見寫法：`3/12`、`03/12`、`2027-03-12`、`2027/03/12`、`3月12日`。
/// 數字前後不能緊接其他數字（`13/12` 不算 3/12）。
RegExp dateMention(DateTime date) {
  final y = date.year;
  final m = date.month;
  final d = date.day;
  final mm = m.toString().padLeft(2, '0');
  final dd = d.toString().padLeft(2, '0');
  final forms = <String>{
    '$m/$d',
    '$mm/$dd',
    '$y-$mm-$dd',
    '$y/$mm/$dd',
    '$y/$m/$d',
    '$m月$d日',
  };
  return RegExp('(?<![0-9])(?:${forms.map(RegExp.escape).join('|')})(?![0-9])');
}

/// 日期區間：`3/12–3/15`、`3/12~15`、`2027-03-12 至 2027-03-15`、`12/30–1/2`。
/// 分隔可用 `-`、`–`、`—`、`~`、`～`、`至`、`到`；結束可省略月（同月）。
final RegExp _range = RegExp(
  r'(?<![0-9])(?:(\d{4})[-/])?(\d{1,2})[/-](\d{1,2})'
  r'[ \t]*[-–—~～至到][ \t]*'
  r'(?:(?:(\d{4})[-/])?(\d{1,2})[/-])?(\d{1,2})(?![0-9/])',
);

final RegExp _blockNumber = RegExp(r'^\d+-\d+-\d+$');

/// [text] 裡有沒有哪個日期區間涵蓋 [date]（含頭尾）。沒寫年就用 [date] 的年；
/// 結束比開始早、而且兩邊都寫了月份（`12/30–1/2`）才當作跨年。
/// 三個數字全用 `-` 連起來的（`2-3-1`）是日本地址的番地，不是區間。
bool rangeCovers(String text, DateTime date) {
  final day = DateTime(date.year, date.month, date.day);
  for (final m in _range.allMatches(text)) {
    if (_blockNumber.hasMatch(m.group(0)!)) continue;
    final sm = int.parse(m.group(2)!);
    final sd = int.parse(m.group(3)!);
    final em = m.group(5) == null ? sm : int.parse(m.group(5)!);
    final ed = int.parse(m.group(6)!);
    final startYears = m.group(1) != null
        ? [int.parse(m.group(1)!)]
        : [date.year, date.year - 1];
    for (final sy in startYears) {
      final start = DateTime(sy, sm, sd);
      if (start.month != sm || start.day != sd) continue;
      var ey = m.group(4) != null ? int.parse(m.group(4)!) : sy;
      var end = DateTime(ey, em, ed);
      if (end.month != em || end.day != ed) continue;
      if (m.group(4) == null && m.group(5) != null && end.isBefore(start)) {
        end = DateTime(ey + 1, em, ed);
      }
      if (!day.isBefore(start) && !day.isAfter(end)) return true;
    }
  }
  return false;
}

/// 區塊 [body] 裡寫到 [date] 的最上層項目（連同子項目）；沒有回 null
String? linesMentioning(String body, DateTime date) {
  final day = DayBody.parse(body);
  final mention = dateMention(date);
  final picked = <String>[];
  for (var i = 0; i < day.blocks.length; i++) {
    final block = day.blocks[i];
    if (!block.isItem || day.depthOf(i) != 0) continue;
    final end = day.unitEnd(i);
    final unit = [for (var j = i; j < end; j++) ...day.blocks[j].lines];
    final text = unit.join('\n');
    if (mention.hasMatch(text) || rangeCovers(text, date)) picked.addAll(unit);
  }
  return picked.isEmpty ? null : picked.join('\n');
}

/// [note] 的所有自由文字區塊（沒有內容的略過），依 schema 順序，標出各自寫到 [date] 的部分
List<DaySection> daySections(
  ItineraryNote note,
  VaultSchema schema,
  DateTime date,
) => [
  for (final s in schema.itinerary.sections)
    if (!s.hasItems && !s.todos)
      if (note.data[s.heading] case final String body
          when body.trim().isNotEmpty)
        DaySection(
          s.heading,
          body.trim(),
          linesMentioning(body, date),
          isShopping: s.heading == schema.itinerary.shoppingHeading,
        ),
];

/// 交通區塊裡有訂位的項目已經用卡片顯示，從 [sections] 拿掉，單日頁才不會重複列。
/// 拿掉後沒有內容的區塊不列；其餘區塊與沒有訂位的項目照舊。
List<DaySection> withoutBookedTransports(
  List<DaySection> sections,
  VaultSchema schema,
) {
  final heading = schema.itinerary.transportHeading;
  if (heading == null) return sections;
  String? strip(String? text) {
    if (text == null) return null;
    final day = DayBody.parse(text);
    final dropped = <int>{};
    for (var i = 0; i < day.blocks.length; i++) {
      if (!day.blocks[i].isItem || day.depthOf(i) != 0) continue;
      final end = day.unitEnd(i);
      final unit = [for (var j = i; j < end; j++) ...day.blocks[j].lines];
      if (transportsOfSection(unit.join('\n')).any((t) => t.isBooked)) {
        dropped.addAll([for (var j = i; j < end; j++) j]);
      }
    }
    if (dropped.isEmpty) return text;
    return [
      for (var i = 0; i < day.blocks.length; i++)
        if (!dropped.contains(i)) ...day.blocks[i].lines,
    ].join('\n').trim();
  }

  return [
    for (final s in sections)
      if (s.heading != heading)
        s
      else if (strip(s.text) case final text? when text.isNotEmpty)
        DaySection(s.heading, text, switch (strip(s.matched)) {
          final m? when m.isNotEmpty => m,
          _ => null,
        }, isShopping: s.isShopping),
  ];
}

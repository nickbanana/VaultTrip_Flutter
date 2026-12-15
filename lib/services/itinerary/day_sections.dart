import '../../models/parsed_notes.dart';
import '../../models/vault_schema.dart';
import '../schema/day_body.dart';

/// 行程筆記裡的一個自由文字區塊（航班、交通、住宿、備註等）在某一天的樣子
class DaySection {
  final String heading;

  /// 區塊全文
  final String text;

  /// 區塊裡寫到這一天的項目（含子項目）原文；沒有項目寫到這一天為 null
  final String? matched;

  const DaySection(this.heading, this.text, this.matched);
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
    if (mention.hasMatch(unit.join('\n'))) picked.addAll(unit);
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
        DaySection(s.heading, body.trim(), linesMentioning(body, date)),
];

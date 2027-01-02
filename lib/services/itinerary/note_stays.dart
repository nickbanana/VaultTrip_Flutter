import '../../models/parsed_notes.dart';
import '../../models/vault_schema.dart';
import '../schema/day_body.dart';
import '../schema/stay_list.dart';
import 'day_sections.dart';

/// 某份行程筆記裡的一筆住宿
class NoteStay {
  final ItineraryNote note;
  final Stay stay;
  const NoteStay(this.note, this.stay);
}

/// 所有行程筆記的住宿（依筆記與原文順序）。schema 沒有住宿區塊就沒有住宿。
List<NoteStay> collectStays(Iterable<ItineraryNote> notes, VaultSchema schema) {
  final heading = schema.itinerary.stayHeading;
  if (heading == null) return const [];
  return [
    for (final note in notes)
      if (note.data[heading] case final String body)
        for (final stay in staysOfSection(body)) NoteStay(note, stay),
  ];
}

/// [date] 這一晚的住宿
List<NoteStay> staysOnNight(Iterable<NoteStay> stays, DateTime date) => [
  for (final s in stays)
    if (s.stay.coversNight(date)) s,
];

/// 每份檔案都重複寫的同一間住宿只留一筆：名稱、入住、退房都相同才算同一筆，
/// 其他欄位取有寫的那邊；兩邊都寫但不一樣就不合併，兩筆都留著給人判斷。
List<NoteStay> uniqueStays(Iterable<NoteStay> stays) {
  final result = <NoteStay>[];
  for (final s in stays) {
    var merged = false;
    for (final (i, kept) in result.indexed) {
      final stay = _merge(kept.stay, s.stay);
      if (stay == null) continue;
      result[i] = NoteStay(kept.note, stay);
      merged = true;
      break;
    }
    if (!merged) result.add(s);
  }
  return result;
}

/// 兩筆是同一間、欄位也不衝突時合成一筆，否則 null
Stay? _merge(Stay a, Stay b) {
  if (a.name.trim() != b.name.trim() ||
      a.checkIn != b.checkIn ||
      a.checkInHasTime != b.checkInHasTime ||
      a.checkOut != b.checkOut ||
      a.checkOutHasTime != b.checkOutHasTime) {
    return null;
  }
  bool clash(Object? x, Object? y) => x != null && y != null && x != y;
  final sameCancel =
      a.cancelBy == b.cancelBy &&
      a.cancelByHasTime == b.cancelByHasTime &&
      a.cancelZone == b.cancelZone;
  if (clash(a.address, b.address) ||
      clash(a.confirmation, b.confirmation) ||
      (a.cancelBy != null && b.cancelBy != null && !sameCancel)) {
    return null;
  }
  final cancel = a.cancelBy != null ? a : b;
  return Stay(
    name: a.name,
    text: a.text,
    linkedName: a.linkedName ?? b.linkedName,
    checkIn: a.checkIn,
    checkInHasTime: a.checkInHasTime,
    checkOut: a.checkOut,
    checkOutHasTime: a.checkOutHasTime,
    address: a.address ?? b.address,
    confirmation: a.confirmation ?? b.confirmation,
    cancelBy: cancel.cancelBy,
    cancelByHasTime: cancel.cancelByHasTime,
    cancelZone: cancel.cancelZone,
    notes: {...a.notes, ...b.notes}.toList(),
  );
}

/// 匯出用：[own]（這份筆記的區塊）加上寫在別份筆記、[date] 這一晚或當天退房的住宿。
/// 這份筆記已經寫了的不重複。[mentionedOnly] 只加寫到這一天的（入住或退房當天），
/// 整份行程匯出時才不會每一晚都重複一次。
List<DaySection> withOtherStays(
  List<DaySection> own,
  List<ItineraryNote> notes,
  VaultSchema schema,
  DateTime date, {
  bool mentionedOnly = false,
}) {
  final heading = schema.itinerary.stayHeading;
  if (heading == null || notes.isEmpty) return own;
  final current = notes.first;
  final known = collectStays([current], schema);
  final day = DateTime(date.year, date.month, date.day);
  final extra = <String>[];
  for (final note in notes.skip(1)) {
    final text = note.data[heading];
    if (text is! String) continue;
    final body = DayBody.parse(text);
    for (final i in body.topLevelStarts) {
      if (!body.blocks[i].isItem) continue;
      final unit = body.unitLines(i).join('\n');
      final stay = staysOfSection(unit).firstOrNull;
      if (stay == null) continue;
      final out = stay.checkOut;
      final related = mentionedOnly
          ? linesMentioning(unit, date) != null
          : stay.coversNight(date) ||
                (out != null && DateTime(out.year, out.month, out.day) == day);
      if (!related || known.any((k) => _merge(k.stay, stay) != null)) continue;
      known.add(NoteStay(note, stay));
      extra.add(unit);
    }
  }
  if (extra.isEmpty) return own;
  final added = extra.join('\n');
  if (!own.any((s) => s.heading == heading)) {
    return [...own, DaySection(heading, added, added)];
  }
  return [
    for (final s in own)
      s.heading != heading
          ? s
          : DaySection(
              heading,
              '${s.text}\n$added',
              s.matched != null
                  ? '${s.matched}\n$added'
                  : (mentionedOnly ? added : null),
            ),
  ];
}

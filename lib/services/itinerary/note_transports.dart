import '../../models/parsed_notes.dart';
import '../../models/vault_schema.dart';
import '../schema/transport_list.dart';

/// 某份行程筆記裡的一筆有訂位的交通
class NoteTransport {
  final ItineraryNote note;
  final Transport transport;
  const NoteTransport(this.note, this.transport);
}

/// 所有行程筆記裡有訂位的交通（依筆記與原文順序）。schema 沒有交通區塊就沒有交通。
List<NoteTransport> collectTransports(
  Iterable<ItineraryNote> notes,
  VaultSchema schema,
) {
  final heading = schema.itinerary.transportHeading;
  if (heading == null) return const [];
  return [
    for (final note in notes)
      if (note.data[heading] case final String body)
        for (final t in transportsOfSection(body))
          if (t.isBooked) NoteTransport(note, t),
  ];
}

/// [date] 這一天搭乘的交通，依出發時間排（只有日期、沒寫時間的排在前面）
List<NoteTransport> transportsOnDay(
  Iterable<NoteTransport> transports,
  DateTime date,
) {
  final list = [
    for (final t in transports)
      if (t.transport.coversDate(date)) t,
  ];
  DateTime key(NoteTransport t) =>
      (t.transport.departure ?? t.transport.arrival)!.at;
  list.sort((a, b) => key(a).compareTo(key(b)));
  return list;
}

/// 每份檔案都重複寫的同一段交通只留一筆：名稱、出發、抵達都相同才算同一筆，
/// 其他欄位取有寫的那邊；兩邊都寫但不一樣就不合併，兩筆都留著給人判斷。
List<NoteTransport> uniqueTransports(Iterable<NoteTransport> transports) {
  final result = <NoteTransport>[];
  for (final t in transports) {
    var merged = false;
    for (final (i, kept) in result.indexed) {
      final merge = _merge(kept.transport, t.transport);
      if (merge == null) continue;
      result[i] = NoteTransport(kept.note, merge);
      merged = true;
      break;
    }
    if (!merged) result.add(t);
  }
  return result;
}

Transport? _merge(Transport a, Transport b) {
  if (a.name.trim() != b.name.trim() ||
      a.departure != b.departure ||
      a.arrival != b.arrival) {
    return null;
  }
  bool clash(Object? x, Object? y) => x != null && y != null && x != y;
  if (clash(a.confirmation, b.confirmation) ||
      clash(a.seat, b.seat) ||
      clash(a.luggage, b.luggage)) {
    return null;
  }
  return Transport(
    name: a.name,
    linkedName: a.linkedName ?? b.linkedName,
    departure: a.departure,
    arrival: a.arrival,
    confirmation: a.confirmation ?? b.confirmation,
    seat: a.seat ?? b.seat,
    luggage: a.luggage ?? b.luggage,
    notes: {...a.notes, ...b.notes}.toList(),
  );
}

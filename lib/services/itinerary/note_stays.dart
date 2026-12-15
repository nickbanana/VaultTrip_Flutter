import '../../models/parsed_notes.dart';
import '../../models/vault_schema.dart';
import '../schema/stay_list.dart';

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

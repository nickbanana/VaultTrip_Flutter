import '../../models/parsed_notes.dart';

/// 旅途的所有行程筆記，[current] 排最前面、並用它的內容（畫面上可能比 [notes] 新）
List<ItineraryNote> tripNotesWith(
  Iterable<ParsedNote> notes,
  ItineraryNote current,
) => [
  current,
  for (final n in notes)
    if (n is ItineraryNote && n.filePath != current.filePath) n,
];

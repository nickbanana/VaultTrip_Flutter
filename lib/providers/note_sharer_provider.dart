import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_trip/services/share/note_sharer.dart';

final noteSharerProvider = Provider<NoteSharer>(
  (ref) => const SharePlusNoteSharer(),
);

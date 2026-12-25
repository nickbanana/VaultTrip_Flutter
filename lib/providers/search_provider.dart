import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/services/search/search_index.dart';
import 'package:vault_trip/utils/background.dart';

/// 全域搜尋用的條目；筆記重新解析後自動重建，在背景 isolate 建立
final searchIndexProvider = FutureProvider<List<SearchEntry>>((ref) async {
  final notes = await ref.watch(parsedNotesProvider.future);
  final schema = ref.watch(activeSchemaProvider);
  if (schema == null) return const [];
  return runInBackground(buildSearchIndex, (
    notes: notes.notes,
    schema: schema,
  ));
});

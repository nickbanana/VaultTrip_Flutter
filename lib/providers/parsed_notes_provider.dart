import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/providers/all_vault_files_provider.dart';
import 'package:vault_trip/providers/diagnostics_provider.dart';
import 'package:vault_trip/providers/note_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/services/storage/vault_storage.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';
import 'package:vault_trip/services/schema/template_file_detector.dart';

class ParsedNotesState {
  final bool isLoading;
  final List<ParsedNote> notes;
  const ParsedNotesState({this.isLoading = true, this.notes = const []});

  ParsedNotesState copyWith({bool? isLoading, List<ParsedNote>? notes}) {
    return ParsedNotesState(
      isLoading: isLoading ?? this.isLoading,
      notes: notes ?? this.notes,
    );
  }
}

/// 在背景 isolate 解析所有筆記。檔案已經在主 isolate 透過儲存層讀好，
/// 這裡只處理文字（儲存實作可能需要主 isolate 才能使用）。
Future<List<ParsedNote>> parseAllNotesInIsolate(
  Map<String, dynamic> args,
) async {
  final contents = args['contents'] as Map<String, String>;
  final parser = SchemaParser(args['schema'] as VaultSchema); // 在 Isolate 中建立
  final templateMarkers = args['templateMarkers'] as Set<String>;
  const detector = TemplateFileDetector();
  final List<ParsedNote> parsedNotes = [];
  for (final entry in contents.entries) {
    if (detector.looksLikeTemplate(entry.value, templateMarkers)) {
      continue; // 舊版模板檔不是旅途內容
    }
    parsedNotes.add(parser.parse(filePath: entry.key, content: entry.value));
  }
  return parsedNotes;
}

class ParsedNotesNotifier extends AsyncNotifier<ParsedNotesState> {
  @override
  Future<ParsedNotesState> build() async {
    final diagnostics = ref.read(diagnosticsLogProvider);
    final total = Stopwatch()..start();
    final allFiles = await ref.watch(allVaultFilesProvider.future);
    final schemaStatus = await ref.watch(schemaStatusProvider.future);
    final storage = await ref.watch(vaultStorageProvider.future);

    final listMs = total.elapsedMilliseconds;

    // 在主 isolate 讀檔；掃描到讀取之間檔案被刪除（例如同步工具）就略過
    final contents = <String, String>{};
    await Future.wait([
      for (final path in allFiles.where((f) => f.endsWith('.md')))
        () async {
          try {
            contents[path] = await storage.readString(path);
          } on VaultStorageException catch (e) {
            if (!e.isNotFound) rethrow;
          }
        }(),
    ]);

    final readMs = total.elapsedMilliseconds - listMs;

    final parsedNotes = await compute(parseAllNotesInIsolate, {
      'contents': contents,
      'schema': schemaStatus.schema,
      'templateMarkers': const TemplateFileDetector().markersOf(
        schemaStatus.schema,
      ),
    });
    if (diagnostics.perfActive) {
      final parseMs = total.elapsedMilliseconds - listMs - readMs;
      diagnostics.perf(
        '重新解析 ${contents.length} 檔：取得清單與 schema ${listMs}ms、'
        '讀檔 ${readMs}ms、解析 ${parseMs}ms、合計 ${total.elapsedMilliseconds}ms',
      );
    }
    return ParsedNotesState(isLoading: false, notes: parsedNotes);
  }

  Future<void> updateNotes() async {
    ref.read(diagnosticsLogProvider).log('updateNotes：重新整理旅途資料夾');
    // 重掃檔案清單（連結索引依賴它，會跟著更新），否則同步進來的新增、刪除不會反映
    ref.invalidate(allVaultFilesProvider);
    ref.invalidate(noteContentProvider);
    ref.invalidateSelf();
    await future;
  }
}

final parsedNotesProvider =
    AsyncNotifierProvider<ParsedNotesNotifier, ParsedNotesState>(
      ParsedNotesNotifier.new,
    );

/// 依檔案的絕對路徑取得已解析的筆記；模板、非 markdown 等未解析的檔案回傳 null
final noteByPathProvider = FutureProvider.family<ParsedNote?, String>((
  ref,
  filePath,
) async {
  final state = await ref.watch(parsedNotesProvider.future);
  return state.notes.where((note) => note.filePath == filePath).firstOrNull;
});

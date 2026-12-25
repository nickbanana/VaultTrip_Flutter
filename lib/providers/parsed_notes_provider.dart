import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/providers/all_vault_files_provider.dart';
import 'package:vault_trip/providers/diagnostics_provider.dart';
import 'package:vault_trip/providers/note_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/services/storage/vault_storage.dart';
import 'package:vault_trip/utils/background.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';
import 'package:vault_trip/services/schema/template_file_detector.dart';

class ParsedNotesState {
  final bool isLoading;
  final List<ParsedNote> notes;

  /// 讀不出來而略過的筆記（路徑），例如不是 UTF-8 的檔案；首頁會列出來
  final List<String> unreadable;
  const ParsedNotesState({
    this.isLoading = true,
    this.notes = const [],
    this.unreadable = const [],
  });

  ParsedNotesState copyWith({bool? isLoading, List<ParsedNote>? notes}) {
    return ParsedNotesState(
      isLoading: isLoading ?? this.isLoading,
      notes: notes ?? this.notes,
      unreadable: unreadable,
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

/// 上次讀到的檔案內容與當時的修改時間、大小
class _CachedFile {
  final int modifiedMs;
  final int size;
  final int readAtMs;
  final String content;
  const _CachedFile(this.modifiedMs, this.size, this.readAtMs, this.content);
}

/// 修改時間離讀檔時間這麼近（毫秒）的檔案不信任快取：有些儲存的時間解析度只到秒，
/// 同一瞬間再改一次（例如勾選又取消勾選，大小相同）會看不出來。
const int _cacheTrustMarginMs = 2000;

class ParsedNotesNotifier extends AsyncNotifier<ParsedNotesState> {
  // 同一個 Notifier 實例在 invalidateSelf 後會重新 build，快取因此留著
  final Map<String, _CachedFile> _cache = {};
  Object? _cacheStorage;

  @override
  Future<ParsedNotesState> build() async {
    final diagnostics = ref.read(diagnosticsLogProvider);
    final total = Stopwatch()..start();
    final allFiles = await ref.watch(allVaultEntriesProvider.future);
    final schemaStatus = await ref.watch(schemaStatusProvider.future);
    final storage = await ref.watch(vaultStorageProvider.future);

    final listMs = total.elapsedMilliseconds;

    // 換了旅途資料夾就丟掉快取
    if (!identical(_cacheStorage, storage)) {
      _cache.clear();
      _cacheStorage = storage;
    }

    // 在主 isolate 讀檔；修改時間與大小都沒變的檔案沿用上次的內容，只讀有變動的。
    // 掃描到讀取之間檔案被刪除（例如同步工具）就略過；個別檔案讀不出來（例如不是
    // UTF-8）也略過並記下來，全部都讀不出來才當成錯誤
    final contents = <String, String>{};
    final unreadable = <String, VaultStorageException>{};
    var reused = 0;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final toRead = <VaultEntry>[];
    for (final entry in allFiles.where((f) => f.path.endsWith('.md'))) {
      final cached = _cache[entry.path];
      if (cached != null &&
          entry.modifiedMs != null &&
          entry.size != null &&
          cached.modifiedMs == entry.modifiedMs &&
          cached.size == entry.size &&
          entry.modifiedMs! < cached.readAtMs - _cacheTrustMarginMs) {
        contents[entry.path] = cached.content;
        reused++;
      } else {
        toRead.add(entry);
      }
    }
    await Future.wait([
      for (final entry in toRead)
        () async {
          try {
            final text = await storage.readString(entry.path);
            contents[entry.path] = text;
            if (entry.modifiedMs != null && entry.size != null) {
              _cache[entry.path] = _CachedFile(
                entry.modifiedMs!,
                entry.size!,
                nowMs,
                text,
              );
            }
          } on VaultStorageException catch (e) {
            _cache.remove(entry.path);
            if (!e.isNotFound) unreadable[entry.path] = e;
          }
        }(),
    ]);
    if (contents.isEmpty && unreadable.isNotEmpty) {
      throw unreadable.values.first;
    }
    for (final e in unreadable.values) {
      debugPrint('略過讀不出來的筆記：$e');
    }
    // 已不存在的檔案不留快取
    _cache.removeWhere((path, _) => !contents.containsKey(path));

    final readMs = total.elapsedMilliseconds - listMs;

    final parsedNotes = await runInBackground(parseAllNotesInIsolate, {
      'contents': contents,
      'schema': schemaStatus.schema,
      'templateMarkers': const TemplateFileDetector().markersOf(
        schemaStatus.schema,
      ),
    });
    if (diagnostics.perfActive) {
      final parseMs = total.elapsedMilliseconds - listMs - readMs;
      diagnostics.perf(
        '重新解析 ${contents.length} 檔（重讀 ${toRead.length}、沿用 $reused）：取得清單與 schema ${listMs}ms、'
        '讀檔 ${readMs}ms、解析 ${parseMs}ms、合計 ${total.elapsedMilliseconds}ms',
      );
    }
    return ParsedNotesState(
      isLoading: false,
      notes: parsedNotes,
      unreadable: unreadable.keys.toList()..sort(),
    );
  }

  Future<void> updateNotes() async {
    ref.read(diagnosticsLogProvider).log('updateNotes：重新整理旅途資料夾');
    // 重掃檔案清單（連結索引依賴它，會跟著更新），否則同步進來的新增、刪除不會反映
    ref.invalidate(allVaultEntriesProvider);
    // schema.yml 也可能在 App 外改過
    ref.invalidate(schemaStatusProvider);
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

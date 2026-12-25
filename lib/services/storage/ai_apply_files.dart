import '../ai/ai_apply.dart';
import '../ai/ai_diff.dart';
import 'migration_backup.dart';
import 'place_editor.dart';
import 'vault_storage.dart';

/// 畫面顯示之後檔案變了；什麼都還沒寫
class AiApplyOutdated implements Exception {
  final List<String> paths;
  const AiApplyOutdated(this.paths);

  @override
  String toString() => '筆記剛被修改：${paths.join('、')}';
}

/// 寫到一半失敗：[written] 已經寫好，[remaining] 還沒寫
class AiApplyInterrupted implements Exception {
  final List<String> written, remaining;

  /// 原檔的備份；只建立新檔案時沒有備份，為 null
  final String? backupFolder;
  final Object cause;
  const AiApplyInterrupted({
    required this.written,
    required this.remaining,
    required this.backupFolder,
    required this.cause,
  });

  @override
  String toString() => '寫入沒有完成：$cause';
}

/// 把 [files] 寫進旅途資料夾。[before] 是算出結果時各檔案的內容。
///
/// 先重讀確認都沒變（有變就丟 [AiApplyOutdated]，什麼都不寫），備份要改的檔案，
/// 再依序寫：新檔案、有新增內容的、只有刪除的。中途失敗時寧可重複，也不要遺失。
Future<void> writeAiFiles({
  required VaultStorage storage,
  required Map<String, String> before,
  required AiFiles files,
  DateTime? now,
}) async {
  final outdated = [
    for (final path in files.updated.keys)
      if (await storage.readStringIfExists(path) != before[path]) path,
    for (final path in files.created.keys)
      if (await storage.exists(path)) path,
  ];
  if (outdated.isNotEmpty) throw AiApplyOutdated(outdated);

  final backup = files.updated.isEmpty
      ? null
      : await backupFiles(storage, files.updated.keys.toList(), now: now);

  bool adds(String path) => diffLines(
    before[path]!,
    files.updated[path]!,
  ).any((d) => d.kind == AiDiffKind.added);
  final adding = files.updated.keys.where(adds).toSet();
  final order = [
    ...files.created.keys,
    ...adding,
    ...files.updated.keys.where((path) => !adding.contains(path)),
  ];
  for (var i = 0; i < order.length; i++) {
    final path = order[i];
    try {
      final created = files.created[path];
      if (created != null) {
        if (!await storage.createIfMissing(path, created)) {
          throw const VaultEditConflict();
        }
      } else {
        await editTextFile(
          storage: storage,
          path: path,
          transform: (content) => content == before[path]
              ? files.updated[path]!
              : throw const VaultEditConflict(),
        );
      }
    } catch (e) {
      throw AiApplyInterrupted(
        written: order.sublist(0, i),
        remaining: order.sublist(i),
        backupFolder: backup,
        cause: e,
      );
    }
  }
}

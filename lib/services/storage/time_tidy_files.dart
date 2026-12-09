import '../../models/vault_schema.dart';
import '../schema/time_tidy.dart';
import 'migration_backup.dart';
import 'place_editor.dart';
import 'vault_storage.dart';

/// 一份行程筆記裡要整理的時間
class TimeTidyFile {
  final String path;
  final String title;
  final List<TimeTidyChange> changes;
  const TimeTidyFile({
    required this.path,
    required this.title,
    required this.changes,
  });
}

/// 整理的結果
class TimeTidyOutcome {
  /// 已整理的行數與份數
  final int lines, files;

  /// 備份資料夾；沒有任何東西要寫時為 null
  final String? backup;

  /// 寫入失敗的檔案（路徑 → 原因）。其他份已經寫好，不會回復。
  final Map<String, String> failed;

  const TimeTidyOutcome({
    required this.lines,
    required this.files,
    required this.backup,
    this.failed = const {},
  });
}

/// 掃描 [notes]（路徑與標題）裡需要整理的時間；沒有要整理的檔案不列。
/// 檔案掃描到讀取之間被刪除（例如同步工具）就略過。
Future<List<TimeTidyFile>> scanTimeTidies({
  required VaultStorage storage,
  required List<({String path, String title})> notes,
  required VaultSchema schema,
}) async {
  final files = <TimeTidyFile>[];
  for (final note in notes) {
    final String content;
    try {
      content = await storage.readString(note.path);
    } on VaultStorageException catch (e) {
      if (e.isNotFound) continue;
      rethrow;
    }
    final changes = findTimeTidies(content, schema);
    if (changes.isNotEmpty) {
      files.add(
        TimeTidyFile(path: note.path, title: note.title, changes: changes),
      );
    }
  }
  return files;
}

/// 套用 [files]（已經是使用者選好的行）。
///
/// 1. 先對每份檔案試算：有一行對不上（檔案被改過）就丟 [TimeTidyChangedException]，
///    什麼都不改、不留備份。
/// 2. 把所有要改的原檔一次備份到隱藏資料夾。
/// 3. 逐份寫入（有修改時間與大小檢查）；某一份失敗不影響已寫好的，記在 [TimeTidyOutcome.failed]。
Future<TimeTidyOutcome> applyTimeTidyFiles({
  required VaultStorage storage,
  required List<TimeTidyFile> files,
  required VaultSchema schema,
}) async {
  final todo = [
    for (final file in files)
      if (file.changes.isNotEmpty) file,
  ];
  if (todo.isEmpty) {
    return const TimeTidyOutcome(lines: 0, files: 0, backup: null);
  }
  for (final file in todo) {
    applyTimeTidies(
      content: await storage.readString(file.path),
      schema: schema,
      changes: file.changes,
    );
  }
  final backup = await backupFiles(storage, [for (final f in todo) f.path]);
  var lines = 0;
  var written = 0;
  final failed = <String, String>{};
  for (final file in todo) {
    try {
      await editTextFile(
        storage: storage,
        path: file.path,
        transform: (content) => applyTimeTidies(
          content: content,
          schema: schema,
          changes: file.changes,
        ),
      );
      lines += file.changes.length;
      written++;
    } on TimeTidyChangedException catch (e) {
      failed[file.path] = '$e';
    } on VaultEditConflict catch (e) {
      failed[file.path] = '$e';
    } on VaultStorageException catch (e) {
      failed[file.path] = e.message;
    }
  }
  return TimeTidyOutcome(
    lines: lines,
    files: written,
    backup: backup,
    failed: failed,
  );
}

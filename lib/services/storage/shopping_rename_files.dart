import 'package:vault_trip/services/diagnostics/error_log.dart';
import '../../models/vault_schema.dart';
import '../itinerary/shopping_migration.dart';
import 'migration_backup.dart';
import 'place_editor.dart';
import 'vault_storage.dart';

/// 一份有舊欄位名稱的筆記
class ShoppingRenameFile {
  final String path;
  final String title;

  /// 要改的行數
  final int count;
  const ShoppingRenameFile({
    required this.path,
    required this.title,
    required this.count,
  });
}

/// 套用前發現檔案和預覽時不一樣（被其他程式改過）
class ShoppingRenameChangedException implements Exception {
  const ShoppingRenameChangedException();

  @override
  String toString() => '筆記內容已變更（可能被其他程式改過），請重新掃描';
}

/// 遷移的結果
class ShoppingRenameOutcome {
  final int lines, files;

  /// 備份資料夾
  final String backup;

  /// 寫入失敗的檔案（路徑 → 原因）。其他份已經寫好，不會回復。
  final Map<String, String> failed;

  const ShoppingRenameOutcome({
    required this.lines,
    required this.files,
    required this.backup,
    this.failed = const {},
  });
}

/// 掃描 [notes]（路徑與標題）裡還用舊欄位名稱的代購項目；沒有的檔案不列。
/// 檔案掃描到讀取之間被刪除（例如同步工具）就略過。
Future<List<ShoppingRenameFile>> scanShoppingRename({
  required VaultStorage storage,
  required List<({String path, String title})> notes,
  required VaultSchema schema,
}) async {
  final files = <ShoppingRenameFile>[];
  for (final note in notes) {
    final content = await storage.readStringIfExists(note.path);
    if (content == null) continue;
    final result = renameShoppingFieldsInNote(content, schema);
    if (result.count > 0) {
      files.add(
        ShoppingRenameFile(
          path: note.path,
          title: note.title,
          count: result.count,
        ),
      );
    }
  }
  return files;
}

/// 套用 [files]：先對每份試算（行數和預覽不同就丟 [ShoppingRenameChangedException]，
/// 什麼都不改、不留備份），再一次備份要改的原檔，最後逐份寫入；某一份失敗不影響已寫好的。
Future<ShoppingRenameOutcome> applyShoppingRename({
  required VaultStorage storage,
  required List<ShoppingRenameFile> files,
  required VaultSchema schema,
}) async {
  String rename(String content, ShoppingRenameFile file) {
    final result = renameShoppingFieldsInNote(content, schema);
    if (result.count != file.count) {
      throw const ShoppingRenameChangedException();
    }
    return result.content;
  }

  for (final file in files) {
    rename(await storage.readString(file.path), file);
  }
  final backup = await backupFiles(storage, [for (final f in files) f.path]);
  var lines = 0;
  var written = 0;
  final failed = <String, String>{};
  for (final file in files) {
    try {
      await editTextFile(
        storage: storage,
        path: file.path,
        transform: (content) => rename(content, file),
      );
      lines += file.count;
      written++;
    } on ShoppingRenameChangedException catch (e) {
      recordError(e);
      failed[file.path] = '$e';
    } on VaultEditConflict catch (e) {
      recordError(e);
      failed[file.path] = '$e';
    } on VaultStorageException catch (e) {
      recordError(e);
      failed[file.path] = e.message;
    }
  }
  return ShoppingRenameOutcome(
    lines: lines,
    files: written,
    backup: backup,
    failed: failed,
  );
}

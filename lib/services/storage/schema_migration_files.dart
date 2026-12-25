import '../../models/vault_schema.dart';
import '../schema/schema_change.dart';
import '../schema/schema_migration.dart';
import '../schema/schema_parser.dart';
import 'migration_backup.dart';
import 'place_editor.dart';
import 'vault_storage.dart';

/// 一份要跟著 schema 改寫的筆記
class SchemaMigrationFile {
  final String path;
  final String title;
  final SchemaMigrationCount count;
  const SchemaMigrationFile({
    required this.path,
    required this.title,
    required this.count,
  });
}

/// 套用前發現檔案和預覽時不一樣（被其他程式改過）
class SchemaMigrationChangedException implements Exception {
  const SchemaMigrationChangedException();

  @override
  String toString() => '筆記內容已變更（可能被其他程式改過），請重新開啟遷移';
}

/// 遷移的結果
class SchemaMigrationOutcome {
  final int files, sections, fields;

  /// 備份資料夾；沒有任何東西要寫時為 null
  final String? backup;

  /// 寫入失敗的檔案（路徑 → 原因）。其他份已經寫好，不會回復。
  final Map<String, String> failed;

  const SchemaMigrationOutcome({
    required this.files,
    required this.sections,
    required this.fields,
    required this.backup,
    this.failed = const {},
  });
}

/// 掃描 [paths] 裡需要跟著改的筆記；沒有要改的不列。
/// 檔案掃描到讀取之間被刪除（例如同步工具）就略過；讀不出來的交給 [onUnreadable]。
Future<List<SchemaMigrationFile>> scanSchemaMigration({
  required VaultStorage storage,
  required List<String> paths,
  required VaultSchema oldSchema,
  required List<SchemaRename> renames,
  required void Function(String path) onUnreadable,
}) async {
  final files = <SchemaMigrationFile>[];
  for (final path in paths) {
    final String content;
    try {
      content = await storage.readString(path);
    } on VaultStorageException catch (e) {
      if (!e.isNotFound) onUnreadable(path);
      continue;
    }
    final result = migrateNoteText(
      content,
      oldSchema: oldSchema,
      renames: renames,
    );
    if (result.text == content) continue;
    files.add(
      SchemaMigrationFile(
        path: path,
        title: SchemaParser.parseTitle(content, path.split('/').last),
        count: result.count,
      ),
    );
  }
  return files;
}

/// 套用 [files]。先對每份檔案試算（結果和預覽不同就丟
/// [SchemaMigrationChangedException]，什麼都不改、不留備份），再一次備份所有
/// 要改的原檔，最後逐份寫入（有修改時間與大小檢查）；某一份失敗不影響已寫好的。
Future<SchemaMigrationOutcome> applySchemaMigration({
  required VaultStorage storage,
  required List<SchemaMigrationFile> files,
  required VaultSchema oldSchema,
  required List<SchemaRename> renames,
}) async {
  if (files.isEmpty) {
    return const SchemaMigrationOutcome(
      files: 0,
      sections: 0,
      fields: 0,
      backup: null,
    );
  }
  String migrate(String content, SchemaMigrationFile file) {
    final result = migrateNoteText(
      content,
      oldSchema: oldSchema,
      renames: renames,
    );
    if (result.count != file.count) {
      throw const SchemaMigrationChangedException();
    }
    return result.text;
  }

  for (final file in files) {
    migrate(await storage.readString(file.path), file);
  }
  final backup = await backupFiles(storage, [for (final f in files) f.path]);
  var written = 0, sections = 0, fields = 0;
  final failed = <String, String>{};
  for (final file in files) {
    try {
      await editTextFile(
        storage: storage,
        path: file.path,
        transform: (content) => migrate(content, file),
      );
      written++;
      sections += file.count.sections;
      fields += file.count.fields;
    } on SchemaMigrationChangedException catch (e) {
      failed[file.path] = '$e';
    } on VaultEditConflict catch (e) {
      failed[file.path] = '$e';
    } on VaultStorageException catch (e) {
      failed[file.path] = e.message;
    }
  }
  return SchemaMigrationOutcome(
    files: written,
    sections: sections,
    fields: fields,
    backup: backup,
    failed: failed,
  );
}

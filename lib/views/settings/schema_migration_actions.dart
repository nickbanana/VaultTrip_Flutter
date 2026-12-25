import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/providers/all_vault_files_provider.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/services/schema/schema_change.dart';
import 'package:vault_trip/services/storage/schema_migration_files.dart';
import 'package:vault_trip/services/storage/vault_storage.dart';
import 'package:vault_trip/views/itinerary/day_item_actions.dart'
    show reloadParsedNotes, showDayEditError;

/// 存了 schema 之後，視情況讓既有筆記跟上：
/// 區塊或欄位改名，要把筆記裡的標題與欄位標籤一起改；刪除、改型別這類沒辦法
/// 自動搬的，只提醒。一律由使用者確認：比對 → 提示 → 備份原檔 → 一次寫入。
class SchemaMigrationActions {
  final WidgetRef ref;
  const SchemaMigrationActions(this.ref);

  /// 回傳使用者是否選了「遷移」並已執行。對筆記沒有影響時不打擾。
  Future<bool> offerAfterSchemaChange(
    BuildContext context, {
    required VaultSchema before,
    required VaultSchema after,
  }) async {
    var impact = diffSchemas(before, after);
    if (impact.isEmpty) return false;
    final messenger = ScaffoldMessenger.of(context);

    var files = const <SchemaMigrationFile>[];
    final unreadable = <String>[];
    late final VaultStorage storage;
    try {
      storage = await ref.read(vaultStorageProvider.future);
      if (impact.renames.isNotEmpty) {
        final paths = await ref.read(allVaultFilesProvider.future);
        files = await scanSchemaMigration(
          storage: storage,
          paths: [
            for (final p in paths)
              if (p.endsWith('.md')) p,
          ],
          oldSchema: before,
          renames: impact.renames,
          onUnreadable: unreadable.add,
        );
      }
    } catch (e) {
      // 剛存好的 schema 不受影響，但要讓使用者知道筆記還是舊寫法
      showDayEditError(messenger, e, 'schema 已更新，但無法檢查既有筆記');
      return false;
    }
    if (unreadable.isNotEmpty) {
      impact = SchemaImpact(
        renames: impact.renames,
        warnings: [...impact.warnings, '這些筆記讀不出來，沒有檢查：${unreadable.join('、')}'],
      );
    }
    if ((files.isEmpty && impact.warnings.isEmpty) || !context.mounted) {
      return false;
    }

    final yes = await showDialog<bool>(
      context: context,
      builder: (_) => _MigrationDialog(files: files, impact: impact),
    );
    if (yes != true || files.isEmpty) return false;

    try {
      final outcome = await applySchemaMigration(
        storage: storage,
        files: files,
        oldSchema: before,
        renames: impact.renames,
      );
      await reloadParsedNotes(ref);
      final failed = outcome.failed.isEmpty
          ? ''
          : '；${outcome.failed.length} 份筆記寫入失敗（${outcome.failed.values.first}）';
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              '已更新 ${outcome.files} 份筆記，原檔備份在 ${outcome.backup}$failed',
            ),
          ),
        );
      return true;
    } on SchemaMigrationChangedException catch (e) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('$e')));
    } catch (e) {
      showDayEditError(messenger, e, '遷移失敗');
    }
    return false;
  }
}

String describeRename(SchemaRename r) => switch (r) {
  SectionRenamed() => '區塊標題：${r.from} → ${r.to}',
  FieldRenamed() => '景點欄位：${r.from} → ${r.to}',
};

class _MigrationDialog extends StatelessWidget {
  final List<SchemaMigrationFile> files;
  final SchemaImpact impact;
  const _MigrationDialog({required this.files, required this.impact});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final canMigrate = files.isNotEmpty;
    return AlertDialog(
      title: Text(canMigrate ? '讓既有筆記跟上新的 schema？' : 'schema 的改動會影響既有筆記'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (canMigrate) ...[
              const Text('筆記裡還是舊的寫法，不改的話 App 會認不得。要一起改成：'),
              const SizedBox(height: 4),
              for (final r in impact.renames) Text('• ${describeRename(r)}'),
              const SizedBox(height: 12),
              Text(
                '會修改 ${files.length} 份筆記：',
                style: theme.textTheme.titleSmall,
              ),
              for (final f in files)
                Text(
                  '• ${f.title}（${[if (f.count.sections > 0) '標題 ${f.count.sections} 處', if (f.count.fields > 0) '欄位 ${f.count.fields} 行'].join('、')}）',
                ),
              const SizedBox(height: 4),
              Text('只改標題或標籤那幾個字；改之前會先備份原檔。', style: theme.textTheme.bodySmall),
            ],
            if (impact.warnings.isNotEmpty) ...[
              if (canMigrate) const SizedBox(height: 12),
              Text('需要自己處理：', style: theme.textTheme.titleSmall),
              for (final w in impact.warnings) Text('• $w'),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const Key('migrate-later'),
          onPressed: () => Navigator.pop(context, false),
          child: Text(canMigrate ? '稍後' : '知道了'),
        ),
        if (canMigrate)
          FilledButton(
            key: const Key('migrate-now'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('遷移'),
          ),
      ],
    );
  }
}

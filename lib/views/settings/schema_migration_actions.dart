import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/widgets/common/messages.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/providers/all_vault_files_provider.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/services/schema/schema_change.dart';
import 'package:vault_trip/services/storage/schema_migration_files.dart';
import 'package:vault_trip/services/storage/vault_storage.dart';
import 'package:vault_trip/views/itinerary/day_item_actions.dart'
    show reloadParsedNotes, showDayEditError;
import 'package:vault_trip/l10n/active_l10n.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 存了 schema 之後，視情況讓既有筆記跟上：
/// 區塊或欄位改名，要把筆記裡的標題與欄位標籤一起改；刪除、改型別這類沒辦法
/// 自動搬的，只提醒。一律由使用者確認：比對 → 提示 → 備份原檔 → 一次寫入。
class SchemaMigrationActions {
  final WidgetRef ref;
  const SchemaMigrationActions(this.ref);

  /// 對筆記沒有影響時不打擾
  Future<void> offerAfterSchemaChange(
    BuildContext context, {
    required VaultSchema before,
    required VaultSchema after,
  }) async {
    var impact = diffSchemas(before, after);
    if (impact.isEmpty) return;
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);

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
      showDayEditError(messenger, e, l10n.migrateCheckFailed);
      return;
    }
    if (unreadable.isNotEmpty) {
      impact = SchemaImpact(
        renames: impact.renames,
        warnings: [
          ...impact.warnings,
          activeL10n.migrateUnreadable(
            unreadable.join(activeL10n.listSeparator),
          ),
        ],
      );
    }
    if ((files.isEmpty && impact.warnings.isEmpty) || !context.mounted) {
      return;
    }

    final yes = await showDialog<bool>(
      context: context,
      builder: (_) => _MigrationDialog(files: files, impact: impact),
    );
    if (yes != true || files.isEmpty) return;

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
          : activeL10n.migrateFailedSuffix(
              outcome.failed.length,
              outcome.failed.values.first,
            );
      messenger.showMessage(
        '${activeL10n.migrateDone(outcome.files, outcome.backup)}$failed',
      );
    } catch (e) {
      showDayEditError(messenger, e, l10n.migrateFailed);
    }
  }
}

String describeRename(SchemaRename r) => switch (r) {
  SectionRenamed() => activeL10n.renameSection(r.from, r.to),
  FieldRenamed() => activeL10n.renameField(r.from, r.to),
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
      title: Text(
        canMigrate
            ? AppLocalizations.of(context).migrateTitle
            : AppLocalizations.of(context).migrateAffects,
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (canMigrate) ...[
              Text(AppLocalizations.of(context).migrateBody),
              const SizedBox(height: 4),
              for (final r in impact.renames) Text('• ${describeRename(r)}'),
              const SizedBox(height: 12),
              Text(
                AppLocalizations.of(context).migrateWillChange(files.length),
                style: theme.textTheme.titleSmall,
              ),
              for (final f in files)
                Text(
                  '• ${activeL10n.titleWithDetail(f.title, [if (f.count.sections > 0) activeL10n.migrateHeadings(f.count.sections), if (f.count.fields > 0) activeL10n.migrateFields(f.count.fields)].join(activeL10n.listSeparator))}',
                ),
              const SizedBox(height: 4),
              Text(
                AppLocalizations.of(context).migrateOnlyLabels,
                style: theme.textTheme.bodySmall,
              ),
            ],
            if (impact.warnings.isNotEmpty) ...[
              if (canMigrate) const SizedBox(height: 12),
              Text(
                AppLocalizations.of(context).migrateManual,
                style: theme.textTheme.titleSmall,
              ),
              for (final w in impact.warnings) Text('• $w'),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const Key('migrate-later'),
          onPressed: () => Navigator.pop(context, false),
          child: Text(
            canMigrate
                ? AppLocalizations.of(context).commonLater
                : AppLocalizations.of(context).commonGotIt,
          ),
        ),
        if (canMigrate)
          FilledButton(
            key: const Key('migrate-now'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(AppLocalizations.of(context).migrateAction),
          ),
      ],
    );
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/widgets/common/confirm_dialog.dart';
import 'package:vault_trip/widgets/common/messages.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/services/storage/time_tidy_files.dart';
import 'package:vault_trip/views/itinerary/day_item_actions.dart'
    show reloadParsedNotes, showDayEditError;
import 'package:vault_trip/widgets/settings/time_tidy_sheet.dart';
import 'package:vault_trip/l10n/active_l10n.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 整理既有行程裡行首時間的寫法（統一成 `HH:mm`、24 小時制、半形冒號，
/// 範圍分隔用 schema 的 `entry_time.separator`）。
///
/// 一律由使用者主動觸發：掃描 → 預覽並逐行勾選 → 先備份原檔 → 一次寫入。
class TimeTidyActions {
  final WidgetRef ref;
  const TimeTidyActions(this.ref);

  Future<({List<TimeTidyFile> files, String standard})> _scan() async {
    final schema = (await ref.read(schemaStatusProvider.future)).schema;
    final storage = await ref.read(vaultStorageProvider.future);
    final notes = (await ref.read(parsedNotesProvider.future)).notes;
    final files = await scanTimeTidies(
      storage: storage,
      notes: [
        for (final n in notes.whereType<ItineraryNote>())
          (path: n.filePath, title: n.title),
      ],
      schema: schema,
    );
    return (
      files: files,
      standard: activeL10n.timeTidyStandard(schema.dayItem.entryTime.separator),
    );
  }

  /// 有幾行時間的寫法和標準格式不同
  Future<int> pendingCount() async =>
      [for (final f in (await _scan()).files) ...f.changes].length;

  /// 掃描、預覽、整理。沒有需要整理的就只提示。
  Future<void> run(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    try {
      final scan = await _scan();
      if (scan.files.isEmpty) {
        messenger.showMessage(l10n.timeTidyNothing(scan.standard));
        return;
      }
      if (!context.mounted) return;
      final chosen = await showTimeTidySheet(
        context,
        files: scan.files,
        standard: scan.standard,
      );
      if (chosen == null || chosen.isEmpty) return;
      final schema = (await ref.read(schemaStatusProvider.future)).schema;
      final storage = await ref.read(vaultStorageProvider.future);
      final outcome = await applyTimeTidyFiles(
        storage: storage,
        files: chosen,
        schema: schema,
      );
      await reloadParsedNotes(ref);
      final failed = outcome.failed.isEmpty
          ? ''
          : activeL10n.timeTidyFailedSuffix(
              outcome.failed.length,
              outcome.failed.values.first,
            );
      messenger.showMessage(
        '${activeL10n.timeTidyDone(outcome.lines, outcome.files, outcome.backup)}$failed',
      );
    } catch (e) {
      showDayEditError(messenger, e, l10n.timeTidyFailed);
    }
  }

  /// 改了 schema 的時間設定之後：既有行程有寫法不同的行，才問要不要整理；
  /// 沒有就不打擾。
  Future<void> offerAfterSchemaChange(BuildContext context) async {
    final int count;
    try {
      count = await pendingCount();
    } catch (_) {
      return; // 掃描失敗不影響剛存好的 schema，需要時可從編輯器手動整理
    }
    if (count == 0 || !context.mounted) return;
    final yes = await confirmDialog(
      context,
      title: AppLocalizations.of(context).timeTidyAskTitle,
      message: AppLocalizations.of(context).timeTidyAskBody(count),
      cancelLabel: AppLocalizations.of(context).commonLater,
      cancelKey: const Key('tidy-later'),
      confirmLabel: AppLocalizations.of(context).timeTidyPreview,
      confirmKey: const Key('tidy-now'),
      filled: true,
    );
    if (!yes || !context.mounted) return;
    await run(context);
  }
}

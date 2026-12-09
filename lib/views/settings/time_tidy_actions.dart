import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/services/schema/time_tidy.dart';
import 'package:vault_trip/services/storage/time_tidy_files.dart';
import 'package:vault_trip/views/itinerary/day_item_actions.dart'
    show reloadParsedNotes, showDayEditError;
import 'package:vault_trip/widgets/settings/time_tidy_sheet.dart';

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
      standard: 'HH:mm（24 小時制），範圍用「${schema.dayItem.entryTime.separator}」',
    );
  }

  /// 有幾行時間的寫法和標準格式不同
  Future<int> pendingCount() async =>
      [for (final f in (await _scan()).files) ...f.changes].length;

  /// 掃描、預覽、整理。沒有需要整理的就只提示。
  Future<void> run(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final scan = await _scan();
      if (scan.files.isEmpty) {
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(content: Text('沒有需要整理的時間：都已是 ${scan.standard}')),
          );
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
          : '；${outcome.failed.length} 份行程寫入失敗（${outcome.failed.values.first}）';
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              '已整理 ${outcome.lines} 行（${outcome.files} 份行程），'
              '原檔備份在 ${outcome.backup}$failed',
            ),
          ),
        );
    } on TimeTidyChangedException catch (e) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('$e')));
    } catch (e) {
      showDayEditError(messenger, e, '整理失敗');
    }
  }

  /// 改了 schema 的時間設定之後：既有行程有寫法不同的行，才問要不要整理；
  /// 沒有就不打擾。回傳使用者是否選了「整理」。
  Future<bool> offerAfterSchemaChange(BuildContext context) async {
    final int count;
    try {
      count = await pendingCount();
    } catch (_) {
      return false; // 掃描失敗不影響剛存好的 schema，需要時可從編輯器手動整理
    }
    if (count == 0 || !context.mounted) return false;
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('整理既有行程的時間？'),
        content: Text('既有行程有 $count 行時間的寫法和標準格式不同。要現在預覽並整理嗎？（可以略過，之後從編輯器也能整理）'),
        actions: [
          TextButton(
            key: const Key('tidy-later'),
            onPressed: () => Navigator.pop(context, false),
            child: const Text('稍後'),
          ),
          FilledButton(
            key: const Key('tidy-now'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('預覽並整理'),
          ),
        ],
      ),
    );
    if (yes != true || !context.mounted) return false;
    await run(context);
    return true;
  }
}

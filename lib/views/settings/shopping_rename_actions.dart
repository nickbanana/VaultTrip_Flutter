import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/l10n/active_l10n.dart';
import 'package:vault_trip/l10n/app_localizations.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/services/itinerary/note_shopping.dart';
import 'package:vault_trip/services/storage/shopping_rename_files.dart';
import 'package:vault_trip/views/itinerary/day_item_actions.dart'
    show reloadParsedNotes, showDayEditError;
import 'package:vault_trip/widgets/common/confirm_dialog.dart';
import 'package:vault_trip/widgets/common/messages.dart';

/// 把既有筆記裡代購項目的 `預算：`、`實付：` 改名成 `單項預算：`、`單項實付：`
/// （金額不動，景點清單的 `預算：` 不碰）。
///
/// 一律由使用者主動觸發：掃描 → 告知會改幾行 → 先備份原檔 → 一次寫入。
/// 不做也沒關係：舊寫法照樣讀成單價。
class ShoppingRenameActions {
  final WidgetRef ref;
  const ShoppingRenameActions(this.ref);

  Future<void> run(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    try {
      final schema = (await ref.read(schemaStatusProvider.future)).schema;
      final storage = await ref.read(vaultStorageProvider.future);
      final notes = (await ref.read(parsedNotesProvider.future)).notes;
      final files = await scanShoppingRename(
        storage: storage,
        notes: [
          for (final n in notes)
            if (n is ItineraryNote || shoppingBodyOf(n, schema) != null)
              (path: n.filePath, title: n.title),
        ],
        schema: schema,
      );
      if (files.isEmpty) {
        messenger.showMessage(l10n.shoppingRenameNothing);
        return;
      }
      if (!context.mounted) return;
      final lines = files.fold(0, (sum, f) => sum + f.count);
      final yes = await confirmDialog(
        context,
        title: l10n.shoppingRenameTitle,
        message: [
          l10n.shoppingRenameAsk(lines, files.length),
          for (final f in files) '・${f.title}（${f.count}）',
        ].join('\n'),
        confirmLabel: l10n.shoppingRenameConfirm,
        confirmKey: const Key('shopping-rename-confirm'),
        filled: true,
      );
      if (!yes) return;
      final outcome = await applyShoppingRename(
        storage: storage,
        files: files,
        schema: schema,
      );
      await reloadParsedNotes(ref);
      final failed = outcome.failed.isEmpty
          ? ''
          : activeL10n.shoppingRenameFailedSuffix(
              outcome.failed.length,
              outcome.failed.values.first,
            );
      messenger.showMessage(
        '${activeL10n.shoppingRenameDone(outcome.lines, outcome.files, outcome.backup)}$failed',
      );
    } catch (e) {
      showDayEditError(messenger, e, l10n.shoppingRenameFailed);
    }
  }
}

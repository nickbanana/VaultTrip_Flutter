import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/l10n/app_localizations.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/services/itinerary/note_stays.dart';
import 'package:vault_trip/services/schema/stay_place.dart';
import 'package:vault_trip/services/storage/place_editor.dart';
import 'package:vault_trip/views/itinerary/day_item_actions.dart'
    show reloadParsedNotes, reportEditError;
import 'package:vault_trip/widgets/itinerary/place_picker_sheet.dart';

/// 幫沒對到景點清單的住宿選一個景點；確認後才把筆記裡那一行改成連結。
Future<void> linkStayToPlace(
  BuildContext context,
  WidgetRef ref, {
  required NoteStay stay,
  required VaultSchema schema,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final l10n = AppLocalizations.of(context);
  final wikilink = await showPlacePicker(context);
  if (wikilink == null || !context.mounted) return;
  final text = stay.stay.text;
  final replacement = linkStayText(text, wikilink);
  final same = collectStays([
    stay.note,
  ], schema).where((s) => s.stay.text == text).length;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      key: const Key('stay-link-dialog'),
      title: Text(l10n.stayLinkTitle),
      content: SingleChildScrollView(
        child: Text(
          [
            stay.note.filePath,
            '- $text',
            '↓',
            '- $replacement',
            if (same > 1) l10n.stayLinkSame(same),
          ].join('\n\n'),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialog).pop(false),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const Key('stay-link-confirm'),
          onPressed: () => Navigator.of(dialog).pop(true),
          child: Text(l10n.stayLinkConfirm),
        ),
      ],
    ),
  );
  if (confirmed != true) return;
  try {
    final storage = await ref.read(vaultStorageProvider.future);
    await editTextFile(
      storage: storage,
      path: stay.note.filePath,
      transform: (content) => replaceStayText(
        content: content,
        schema: schema,
        text: text,
        replacement: replacement,
      ),
    );
    await reloadParsedNotes(ref);
  } catch (e) {
    await reportEditError(ref, messenger, e, l10n.errSaveFailed);
  }
}

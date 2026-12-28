import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_trip/widgets/common/confirm_dialog.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/providers/tab_provider.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/services/onboarding/trip_onboarding.dart';
import 'package:vault_trip/services/storage/vault_storage.dart';
import 'package:vault_trip/views/onboarding/new_trip_screen.dart';
import 'package:vault_trip/l10n/active_l10n.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 選旅途資料夾，並依資料夾的狀況引導：
/// - 空資料夾：填表建立自己的旅途，或看範例
/// - 已有內容但沒有 schema.yml：顯示辨識結果，詢問是否建立 schema.yml
/// - 已有 schema.yml：只顯示辨識結果
///
/// 使用者取消選擇時什麼都不做。所有寫入都是「不覆蓋」。
Future<void> pickFolderWithOnboarding(
  BuildContext context,
  WidgetRef ref,
) async {
  // 選好之後，首頁的歡迎畫面會馬上換成首頁、設定頁也可能被切走，原本的 context
  // 與 ref 就不能用了。所以先拿好最外層的，整段引導都用它們
  final container = ProviderScope.containerOf(context, listen: false);
  final navigator = Navigator.of(context, rootNavigator: true);
  final messenger = ScaffoldMessenger.of(context);
  final l10n = AppLocalizations.of(navigator.context);
  final picked = await container
      .read(settingsProvider.notifier)
      .selectAndSaveVaultPath();
  if (!picked) return;

  final storage = await container.read(vaultStorageProvider.future);
  final kind = await inspectFolder(storage);
  if (!navigator.mounted) return;

  switch (kind) {
    case FolderKind.empty:
      final result = await navigator.push<NewTripResult>(
        MaterialPageRoute(builder: (_) => const NewTripScreen()),
      );
      if (result == null) return;
      if (result case NewTripCreated(:final count)) {
        container.invalidate(schemaStatusProvider);
        await _reload(container);
        container.read(tabRequestProvider.notifier).open(itineraryTab);
        messenger.showSnackBar(
          SnackBar(content: Text(l10n.folderTripCreated(count))),
        );
        return;
      }
      final schemaSource = await container.read(
        builtInSchemaSourceProvider.future,
      );
      final List<String> created;
      try {
        created = await createTripScaffold(
          storage,
          schemaSource: schemaSource,
          now: DateTime.now(),
        );
      } on VaultStorageException catch (e) {
        messenger.showSnackBar(
          SnackBar(content: Text(l10n.folderCreateFilesFailed(e))),
        );
        return;
      }
      container.invalidate(schemaStatusProvider);
      await _reload(container);
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.folderFilesCreated(created.length))),
      );
    case FolderKind.noSchema:
      final summary = await _recognizedSummary(container);
      if (!navigator.mounted) return;
      final create = await confirmDialog(
        navigator.context,
        title: l10n.folderNoSchemaTitle,
        message:
            '$summary\n'
            '${l10n.folderCreateSchemaAsk}',
        confirmLabel: l10n.folderCreateSchema,
        cancelLabel: l10n.folderNotNow,
        filled: true,
      );
      if (!create) return;
      final bool created;
      try {
        created = await container
            .read(schemaActionsProvider)
            .createFolderSchema();
      } on VaultStorageException catch (e) {
        messenger.showSnackBar(
          SnackBar(content: Text(l10n.folderCreateFailed('$e'))),
        );
        return;
      }
      await _reload(container);
      messenger.showSnackBar(
        SnackBar(
          content: Text(created ? l10n.schemaCreated : l10n.schemaExists),
        ),
      );
    case FolderKind.hasSchema:
      await _reload(container);
      messenger.showSnackBar(
        SnackBar(content: Text(await _recognizedSummary(container))),
      );
  }
}

Future<void> _reload(ProviderContainer container) =>
    container.read(parsedNotesProvider.notifier).updateNotes();

/// 例如「辨識到：行程 11 份、景點清單 5 份、其他 8 份。」
Future<String> _recognizedSummary(ProviderContainer container) async {
  final notes = (await container.read(parsedNotesProvider.future)).notes;
  final itineraries = notes.whereType<ItineraryNote>().length;
  final places = notes.whereType<LocationNote>().length;
  final others = notes.length - itineraries - places;
  return activeL10n.folderRecognized(itineraries, places, others);
}

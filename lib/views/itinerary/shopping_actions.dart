import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_trip/widgets/common/messages.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/services/images/image_files.dart';
import 'package:vault_trip/services/itinerary/note_shopping.dart';
import 'package:vault_trip/services/itinerary/shopping_migration.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/shopping_list.dart';
import 'package:vault_trip/services/storage/migration_backup.dart';
import 'package:vault_trip/services/storage/place_editor.dart';
import 'package:vault_trip/views/itinerary/day_item_actions.dart'
    show reloadParsedNotes, reportEditError;
import 'package:vault_trip/widgets/itinerary/shopping_edit_sheet.dart';
import 'package:vault_trip/widgets/itinerary/shopping_migration_sheet.dart';
import 'package:vault_trip/l10n/active_l10n.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 旅途資料夾根目錄的委託人名單檔（先寫死，之後要改成可在 schema 指定）
const String clientRosterPath = '委託人.md';

/// 委託人名單檔裡的名字；沒有這個檔案是空的
List<String> clientRosterOf(Iterable<ParsedNote> notes) => [
  for (final n in notes)
    if (n is GenericNote && n.filePath == clientRosterPath)
      ...parseClientRoster(n.rawContent),
];

/// 代購區塊的編輯：勾選已買、已收款、編輯、新增、刪除。
/// 都是在最新的檔案內容裡重新找到代購區塊，確認那一行沒被改過，才只改那幾行寫回。
/// 項目可能在行程筆記或獨立的代購清單筆記裡，所以每個動作都帶項目所在的檔案路徑。
class ShoppingActions {
  final WidgetRef ref;
  final VaultSchema schema;

  const ShoppingActions({required this.ref, required this.schema});

  /// 回傳有沒有寫成功；失敗已經提示過
  Future<bool> _write(
    ScaffoldMessengerState messenger,
    String path,
    DayBody Function(DayBody) change,
  ) async {
    try {
      final storage = await ref.read(vaultStorageProvider.future);
      await editShopping(
        storage: storage,
        path: path,
        schema: schema,
        change: change,
      );
      await reloadParsedNotes(ref);
      return true;
    } catch (e) {
      await reportEditError(ref, messenger, e, activeL10n.errSaveFailed);
      return false;
    }
  }

  Future<void> toggleDone(
    BuildContext context,
    String path,
    ShoppingItem item,
    bool done,
  ) => _write(
    ScaffoldMessenger.of(context),
    path,
    onShoppingItem(
      item.index,
      item.line,
      (b, i) => setShoppingDone(b, i, done),
    ),
  );

  Future<void> toggleReceived(
    BuildContext context,
    String path,
    ShoppingItem item,
    bool received,
  ) {
    final draft = ShoppingDraft.fromItem(item).withReceived(received);
    return _write(
      ScaffoldMessenger.of(context),
      path,
      onShoppingItem(
        item.index,
        item.line,
        (b, i) => setShoppingItem(b, i, draft),
      ),
    );
  }

  /// 把 [items] 都標成已收款；每個檔案只寫一次。有檔案寫不進去就停下，回傳 false
  Future<bool> markReceived(
    ScaffoldMessengerState messenger,
    List<NoteShopping> items,
  ) async {
    for (final path in {for (final s in items) s.note.filePath}) {
      // 加一行會讓後面的行號往後移，所以從最後一項改起
      final inFile = [
        for (final s in items)
          if (s.note.filePath == path) s.item,
      ]..sort((a, b) => b.index.compareTo(a.index));
      final saved = await _write(
        messenger,
        path,
        (body) => inFile.fold(
          body,
          (b, item) => onShoppingItem(
            item.index,
            item.line,
            (b, i) => setShoppingItem(
              b,
              i,
              ShoppingDraft.fromItem(item).withReceived(true),
            ),
          )(b),
        ),
      );
      if (!saved) return false;
    }
    return true;
  }

  /// 先把新圖片存進旅途資料夾，回傳帶著圖片連結的草稿；之後才改筆記，
  /// 筆記就不會連到不存在的檔案。存不成時提示並回傳 null，筆記不動。
  Future<ShoppingDraft?> _saveImages(
    ScaffoldMessengerState messenger,
    ShoppingEditResult result,
  ) async {
    final draft = result.draft;
    if (result.newImages.isEmpty) return draft;
    try {
      final paths = await saveImages(
        storage: await ref.read(vaultStorageProvider.future),
        folder: shoppingImageFolder,
        name: draft.name,
        images: result.newImages,
        now: DateTime.now(),
      );
      return draft.withImages([...draft.images, ...paths]);
    } catch (e) {
      await reportEditError(ref, messenger, e, activeL10n.shopImageSaveFailed);
      return null;
    }
  }

  /// 開編輯面板；完成才寫入，取消就什麼都不改
  Future<void> edit(
    BuildContext context,
    String path,
    ShoppingItem item,
    List<String> clients,
    List<String> roster,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final result = await showShoppingEditSheet(
      context,
      item: item,
      clients: clients,
      roster: roster,
      sourcePath: path,
    );
    if (result == null) return;
    final draft = await _saveImages(messenger, result);
    if (draft == null) return;
    await _write(
      messenger,
      path,
      onShoppingItem(item.index, item.line, (b, i) {
        if (result.delete) return b.deleteUnit(i);
        final next = setShoppingItem(b, i, draft);
        return setShoppingDone(next, i, result.done);
      }),
    );
    await _saveClient(messenger, result);
  }

  /// 新增一筆。寫進 [standalonePath]（獨立的代購清單筆記）；還沒有就先建立一份
  Future<void> add(
    BuildContext context,
    List<String> clients,
    List<String> roster, {
    required String? standalonePath,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    final result = await showShoppingEditSheet(
      context,
      clients: clients,
      roster: roster,
    );
    if (result == null || result.delete) return;
    final draft = await _saveImages(messenger, result);
    if (draft == null) return;
    var path = standalonePath;
    if (path == null) {
      try {
        final storage = await ref.read(vaultStorageProvider.future);
        path = await createShoppingNote(storage: storage, schema: schema);
      } catch (e) {
        await reportEditError(ref, messenger, e, l10n.shoppingCreateNoteFailed);
        return;
      }
    }
    await _write(messenger, path, (b) {
      final added = addShoppingItem(b, draft);
      return result.done
          ? setShoppingDone(added.body, added.index, true)
          : added.body;
    });
    await _saveClient(messenger, result);
  }

  /// 把行程筆記裡的代購項目搬進獨立的代購清單筆記（[standalonePath]；還沒有就建立）：
  /// 開預覽面板逐項勾選，按「搬入」後先在記憶體算一遍（對不上就什麼都不改、不留備份），
  /// 再把來源與目標檔備份到隱藏資料夾，最後寫入。
  Future<void> migrate(
    BuildContext context,
    List<ShoppingMoveCandidate> candidates, {
    required String? standalonePath,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    if (candidates.isEmpty) {
      messenger.showMessage(AppLocalizations.of(context).shoppingNothingToMove);
      return;
    }
    final picked = await showShoppingMigrationSheet(
      context,
      candidates: candidates,
      targetLabel: standalonePath ?? defaultShoppingNotePath,
    );
    if (picked == null || picked.isEmpty) return;
    try {
      final storage = await ref.read(vaultStorageProvider.future);
      final sourcePaths = {for (final m in picked) m.path}.toList();
      final sources = {
        for (final p in sourcePaths) p: await storage.readString(p),
      };
      final targetContent = standalonePath == null
          ? newShoppingNoteContent(schema)
          : await storage.readString(standalonePath);
      // 先試算：會失敗（例如那一行被改過）就不留備份
      final plan = planShoppingMigration(
        schema: schema,
        moves: picked,
        sourceContents: sources,
        targetContent: targetContent,
      );
      final backup = await backupFiles(storage, [
        ...sourcePaths,
        ?standalonePath,
      ]);
      // 先寫目標、再從來源移除：中途失敗時項目重複，不會遺失
      final target =
          standalonePath ??
          await createShoppingNote(storage: storage, schema: schema);
      await editTextFile(
        storage: storage,
        path: target,
        transform: (c) =>
            appendShoppingLines(content: c, schema: schema, lines: plan.lines),
      );
      for (final entry in plan.sources.entries) {
        await editTextFile(
          storage: storage,
          path: entry.key,
          transform: (c) => takeShoppingItems(
            content: c,
            schema: schema,
            items: [
              for (final m in picked)
                if (m.path == entry.key) m.item,
            ],
          ).content,
        );
      }
      await reloadParsedNotes(ref);
      messenger.showMessage(l10n.shoppingMoved(picked.length, target, backup));
    } catch (e) {
      await reportEditError(ref, messenger, e, l10n.moveFailed);
    }
  }

  /// 面板勾了「存進委託人名單」就把名字加進 `委託人.md`（檔案不存在就建立）
  Future<void> _saveClient(
    ScaffoldMessengerState messenger,
    ShoppingEditResult result,
  ) async {
    final name = result.draft.client?.trim() ?? '';
    if (!result.saveClient || name.isEmpty) return;
    try {
      final storage = await ref.read(vaultStorageProvider.future);
      await addClientToRoster(
        storage: storage,
        path: clientRosterPath,
        name: name,
      );
      await reloadParsedNotes(ref);
    } catch (e) {
      await reportEditError(ref, messenger, e, activeL10n.errRosterFailed);
    }
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/shopping_list.dart';
import 'package:vault_trip/services/storage/place_editor.dart';
import 'package:vault_trip/views/itinerary/day_item_actions.dart'
    show reloadParsedNotes, showDayEditError;
import 'package:vault_trip/widgets/itinerary/shopping_edit_sheet.dart';

/// 代購區塊的編輯：勾選已買、已收款、編輯、新增、刪除。
/// 都是在最新的檔案內容裡重新找到代購區塊，確認那一行沒被改過，才只改那幾行寫回。
class ShoppingActions {
  final WidgetRef ref;
  final ItineraryNote note;
  final VaultSchema schema;

  const ShoppingActions({
    required this.ref,
    required this.note,
    required this.schema,
  });

  Future<void> _write(
    ScaffoldMessengerState messenger,
    DayBody Function(DayBody) change,
  ) async {
    try {
      final storage = await ref.read(vaultStorageProvider.future);
      await editShopping(
        storage: storage,
        path: note.filePath,
        schema: schema,
        change: change,
      );
      await reloadParsedNotes(ref);
    } on ShoppingChangedException catch (e) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.toString())));
    } catch (e) {
      showDayEditError(messenger, e, '儲存失敗');
    }
  }

  Future<void> toggleDone(BuildContext context, ShoppingItem item, bool done) =>
      _write(
        ScaffoldMessenger.of(context),
        onShoppingItem(
          item.index,
          item.line,
          (b, i) => setShoppingDone(b, i, done),
        ),
      );

  Future<void> toggleReceived(
    BuildContext context,
    ShoppingItem item,
    bool received,
  ) {
    final draft = ShoppingDraft.fromItem(item);
    return _write(
      ScaffoldMessenger.of(context),
      onShoppingItem(
        item.index,
        item.line,
        (b, i) => setShoppingItem(
          b,
          i,
          ShoppingDraft(
            name: draft.name,
            client: draft.client,
            quantity: draft.quantity,
            budget: draft.budget,
            paid: draft.paid,
            place: draft.place,
            urls: draft.urls,
            received: received,
            remark: draft.remark,
          ),
        ),
      ),
    );
  }

  /// 開編輯面板；完成才寫入，取消就什麼都不改
  Future<void> edit(
    BuildContext context,
    ShoppingItem item,
    List<String> clients,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final result = await showShoppingEditSheet(
      context,
      item: item,
      clients: clients,
    );
    if (result == null) return;
    await _write(
      messenger,
      onShoppingItem(item.index, item.line, (b, i) {
        if (result.delete) return deleteShoppingItem(b, i);
        final next = setShoppingItem(b, i, result.draft);
        return setShoppingDone(next, i, result.done);
      }),
    );
  }

  Future<void> add(BuildContext context, List<String> clients) async {
    final messenger = ScaffoldMessenger.of(context);
    final result = await showShoppingEditSheet(context, clients: clients);
    if (result == null || result.delete) return;
    await _write(messenger, (b) {
      final added = addShoppingItem(b, result.draft);
      return result.done
          ? setShoppingDone(added.body, added.index, true)
          : added.body;
    });
  }
}

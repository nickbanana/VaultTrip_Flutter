import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/todo_list.dart';
import 'package:vault_trip/services/storage/place_editor.dart';
import 'package:vault_trip/views/itinerary/day_item_actions.dart'
    show reloadParsedNotes, showDayEditError;
import 'package:vault_trip/widgets/itinerary/todo_edit_sheet.dart';

/// 行程筆記裡待辦區塊的編輯：勾選、編輯（內容、日期、刪除）、新增。
/// 都是在最新的檔案內容裡重新找到待辦區塊，確認那一行沒被改過，才只改那一行寫回。
class TodoActions {
  final WidgetRef ref;
  final ItineraryNote note;
  final VaultSchema schema;

  const TodoActions({
    required this.ref,
    required this.note,
    required this.schema,
  });

  Future<void> _write(
    ScaffoldMessengerState messenger,
    DayBody Function(DayBody) change, {
    bool create = false,
  }) async {
    try {
      final storage = await ref.read(vaultStorageProvider.future);
      await editTodos(
        storage: storage,
        path: note.filePath,
        schema: schema,
        change: change,
        create: create,
      );
      await reloadParsedNotes(ref);
    } on TodoChangedException catch (e) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.toString())));
    } catch (e) {
      showDayEditError(messenger, e, '儲存失敗');
    }
  }

  /// 勾選或取消勾選
  Future<void> toggle(BuildContext context, Todo todo, bool done) => _write(
    ScaffoldMessenger.of(context),
    onTodo(todo.index, todo.line, (b, i) => setTodoDone(b, i, done)),
  );

  /// 開編輯面板；完成才寫入，取消就什麼都不改
  Future<void> edit(BuildContext context, Todo todo) async {
    final messenger = ScaffoldMessenger.of(context);
    final result = await showTodoEditSheet(
      context,
      text: todo.text,
      start: todo.start,
      due: todo.due,
      childCount: todo.children,
    );
    if (result == null) return;
    await _write(
      messenger,
      onTodo(todo.index, todo.line, (b, i) {
        if (result.delete) return b.deleteUnit(i);
        var next = setTodoText(b, i, result.text);
        next = setTodoDates(next, i, start: result.start, due: result.due);
        return next;
      }),
    );
  }

  /// 開面板輸入新待辦；[initialDate] 是日期選擇器一開始停在哪一天。區塊不存在就建立
  Future<void> add(BuildContext context, {DateTime? initialDate}) async {
    final messenger = ScaffoldMessenger.of(context);
    final result = await showTodoEditSheet(
      context,
      existing: false,
      initialDate: initialDate,
    );
    if (result == null || result.delete) return;
    await _write(
      messenger,
      (b) => addTodo(b, result.text, start: result.start, due: result.due).body,
      create: true,
    );
  }
}

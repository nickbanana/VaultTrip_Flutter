import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/providers/pending_todo_provider.dart';
import 'package:vault_trip/providers/reminder_provider.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/services/itinerary/departure_todo.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/todo_list.dart';
import 'package:vault_trip/services/schema/todo_migration.dart';
import 'package:vault_trip/services/storage/migration_backup.dart';
import 'package:vault_trip/services/storage/place_editor.dart';
import 'package:vault_trip/views/itinerary/day_item_actions.dart'
    show reloadParsedNotes, showDayEditError;
import 'package:vault_trip/widgets/itinerary/todo_edit_sheet.dart';
import 'package:vault_trip/widgets/itinerary/todo_migration_sheet.dart';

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

  /// 編輯面板的「加到手機鬧鐘」；不是 Android（沒有通知功能）就回傳 null，面板不顯示鈕
  PhoneAlarmCallback? get _phoneAlarm {
    if (!ref.read(reminderBackendProvider).supported) return null;
    return (at, zone, label) async {
      final result = await ref
          .read(reminderControllerProvider)
          .addPhoneAlarm(at: at, zone: zone, label: label);
      return switch (result) {
        PhoneAlarmResult.added => '已送給手機的時鐘 app，請在時鐘確認鬧鐘',
        PhoneAlarmResult.outOfRange => '鬧鐘只能設 24 小時內的時間',
        PhoneAlarmResult.unavailable => '找不到可以設鬧鐘的時鐘 app',
      };
    };
  }

  /// 寫入待辦並重新載入；失敗時顯示原因並回傳 false
  Future<bool> _write(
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
      return true;
    } on TodoChangedException catch (e) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.toString())));
    } catch (e) {
      showDayEditError(messenger, e, '儲存失敗');
    }
    return false;
  }

  /// 勾選或取消勾選
  /// 寫入與重新載入完成前，畫面先照勾選的結果顯示（失敗就回到原狀）
  Future<void> toggle(BuildContext context, Todo todo, bool done) async {
    final pending = ref.read(pendingTodoDoneProvider.notifier);
    pending.set(note.filePath, todo.index, done);
    try {
      await _write(
        ScaffoldMessenger.of(context),
        onTodo(todo.index, todo.line, (b, i) => setTodoDone(b, i, done)),
      );
    } finally {
      pending.clear(note.filePath, todo.index);
    }
  }

  /// 開編輯面板；完成才寫入，取消就什麼都不改
  Future<void> edit(BuildContext context, Todo todo) async {
    final messenger = ScaffoldMessenger.of(context);
    final result = await showTodoEditSheet(
      context,
      text: todo.text,
      start: todo.start,
      due: todo.due,
      reminder: todo.reminder,
      reminderZone: todo.reminderZone,
      childCount: todo.children,
      onPhoneAlarm: _phoneAlarm,
    );
    if (result == null) return;
    await _write(
      messenger,
      onTodo(todo.index, todo.line, (b, i) {
        if (result.delete) return b.deleteUnit(i);
        var next = setTodoText(b, i, result.text);
        next = setTodoDates(next, i, start: result.start, due: result.due);
        next = setTodoReminder(
          next,
          i,
          result.reminder,
          zone: result.reminderZone,
        );
        return next;
      }),
    );
  }

  /// 其他區塊裡可以搬進待辦區塊的核取項目
  List<TodoCandidate> get migratable => findMigratableTodos(note.data, schema);

  /// 搬入既有核取項目：開預覽面板逐項勾選；按「搬入」後先備份原檔到隱藏資料夾，
  /// 再一次寫入（搬走、加進待辦區塊）。原位置的那一行被改過就整個中止，什麼都不改。
  Future<void> migrate(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final heading = schema.itinerary.todoHeading;
    final candidates = migratable;
    if (heading == null || candidates.isEmpty) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('沒有可以搬入的核取項目')));
      return;
    }
    final choice = await showTodoMigrationSheet(
      context,
      candidates: candidates,
      todoHeading: heading,
    );
    if (choice == null || choice.moves.isEmpty) return;
    try {
      final storage = await ref.read(vaultStorageProvider.future);
      // 先試算：會失敗（例如那一行被改過）就不留備份
      moveTodosIntoTodoSection(
        content: await storage.readString(note.filePath),
        schema: schema,
        moves: choice.moves,
        due: choice.due,
      );
      final backup = await backupFiles(storage, [note.filePath]);
      await editTextFile(
        storage: storage,
        path: note.filePath,
        transform: (content) => moveTodosIntoTodoSection(
          content: content,
          schema: schema,
          moves: choice.moves,
          due: choice.due,
        ),
      );
      await reloadParsedNotes(ref);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('已搬入 ${choice.moves.length} 項待辦，原檔備份在 $backup'),
          ),
        );
    } on TodoChangedException catch (e) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(e.toString())));
    } catch (e) {
      showDayEditError(messenger, e, '搬入失敗');
    }
  }

  /// 開面板輸入新待辦；[initialDate] 是日期選擇器一開始停在哪一天。區塊不存在就建立。
  /// [text]、[due] 是預填的內容與截止日（從行程項目新增待辦時帶入）。
  Future<void> add(
    BuildContext context, {
    DateTime? initialDate,
    String text = '',
    DateTime? due,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final result = await showTodoEditSheet(
      context,
      text: text,
      due: due,
      existing: false,
      initialDate: initialDate,
      onPhoneAlarm: _phoneAlarm,
    );
    if (result == null || result.delete) return;
    await _write(
      messenger,
      (b) => addTodo(
        b,
        result.text,
        start: result.start,
        due: result.due,
        reminder: result.reminder,
        reminderZone: result.reminderZone,
      ).body,
      create: true,
    );
  }

  /// 出門提醒：直接加一筆「出門：[title] #出門」待辦，不開面板。[reminder] 已過就不加。
  Future<void> addDeparture(
    BuildContext context, {
    required String title,
    required DateTime due,
    required DateTime reminder,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    if (!reminder.isAfter(DateTime.now())) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('這個出門時間已經過了，沒有加提醒')));
      return;
    }
    final saved = await _write(
      messenger,
      (b) => addTodo(
        b,
        departureTodoText(title),
        due: due,
        reminder: reminder,
      ).body,
      create: true,
    );
    if (!saved) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('已加入出門提醒待辦')));
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_trip/services/schema/todo_list.dart';

/// 剛勾選、檔案還在寫入與重新載入的待辦（檔案路徑與待辦編號 → 勾選後是否完成）。
/// 重新解析整個 vault 要一段時間，這段時間畫面先照勾選的結果顯示。
class PendingTodoDoneNotifier extends Notifier<Map<(String, int), bool>> {
  @override
  Map<(String, int), bool> build() => const {};

  void set(String path, int index, bool done) =>
      state = {...state, (path, index): done};

  void clear(String path, int index) =>
      state = {...state}..remove((path, index));
}

final pendingTodoDoneProvider =
    NotifierProvider<PendingTodoDoneNotifier, Map<(String, int), bool>>(
      PendingTodoDoneNotifier.new,
    );

/// [todo] 有尚未寫完的勾選就換成勾選後的樣子
Todo withPendingDone(
  Map<(String, int), bool> pending,
  String path,
  Todo todo,
) => switch (pending[(path, todo.index)]) {
  final done? => todo.withDone(done),
  null => todo,
};

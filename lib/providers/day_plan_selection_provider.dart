import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 單日頁上選到的方案（暫時的，只留在記憶體，不寫進檔案）。
/// key 是 `檔案路徑|區塊|序號`，值是方案代號（子方案的選擇另用 `$key#sub`，值為子方案代號）。
class DayPlanSelectionNotifier extends Notifier<Map<String, String>> {
  @override
  Map<String, String> build() => const {};

  void select(String key, String? id) {
    final next = {...state};
    if (id == null) {
      next.remove(key);
    } else {
      next[key] = id;
    }
    state = next;
  }
}

final dayPlanSelectionProvider =
    NotifierProvider<DayPlanSelectionNotifier, Map<String, String>>(
      DayPlanSelectionNotifier.new,
    );

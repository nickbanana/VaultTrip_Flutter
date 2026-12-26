import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_trip/services/schema/day_body.dart';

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

/// [dayKey] 那天目前選到的方案與子方案：畫面上選的，沒選就是已採用的，再沒有就第一個。
/// 子方案沒選為 null。
({DayPlan plan, DayPlan? sub}) selectedDayPlan(
  DayPlans plans,
  Map<String, String> selection,
  String dayKey,
) {
  final all = plans.plans;
  final plan =
      all.where((p) => p.id == selection[dayKey]).firstOrNull ??
      all.where((p) => p.adopted).firstOrNull ??
      all.first;
  final sub = plan.subPlans
      .where((p) => p.id == selection['$dayKey#sub'])
      .firstOrNull;
  return (plan: plan, sub: sub);
}

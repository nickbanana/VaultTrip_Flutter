import 'package:patrol/patrol.dart';

import 'e2e_helpers.dart';

void main() {
  // 流程 1：啟動 → 用 SAF 選資料夾 → 載入範例旅途。
  // 驗證：Kotlin 端的 SAF 讀檔、App 啟動沒閃退。
  patrolTest('選 SAF 旅途資料夾後載入範例行程', ($) async {
    await launchApp($);
    await pickE2eFolder($);

    await $('行程導覽').tap();
    await $(RegExp('東京春遊')).waitUntilVisible();
  });
}

import 'package:material_ui/material_ui.dart';
import 'package:patrol/patrol.dart';

import 'e2e_helpers.dart';

void main() {
  // 流程 1：啟動 → 用 SAF 選資料夾 → 載入範例旅途 → 在代購清單勾選「退熱貼」。
  // 驗證：Kotlin 端的 SAF 讀檔與寫檔。選資料夾很慢，所以讀和寫放在同一個測試。
  // 之後由 `scripts/e2e/verify_shopping.sh` 檢查原檔只有那個 `[ ]` 變成 `[x]`。
  patrolTest('選 SAF 旅途資料夾後載入範例行程，勾選代購項目會寫回檔案', ($) async {
    await launchApp($);
    await pickE2eFolder($);

    await $(NavigationBar).$('行程導覽').tap();
    await $(RegExp('東京春遊')).waitUntilVisible();

    await $(NavigationBar).$('代購清單').tap();
    await $('退熱貼').waitUntilVisible();
    final checkbox = $(ListTile).containing('退熱貼').$(Checkbox);
    await checkbox.tap();
    // 勾選框的狀態來自寫檔後重新讀到的內容，所以等它打勾才代表已經存檔；
    // pumpAndSettle 不會等寫檔，測試太早結束時 App 會在存檔前被關掉。
    await checkbox
        .which<Checkbox>((c) => c.value == true)
        .waitUntilVisible(timeout: const Duration(seconds: 30));
  });
}

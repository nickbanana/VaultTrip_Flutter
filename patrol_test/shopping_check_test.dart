import 'package:material_ui/material_ui.dart';
import 'package:patrol/patrol.dart';

import 'e2e_helpers.dart';

void main() {
  // 流程 2：在代購清單勾選「退熱貼」。
  // 之後由 `scripts/e2e/verify_shopping.sh` 檢查原檔只有那個 `[ ]` 變成 `[x]`。
  patrolTest('勾選代購項目會寫回檔案', ($) async {
    await launchApp($);
    await pickE2eFolder($);

    await $('行程導覽').tap();
    await $(const Key('list-shopping')).tap();
    await $('退熱貼').waitUntilVisible();
    await $(ListTile).containing('退熱貼').$(Checkbox).tap();
    await $.pumpAndSettle();
  });
}

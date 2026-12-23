import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:patrol/patrol.dart';

import 'e2e_helpers.dart';

void main() {
  // 流程 3：開啟待辦提醒 → 通知權限對話框 → 允許 → 開關維持開啟。
  // 只驗證權限流程；提醒準時度（Doze、省電）仍要實機手動驗證。
  patrolTest('開啟提醒時授權通知權限', ($) async {
    await launchApp($);
    await $('設定').tap();

    await $(const Key('reminders-switch')).scrollTo().tap();
    if (await $.platform.mobile.isPermissionDialogVisible(
      timeout: const Duration(seconds: 10),
    )) {
      await $.platform.mobile.grantPermissionWhenInUse();
    }
    await $.pumpAndSettle();

    final tile = $.tester.widget<SwitchListTile>(
      find.byKey(const Key('reminders-switch')),
    );
    expect(tile.value, isTrue);
  });
}

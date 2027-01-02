import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:patrol/patrol.dart';
import 'package:vault_trip/views/common/image_viewer_screen.dart';
import 'package:vault_trip/widgets/common/app_image.dart';

import 'e2e_helpers.dart';

void main() {
  // 流程 1：啟動 → 用 SAF 選資料夾 → 載入範例旅途 → 在代購清單勾選「退熱貼」。
  // 驗證：Kotlin 端的 SAF 讀檔與寫檔。選資料夾很慢，所以讀和寫放在同一個測試。
  // 最後開「退熱貼」的參考圖片，雙指放大、拖動（同一個資料夾，不用再選一次）。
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

    await _pinchReferenceImage($);
  });
}

/// 全螢幕看圖放兩張，滑到第二張後兩指撐開放大，放大後單指拖動是移動圖片。
/// 要用兩張：只有一張時沒有換張來搶手勢，測不出放大失敗。
Future<void> _pinchReferenceImage(PatrolIntegrationTester $) async {
  final thumbnail = $(ListTile).containing('退熱貼').$(ImageThumbnail);
  final image = $.tester.widget<ImageThumbnail>(thumbnail).images.single;
  unawaited(
    openImageViewer(
      $.tester.element(thumbnail),
      title: '退熱貼',
      images: [image, image],
    ),
  );
  final viewer = $(InteractiveViewer);
  await viewer.waitUntilVisible();
  await $.tester.fling(viewer, const Offset(-250, 0), 1500);
  await $('2／2').waitUntilVisible();

  Matrix4 zoom() => $.tester
      .widget<InteractiveViewer>(viewer)
      .transformationController!
      .value
      .clone();
  // 只有右手指動：真的手指很少兩指同時移動
  final center = $.tester.getCenter(viewer);
  final left = await $.tester.startGesture(center - const Offset(50, 0));
  final right = await $.tester.startGesture(center + const Offset(20, 0));
  for (var i = 0; i < 25; i++) {
    await right.moveBy(const Offset(4, 0));
    await $.pump(const Duration(milliseconds: 16));
  }
  await left.up();
  await right.up();
  await $.pumpAndSettle();
  final zoomed = zoom();
  expect(zoomed.getMaxScaleOnAxis(), greaterThan(1.5));

  await $.tester.drag(viewer, const Offset(-60, 0));
  await $.pumpAndSettle();
  expect(zoom().getTranslation().x, lessThan(zoomed.getTranslation().x - 20));
  expect($('2／2'), findsOneWidget);
}

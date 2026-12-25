import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/views/itinerary/day_item_actions.dart'
    show staleReloadedMessage;

import 'support/edit_day.dart';
import 'support/sync_vault.dart';

void main() {
  setUpEditDayVault();

  testWidgets('時間：全日改成有時間，寫成行首前綴；再改回全日就拿掉', (tester) async {
    await openDetail(tester);
    await tester.tap(find.byTooltip(editDay1));
    await waitFor(tester, find.byTooltip('儲存'));

    // 沒有時間的項目顯示時鐘圖示，開啟時預設「全日」
    await tester.tap(find.byKey(const Key('time-button')));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<SwitchListTile>(find.byKey(const Key('time-all-day')))
          .value,
      isTrue,
    );
    expect(find.byKey(const Key('time-start')), findsNothing);

    // 關掉全日：出現開始與結束，開始預設 09:00，結束未設定
    await tester.tap(find.byKey(const Key('time-all-day')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const Key('time-start')),
        matching: find.text('09:00'),
      ),
      findsOneWidget,
    );
    expect(find.text('未設定'), findsOneWidget);
    await tester.tap(find.byKey(const Key('time-done')));
    await tester.pumpAndSettle();

    // 項目文字不含時間，時間在標籤上
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '早餐',
    );
    expect(find.widgetWithText(ActionChip, '09:00'), findsOneWidget);

    // 繼續改文字，時間前綴保留
    await tester.enterText(find.byType(TextField), '早餐吃飯糰');
    await tester.pump();
    await saveAndWait(tester);
    expect(
      trip.readAsStringSync(),
      editDayTrip.replaceFirst('- 早餐', '- 09:00 早餐吃飯糰'),
    );

    // 再開一次：全日打開 → 拿掉時間
    await tester.tap(find.byTooltip(editDay1));
    await waitFor(tester, find.byTooltip('儲存'));
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '早餐吃飯糰',
    );
    await tester.tap(find.widgetWithText(ActionChip, '09:00'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<SwitchListTile>(find.byKey(const Key('time-all-day')))
          .value,
      isFalse,
    );
    await tester.tap(find.byKey(const Key('time-all-day')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('time-done')));
    await tester.pumpAndSettle();
    await saveAndWait(tester);
    expect(
      trip.readAsStringSync(),
      editDayTrip.replaceFirst('- 早餐', '- 早餐吃飯糰'),
    );
  });

  testWidgets('時間：已有起訖的項目顯示範圍，沒動就不寫檔；取消不改', (tester) async {
    const content = '## 📋 行程概要\n\n### 📆 2025/10/18（六）\n- 9:00 ~ 10:30 早餐\n';
    await openDetail(tester, content: content);
    await tester.tap(find.byTooltip(editDay1));
    await waitFor(tester, find.byTooltip('儲存'));

    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '早餐',
    );
    expect(find.widgetWithText(ActionChip, '09:00–10:30'), findsOneWidget);

    // 開啟設定又取消：內容不變
    await tester.tap(find.widgetWithText(ActionChip, '09:00–10:30'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const Key('time-end')),
        matching: find.text('10:30'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    // 清除結束時間：只剩開始，沿用原本不補零的寫法
    await tester.tap(find.widgetWithText(ActionChip, '09:00–10:30'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('time-end-clear')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('time-done')));
    await tester.pumpAndSettle();
    await saveAndWait(tester);
    expect(
      trip.readAsStringSync(),
      content.replaceFirst('9:00 ~ 10:30', '9:00'),
    );
  });

  testWidgets('時間：景點引用也顯示時間，沒修改不寫檔', (tester) async {
    const content =
        '## 📋 行程概要\n\n### 📆 2025/10/18（六）\n- 10:00 [[list#甲飯店|甲飯店]]\n';
    await openDetail(tester, content: content);
    await tester.tap(find.byTooltip(editDay1));
    await waitFor(tester, find.widgetWithText(ListTile, '甲飯店'));
    expect(find.widgetWithText(ActionChip, '10:00'), findsOneWidget);
    await saveAndWait(tester);
    // 沒有修改：不寫檔
    expect(trip.readAsStringSync(), content);
  });

  testWidgets('時間：文字區塊（航班、交通…）沒有時間設定', (tester) async {
    await openDetail(tester);
    await tester.tap(find.byTooltip('編輯 📎 備註'));
    await waitFor(tester, find.byTooltip('儲存'));
    expect(find.byKey(const Key('time-button')), findsNothing);
  });

  testWidgets('時間提示：行程頁標出沒排好與重疊的日子；排好的不標', (tester) async {
    const content =
        '## 📋 行程概要\n\n### 📆 2025/10/18（六）\n- 10:00-11:00 B\n- 09:00-10:30 A\n\n### 📆 2025/10/19（日）\n- 09:00-10:00 C\n- 10:00-11:00 D\n';
    await openDetail(tester, content: content);
    // 18 日：順序不對、而且重疊；19 日：排好、頭尾相接
    expect(find.byKey(const Key('time-hint-unsorted')), findsOneWidget);
    expect(find.byKey(const Key('time-hint-overlap')), findsOneWidget);
    expect(find.text('1 組時間重疊'), findsOneWidget);
  });

  group('時間軸上點項目編輯', () {
    const content =
        '## 📋 行程概要\n\n### 📆 2025/10/18（六）\n- 09:00-10:00 早餐\n  - 子項目\n- 備註\n- 11:00 午餐\n';
    final first = find.byKey(const Key('timeline-event-0'));

    /// 點時間軸空白處：[at] 是時間（小時，可含小數），格線從 [startHour] 開始
    Future<void> tapBlank(
      WidgetTester tester, {
      required double at,
      required double startHour,
    }) async {
      final grid = tester.getTopLeft(find.byKey(const Key('timeline-grid')));
      await tester.tapAt(grid + Offset(300, (at - startHour) * 56));
    }

    /// 長按項目後往下拖 [minutes] 分鐘再放開
    Future<void> dragEvent(
      WidgetTester tester,
      Finder finder,
      int minutes,
    ) async {
      final gesture = await tester.startGesture(tester.getCenter(finder));
      await tester.pump(const Duration(milliseconds: 700));
      await gesture.moveBy(Offset(0, minutes / 60 * 56));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();
      await settle(tester);
    }

    testWidgets('長按拖曳：只改行首時間，時長不變，其餘原樣', (tester) async {
      await openDayPage(tester, content: content);
      await dragEvent(tester, find.byKey(const Key('timeline-event-0')), 60);
      expect(
        trip.readAsStringSync(),
        content.replaceFirst('09:00-10:00', '10:00-11:00'),
      );
    });

    testWidgets('長按拖曳吸附到整點與 15 分鐘的倍數：10:39 能拖回 10:00', (tester) async {
      final odd = content.replaceFirst('09:00-10:00', '09:39-10:39');
      await openDayPage(tester, content: odd);
      await dragEvent(tester, find.byKey(const Key('timeline-event-0')), -39);
      expect(
        trip.readAsStringSync(),
        odd.replaceFirst('09:39-10:39', '09:00-10:00'),
      );
    });

    /// 長按項目下緣的把手後往下拖 [minutes] 分鐘再放開
    Future<void> dragHandle(WidgetTester tester, int index, int minutes) async {
      final gesture = await tester.startGesture(
        tester.getCenter(find.byKey(Key('timeline-move-$index-resize'))),
      );
      await tester.pump(const Duration(milliseconds: 700));
      await gesture.moveBy(Offset(0, minutes / 60 * 56));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();
      await settle(tester);
    }

    testWidgets('拖下緣調整時長：只改結束時間，開始與其餘原樣', (tester) async {
      await openDayPage(tester, content: content);
      await dragHandle(tester, 0, 30);
      expect(
        trip.readAsStringSync(),
        content.replaceFirst('09:00-10:00', '09:00-10:30'),
      );
    });

    testWidgets('下緣往上拖到比開始還早：結束最少比開始晚 15 分鐘', (tester) async {
      await openDayPage(tester, content: content);
      await dragHandle(tester, 0, -120);
      expect(
        trip.readAsStringSync(),
        content.replaceFirst('09:00-10:00', '09:00-09:15'),
      );
    });

    testWidgets('拖曳不到 15 分鐘就放開：不寫檔', (tester) async {
      await openDayPage(tester, content: content);
      await dragEvent(tester, find.byKey(const Key('timeline-event-0')), 5);
      expect(trip.readAsStringSync(), content);
    });

    testWidgets('點空白處新增：開單項目編輯頁，時間預填成點到的時間（15 分鐘），沒有標題前不能儲存', (tester) async {
      await openDayPage(tester, content: content);
      // 項目在 09:00–11:30，可新增時上下多一小時：格線 08:00–13:00
      await tapBlank(tester, at: 12.6, startHour: 8);
      await waitFor(tester, find.byTooltip('儲存'));
      await tester.pumpAndSettle();
      expect(find.text('新增項目'), findsWidgets);
      expect(find.text('12:30'), findsOneWidget);
      expect(find.byKey(const Key('item-edit-delete')), findsNothing);
      IconButton save() => tester.widget<IconButton>(
        find.widgetWithIcon(IconButton, Icons.check),
      );
      expect(save().onPressed, isNull);
      await tester.enterText(find.byKey(const Key('item-edit-title')), '散步');
      await tester.pump();
      expect(save().onPressed, isNotNull);
      await saveAndWait(tester);
      expect(
        trip.readAsStringSync(),
        content.replaceFirst('- 11:00 午餐\n', '- 11:00 午餐\n- 12:30 散步\n'),
      );
    });

    testWidgets('點空白處新增：什麼都沒填直接返回不問；填了再返回要確認，放棄不寫', (tester) async {
      await openDayPage(tester, content: content);
      await tapBlank(tester, at: 8.2, startHour: 8);
      await waitFor(tester, find.byTooltip('儲存'));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('放棄修改？'), findsNothing);
      expect(find.byTooltip('儲存'), findsNothing);
      expect(trip.readAsStringSync(), content);

      await tapBlank(tester, at: 8.2, startHour: 8);
      await waitFor(tester, find.byTooltip('儲存'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('item-edit-title')), '亂填');
      await tester.pump();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('放棄修改？'), findsOneWidget);
      await tester.tap(find.text('放棄'));
      await tester.pumpAndSettle();
      expect(trip.readAsStringSync(), content);
    });

    testWidgets('點空白處新增：最後一個單位有子項目時，新項目仍是最上層', (tester) async {
      const nested =
          '## 📋 行程概要\n\n### 📆 2025/10/18（六）\n- 09:00 早餐\n- 備註\n  - 子\n';
      await openDayPage(tester, content: nested);
      await tapBlank(tester, at: 10.5, startHour: 8);
      await waitFor(tester, find.byTooltip('儲存'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('item-edit-title')), '搭車');
      await tester.pump();
      await tester.enterText(
        find.byKey(const Key('item-edit-details')),
        '記得買票',
      );
      await tester.pump();
      await saveAndWait(tester);
      expect(trip.readAsStringSync(), '$nested- 10:30 搭車\n  - 記得買票\n');
    });

    testWidgets('全日區的項目也能點：先開 modal，按鉛筆進編輯頁（全日開關已開），改標題寫回', (tester) async {
      await openDayPage(tester, content: content);
      await tester.tap(find.byKey(const Key('all-day-item-2')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('item-view-edit')));
      await waitFor(tester, find.byTooltip('儲存'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<SwitchListTile>(find.byKey(const Key('item-edit-all-day')))
            .value,
        isTrue,
      );
      expect(find.byKey(const Key('item-edit-time')), findsNothing);
      await tester.enterText(find.byKey(const Key('item-edit-title')), '備註2');
      await tester.pump();
      await saveAndWait(tester);
      expect(trip.readAsStringSync(), content.replaceFirst('- 備註', '- 備註2'));
    });

    testWidgets('檔案在畫面載入後被改過：不開編輯畫面，提示並自動重新載入，再點就能編輯', (tester) async {
      await openDayPage(tester, content: content);
      trip.writeAsStringSync(content.replaceFirst('早餐', '別的'));
      await tester.tap(first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('item-view-edit')));
      await settle(tester);
      expect(find.byTooltip('儲存'), findsNothing);
      expect(find.text(staleReloadedMessage), findsOneWidget);

      // 已自動重新載入：關掉檢視畫面，再點一次就能編輯
      if (find.byKey(const Key('item-view-edit')).evaluate().isNotEmpty) {
        await tester.tapAt(const Offset(5, 5));
        await tester.pumpAndSettle();
      }
      expect(find.textContaining('別的'), findsWidgets);
      await tester.tap(first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('item-view-edit')));
      await settle(tester);
      expect(find.byTooltip('儲存'), findsOneWidget);
    });
  });

  testWidgets('行程頁：有時間的日子顯示時間軸，沒有時間的日子維持清單', (tester) async {
    const content =
        '## 📋 行程概要\n\n### 📆 2025/10/18（六）\n- 09:00-10:00 早餐\n- 備註\n\n### 📆 2025/10/19（日）\n- 休息\n';
    await openDetail(tester, content: content);
    expect(find.byKey(const Key('timeline-grid')), findsOneWidget);
    expect(find.byKey(const Key('day-view-toggle')), findsOneWidget);
    expect(find.textContaining('休息'), findsOneWidget);
  });
}

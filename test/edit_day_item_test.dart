import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/edit_day.dart';
import 'support/sync_vault.dart';

void main() {
  setUpEditDayVault();

  group('時間軸上點項目編輯', () {
    const content =
        '## 📋 行程概要\n\n### 📆 2025/10/18（六）\n- 09:00-10:00 早餐\n  - 子項目\n- 備註\n- 11:00 午餐\n';
    final first = find.byKey(const Key('timeline-event-0'));

    /// 點時間軸第一個項目 → 檢視 modal → 鉛筆，進到編輯單日畫面
    Future<void> openPanel(WidgetTester tester) async {
      await openDayPage(tester, content: content);
      await tester.tap(first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('item-view-edit')));
      await waitFor(tester, find.byTooltip('儲存'));
      await tester.pumpAndSettle();
    }

    testWidgets('點項目先開檢視 modal：顯示子項目，關掉後沒有進編輯、不寫檔', (tester) async {
      await openDayPage(tester, content: content);
      await tester.tap(first);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('item-view-dialog')), findsOneWidget);
      expect(find.textContaining('子項目'), findsOneWidget);
      expect(find.byTooltip('儲存'), findsNothing);
      await tester.tap(find.byKey(const Key('item-view-close')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('item-view-dialog')), findsNothing);
      expect(trip.readAsStringSync(), content);
    });

    testWidgets('按鉛筆進單項目編輯頁：標題、時間、說明分開，只有這一項', (tester) async {
      await openPanel(tester);
      expect(find.byKey(const Key('item-view-dialog')), findsNothing);
      expect(find.text('編輯項目'), findsOneWidget);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('item-edit-title')))
            .controller!
            .text,
        '早餐',
      );
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('item-edit-details')))
            .controller!
            .text,
        '子項目',
      );
      expect(find.text('09:00–10:00'), findsOneWidget);
      // 整天清單裡的其他項目不在這一頁
      expect(find.widgetWithText(TextField, '午餐'), findsNothing);
      expect(find.byKey(const Key('item-edit-delete')), findsOneWidget);
      // 沒有改任何東西：儲存是灰的
      final save = tester.widget<IconButton>(
        find.widgetWithIcon(IconButton, Icons.check),
      );
      expect(save.onPressed, isNull);
    });

    testWidgets('改標題：只動那一行，時間與子項目保留；儲存後回到單日頁', (tester) async {
      await openPanel(tester);
      await tester.enterText(find.byKey(const Key('item-edit-title')), '早餐吃飯糰');
      await tester.pump();
      await saveAndWait(tester);
      expect(trip.readAsStringSync(), content.replaceFirst('早餐', '早餐吃飯糰'));
      expect(find.byKey(const Key('day-screen-title')), findsOneWidget);
      expect(find.textContaining('早餐吃飯糰'), findsWidgets);
    });

    testWidgets('改說明：一個空白也是下一層，存檔時正規化成一致的縮排', (tester) async {
      await openPanel(tester);
      await tester.enterText(
        find.byKey(const Key('item-edit-details')),
        'a\n b\nc',
      );
      await tester.pump();
      await saveAndWait(tester);
      expect(
        trip.readAsStringSync(),
        content.replaceFirst('  - 子項目\n', '  - a\n    - b\n  - c\n'),
      );
    });

    testWidgets('縮排按鈕：游標所在那一行往下一層', (tester) async {
      await openPanel(tester);
      await tester.enterText(
        find.byKey(const Key('item-edit-details')),
        'a\nb',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('item-edit-indent')));
      await tester.pump();
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('item-edit-details')))
            .controller!
            .text,
        'a\n  b',
      );
      await saveAndWait(tester);
      expect(
        trip.readAsStringSync(),
        content.replaceFirst('  - 子項目\n', '  - a\n    - b\n'),
      );
    });

    testWidgets('說明框也能引用景點：插在游標處，存檔寫成 wikilink', (tester) async {
      await openPanel(tester);
      await tester.enterText(find.byKey(const Key('item-edit-details')), '去');
      await tester.pump();
      await tester.ensureVisible(
        find.byKey(const Key('item-edit-details-place')),
      );
      await tester.tap(find.byKey(const Key('item-edit-details-place')));
      await waitFor(tester, find.widgetWithText(ListTile, '甲飯店'));
      await tester.tap(find.widgetWithText(ListTile, '甲飯店'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('item-edit-details')))
            .controller!
            .text,
        '去[[list#甲飯店|甲飯店]]',
      );
      await saveAndWait(tester);
      expect(
        trip.readAsStringSync(),
        content.replaceFirst('  - 子項目\n', '  - 去[[list#甲飯店|甲飯店]]\n'),
      );
    });

    testWidgets('檢視 modal 的「新增待辦」：內容預填項目標題、截止日預填那一天，存檔寫進待辦區塊', (tester) async {
      await openDayPage(tester, content: content);
      await tester.tap(first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('item-view-add-todo')));
      await waitFor(tester, find.byKey(const Key('todo-text')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('todo-text')))
            .controller!
            .text,
        '早餐',
      );
      expect(find.textContaining('2025/10/18'), findsWidgets);
      await tester.tap(find.byKey(const Key('todo-save')));
      await tester.pumpAndSettle();
      await settle(tester);
      final text = trip.readAsStringSync();
      expect(text, contains('- [ ] 早餐 📅 2025-10-18'));
      // 行程本身不動
      expect(text, contains('- 09:00-10:00 早餐\n  - 子項目\n- 備註\n- 11:00 午餐'));
    });

    testWidgets('檢視 modal 的「出門提醒」：選提前多久，加一筆帶 #出門 與提醒的待辦', (tester) async {
      await openDayPage(
        tester,
        content: '## 📋 行程概要\n\n### 📆 2099/10/18（六）\n- 09:00-10:00 早餐\n- 備註\n',
      );
      await tester.tap(first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('item-view-add-departure')));
      await waitFor(tester, find.byKey(const Key('departure-lead-30')));
      await tester.tap(find.byKey(const Key('departure-lead-30')));
      await tester.pumpAndSettle();
      await settle(tester);
      final text = trip.readAsStringSync();
      expect(
        text,
        contains('- [ ] 出門：早餐 #出門 📅 2099-10-18 ⏰ 2099-10-18 08:30'),
      );
      // 行程本身不動
      expect(text, contains('- 09:00-10:00 早餐\n- 備註\n'));
    });

    testWidgets('出門提醒：時間已過就不加', (tester) async {
      await openDayPage(tester, content: content);
      await tester.tap(first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('item-view-add-departure')));
      await waitFor(tester, find.byKey(const Key('departure-lead-30')));
      await tester.tap(find.byKey(const Key('departure-lead-30')));
      await tester.pumpAndSettle();
      expect(find.text('這個出門時間已經過了，沒有加提醒'), findsOneWidget);
      expect(trip.readAsStringSync(), isNot(contains('出門')));
    });

    testWidgets('單項目編輯頁的「新增待辦」：用畫面上目前的內容，不用先儲存', (tester) async {
      await openPanel(tester);
      await tester.enterText(find.byKey(const Key('item-edit-title')), '早餐吃飯糰');
      await tester.pump();
      await tester.ensureVisible(find.byKey(const Key('item-edit-add-todo')));
      await tester.tap(find.byKey(const Key('item-edit-add-todo')));
      await waitFor(tester, find.byKey(const Key('todo-text')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('todo-text')))
            .controller!
            .text,
        '早餐吃飯糰',
      );
      await tester.tap(find.byKey(const Key('todo-save')));
      await tester.pumpAndSettle();
      await settle(tester);
      expect(trip.readAsStringSync(), contains('- [ ] 早餐吃飯糰 📅 2025-10-18'));
      // 編輯頁還在、尚未儲存的標題沒被寫進行程
      expect(find.byKey(const Key('item-edit-title')), findsOneWidget);
      expect(trip.readAsStringSync(), contains('- 09:00-10:00 早餐\n'));
    });

    testWidgets('全日開關：打開就拿掉行首時間，子項目不動', (tester) async {
      await openPanel(tester);
      await tester.tap(find.byKey(const Key('item-edit-all-day')));
      await tester.pump();
      expect(find.byKey(const Key('item-edit-time')), findsNothing);
      await saveAndWait(tester);
      expect(
        trip.readAsStringSync(),
        content.replaceFirst('- 09:00-10:00 早餐', '- 早餐'),
      );
    });

    testWidgets('刪除：含子項目先確認，確認後連子項目一起刪', (tester) async {
      await openPanel(tester);
      await tester.tap(find.byKey(const Key('item-edit-delete')));
      await tester.pumpAndSettle();
      expect(find.text('刪除這個項目與它的 1 個子項目？'), findsOneWidget);
      await tester.tap(find.byKey(const Key('item-edit-delete-confirm')));
      for (
        var i = 0;
        i < 300 && find.byTooltip('儲存').evaluate().isNotEmpty;
        i++
      ) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      await tester.pumpAndSettle();
      expect(
        trip.readAsStringSync(),
        content.replaceFirst('- 09:00-10:00 早餐\n  - 子項目\n', ''),
      );
    });

    testWidgets('沒有修改就返回：直接回到單日頁，不寫檔', (tester) async {
      await openPanel(tester);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byTooltip('儲存'), findsNothing);
      expect(find.byKey(const Key('day-screen-title')), findsOneWidget);
      expect(trip.readAsStringSync(), content);
    });

    testWidgets('改了內容按返回：確認放棄後才離開，不寫檔', (tester) async {
      await openPanel(tester);
      await tester.enterText(find.byKey(const Key('item-edit-title')), '亂改');
      await tester.pump();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('放棄修改？'), findsOneWidget);
      await tester.tap(find.text('放棄'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('儲存'), findsNothing);
      expect(trip.readAsStringSync(), content);
    });
  });
}

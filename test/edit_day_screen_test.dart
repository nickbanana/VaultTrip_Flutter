import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/views/itinerary/day_item_actions.dart'
    show staleReloadedMessage;
import 'package:vault_trip/views/itinerary/edit_day_screen.dart'
    show sectionNotEditableMessage;

import 'support/edit_day.dart';
import 'support/sync_vault.dart';

void main() {
  setUpEditDayVault();

  testWidgets('區塊編輯：改項目文字、引用景點接在選取的項目之後', (tester) async {
    await openDetail(tester);
    await tester.tap(find.byTooltip(editDay1));
    await waitFor(tester, find.byTooltip('儲存'));

    final field = find.byType(TextField);
    expect(tester.widget<TextField>(field).controller!.text, '早餐');
    await tester.enterText(field, '早餐吃飯糰');
    await tester.pump();

    await tester.tap(find.text('引用景點'));
    await waitFor(tester, find.widgetWithText(ListTile, '甲飯店'));
    await tester.tap(find.widgetWithText(ListTile, '甲飯店'));
    await tester.pumpAndSettle();
    // 景點引用顯示成景點卡片，不是輸入框
    expect(find.widgetWithText(ListTile, '甲飯店'), findsOneWidget);
    expect(find.text('list · 🏨 住宿'), findsOneWidget);

    await saveAndWait(tester);

    expect(
      trip.readAsStringSync(),
      editDayTrip.replaceFirst('- 早餐', '- 早餐吃飯糰\n- [[list#甲飯店|甲飯店]]'),
    );
    // 回到行程頁，顯示最新內容
    expect(find.byTooltip('儲存'), findsNothing);
    expect(find.textContaining('甲飯店'), findsOneWidget);
  });

  testWidgets('區塊編輯：點項目以外的空白處，項目取消選取並收起鍵盤', (tester) async {
    await openDetail(tester);
    await tester.tap(find.byTooltip(editDay1));
    await waitFor(tester, find.byTooltip('儲存'));

    final field = find.byType(TextField);
    await tester.tap(field);
    await tester.pumpAndSettle();
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
      isTrue,
    );

    // 清單最下面項目之外的空白處
    final bottom = tester.getBottomLeft(
      find.byKey(const Key('edit-day-blank')),
    );
    await tester.tapAt(bottom + const Offset(40, -8));
    await tester.pumpAndSettle();
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
      isFalse,
    );
  });

  testWidgets('依時間排序：只在編輯畫面內調整順序，儲存後寫入，時間與內容不變', (tester) async {
    const content =
        '## 📋 行程概要\n\n### 📆 2025/10/18（六）\n- 10:00-11:00 B\n- 備註\n- 9:00 A\n';
    await openDetail(tester, content: content);
    await tester.tap(find.byTooltip(editDay1));
    await waitFor(tester, find.byTooltip('儲存'));

    expect(find.byKey(const Key('time-overlap-hint')), findsNothing);
    await tester.tap(find.byKey(const Key('sort-by-time')));
    await tester.pumpAndSettle();
    // 排好之後按鈕消失
    expect(find.byKey(const Key('sort-by-time')), findsNothing);

    await saveAndWait(tester);
    expect(
      trip.readAsStringSync(),
      content.replaceFirst(
        '- 10:00-11:00 B\n- 備註\n- 9:00 A\n',
        '- 9:00 A\n- 備註\n- 10:00-11:00 B\n',
      ),
    );
  });

  testWidgets('編輯畫面：時間重疊時顯示提示', (tester) async {
    const content =
        '## 📋 行程概要\n\n### 📆 2025/10/18（六）\n- 09:00-10:30 A\n- 10:00-11:00 B\n';
    await openDetail(tester, content: content);
    await tester.tap(find.byTooltip(editDay1));
    await waitFor(tester, find.byTooltip('儲存'));
    expect(find.byKey(const Key('time-overlap-hint')), findsOneWidget);
    expect(find.byKey(const Key('sort-by-time')), findsNothing);
  });

  testWidgets('新增項目、刪除含子項目的項目（先確認）、原文原樣保留', (tester) async {
    const content =
        '## 📋 行程概要\n\n### 📆 2025/10/18（六）\n\n- 甲\n  - 甲1\n\n| 表 |\n|---|\n\n- 乙\n';
    await openDetail(tester, content: content);
    await tester.tap(find.byTooltip('編輯 📆 2025/10/18（六）'));
    await waitFor(tester, find.byTooltip('儲存'));
    expect(find.text('已原樣保留'), findsOneWidget);

    // 刪除「甲」：要連同子項目一起，先確認
    await tester.tap(find.byTooltip('更多').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('刪除'));
    await tester.pumpAndSettle();
    expect(find.text('刪除這個項目與它的 1 個子項目？'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, '刪除'));
    await tester.pumpAndSettle();

    // 新增項目接在最後
    await tester.tap(find.text('新增項目'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '丙');
    await tester.pump();

    await saveAndWait(tester);
    expect(
      trip.readAsStringSync(),
      '## 📋 行程概要\n\n### 📆 2025/10/18（六）\n\n| 表 |\n|---|\n\n- 乙\n- 丙\n',
    );
  });

  testWidgets('原文模式：在游標處引用景點；切回區塊編輯不遺失修改', (tester) async {
    await openDetail(tester);
    await tester.tap(find.byTooltip(editDay1));
    await waitFor(tester, find.byTooltip('儲存'));
    await tester.tap(find.byTooltip('顯示原文'));
    await settle(tester, 5);

    final field = find.byType(TextField);
    expect(tester.widget<TextField>(field).controller!.text, '- 早餐');
    // 游標放在「- 」之後
    await tester.enterText(field, '- 早餐');
    tester.widget<TextField>(field).controller!.selection =
        const TextSelection.collapsed(offset: 2);
    await tester.tap(find.text('引用景點'));
    await waitFor(tester, find.widgetWithText(ListTile, '甲飯店'));
    await tester.tap(find.widgetWithText(ListTile, '甲飯店'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(field).controller!.text,
      '- [[list#甲飯店|甲飯店]]早餐',
    );

    await tester.tap(find.byTooltip('區塊編輯'));
    await settle(tester, 5);
    // 整行不是只有連結，仍是一般項目
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '[[list#甲飯店|甲飯店]]早餐',
    );

    await saveAndWait(tester);
    expect(
      trip.readAsStringSync(),
      editDayTrip.replaceFirst('- 早餐', '- [[list#甲飯店|甲飯店]]早餐'),
    );
  });

  testWidgets('沒有修改就儲存：不寫檔', (tester) async {
    await openDetail(tester);
    final before = trip.statSync().modified;
    await tester.tap(find.byTooltip(editDay1));
    await waitFor(tester, find.byTooltip('儲存'));
    await saveAndWait(tester);
    expect(trip.readAsStringSync(), editDayTrip);
    expect(trip.statSync().modified, before);
  });

  testWidgets('有修改按返回：確認後才放棄', (tester) async {
    await openDetail(tester);
    await tester.tap(find.byTooltip(editDay1));
    await waitFor(tester, find.byTooltip('儲存'));
    await tester.enterText(find.byType(TextField), '改過');
    await tester.pump();

    await tester.binding.handlePopRoute();
    await settle(tester, 5);
    expect(find.text('放棄修改？'), findsOneWidget);

    await tester.tap(find.text('繼續編輯'));
    await settle(tester, 5);
    expect(find.byTooltip('儲存'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await settle(tester, 5);
    await tester.tap(find.text('放棄'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('儲存'), findsNothing);
    expect(trip.readAsStringSync(), editDayTrip);
  });

  testWidgets('檔案在開啟編輯前被改過：提示內容已變更，不開編輯畫面', (tester) async {
    await openDetail(tester);
    trip.writeAsStringSync(editDayTrip.replaceFirst('早餐', '早午餐'));
    await tester.tap(find.byTooltip(editDay1));
    await waitFor(tester, find.text(staleReloadedMessage));
    expect(find.text(staleReloadedMessage), findsOneWidget);
    expect(find.byTooltip('儲存'), findsNothing);
  });
  testWidgets('新增一天：預設最後一天的下一天、依日期寫入，然後開啟編輯', (tester) async {
    await openDetail(tester);
    await tester.tap(find.text('新增一天'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await waitFor(tester, find.byTooltip('儲存'));

    expect(
      trip.readAsStringSync(),
      editDayTrip.replaceFirst('- 休息\n', '- 休息\n\n### 📆 2025/10/20（一）\n'),
    );
    expect(find.text('### 📆 2025/10/20（一）'), findsNothing);
  });

  testWidgets('刪除一天：先確認，確認後連內容一起刪', (tester) async {
    await openDetail(tester);
    await tester.tap(find.byTooltip('更多 📆 2025/10/18（六）'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('刪除這一天'));
    await tester.pumpAndSettle();
    expect(find.text('會一併刪除底下 1 行內容，無法復原。'), findsOneWidget);

    // 取消：檔案不變
    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await settle(tester, 5);
    expect(trip.readAsStringSync(), editDayTrip);

    await tester.tap(find.byTooltip('更多 📆 2025/10/18（六）'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('刪除這一天'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, '刪除'));
    await settle(tester);

    expect(
      trip.readAsStringSync(),
      editDayTrip.replaceFirst('### 📆 2025/10/18（六）\n- 早餐\n\n', ''),
    );
    expect(find.byTooltip(editDay1), findsNothing);
  });

  testWidgets('刪除一天：內容在讀取後被改過就中止，不寫入', (tester) async {
    await openDetail(tester);
    final changed = editDayTrip.replaceFirst('- 早餐', '- 別處改過');
    trip.writeAsStringSync(changed);
    await tester.tap(find.byTooltip('更多 📆 2025/10/18（六）'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('刪除這一天'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, '刪除'));
    await settle(tester);

    expect(trip.readAsStringSync(), changed);
    expect(find.text(staleReloadedMessage), findsOneWidget);
  });
  const withNotes =
      '## 📋 行程概要\n\n### 📆 2025/10/18（六）\n- 早餐\n\n## 📎 備註\n- 擁擠\n';

  testWidgets('編輯其他區塊：改備註、只動該區塊', (tester) async {
    await openDetail(tester, content: withNotes);
    await tester.tap(find.byTooltip('編輯 📎 備註'));
    await waitFor(tester, find.byTooltip('儲存'));

    final field = find.byType(TextField);
    expect(tester.widget<TextField>(field).controller!.text, '擁擠');
    await tester.enterText(field, '擁擠，注意財物');
    await tester.pump();
    await saveAndWait(tester);

    expect(trip.readAsStringSync(), withNotes.replaceFirst('擁擠', '擁擠，注意財物'));
    expect(find.textContaining('注意財物'), findsOneWidget);
  });

  testWidgets('編輯其他區塊：行程概要不是文字區塊，沒有區塊編輯鈕', (tester) async {
    await openDetail(tester, content: withNotes);
    expect(find.byTooltip('編輯 📋 行程概要'), findsNothing);
    expect(find.byTooltip('編輯 📎 備註'), findsOneWidget);
  });

  testWidgets('編輯其他區塊：同名區塊出現多次時不開編輯畫面', (tester) async {
    final twin = '$withNotes\n## 📎 備註\n- 乙\n';
    await openDetail(tester, content: twin);
    await tester.tap(find.byTooltip('編輯 📎 備註'));
    await settle(tester);
    expect(find.text('這個區塊在檔案裡出現多次，請到 Obsidian 修改'), findsOneWidget);
    expect(find.byTooltip('儲存'), findsNothing);
    expect(trip.readAsStringSync(), twin);
  });

  testWidgets('編輯其他區塊：開啟前內容被改過，提示並不開編輯畫面', (tester) async {
    await openDetail(tester, content: withNotes);
    // 區塊標題被別處改掉
    trip.writeAsStringSync(withNotes.replaceFirst('📎 備註', '📎 別的'));
    await tester.tap(find.byTooltip('編輯 📎 備註'));
    await settle(tester);
    expect(find.text(sectionNotEditableMessage), findsOneWidget);
    expect(find.byTooltip('儲存'), findsNothing);
  });
}

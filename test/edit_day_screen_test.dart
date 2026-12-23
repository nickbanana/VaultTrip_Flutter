import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';
import 'package:vault_trip/states/settings_state.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';
import 'package:vault_trip/views/itinerary/edit_day_screen.dart'
    show dayNotEditableMessage, sectionNotEditableMessage;
import 'package:vault_trip/views/itinerary/itinerary_detail_screen.dart';

class _FakeSettings extends SettingsNotifier {
  final String vaultPath;
  _FakeSettings(this.vaultPath);

  @override
  Future<SettingsState> build() async =>
      SettingsState(vaultPath: vaultPath, isLoading: false);
}

const _trip =
    '# 行程\n\n## 📋 行程概要\n\n\n### 📆 2025/10/18（六）\n- 早餐\n\n### 📆 2025/10/19（日）\n- 休息\n\n\n## 📎 備註\n\n手寫\n';
const _list = '## 🏨 住宿\n\n\n### 甲飯店\n- 備註：\n';
const _editDay1 = '編輯 📆 2025/10/18（六）';

void main() {
  final schemaSource = File(
    'assets/schemas/trip_schema_v1.yml',
  ).readAsStringSync();
  late Directory vault;
  late File trip;

  setUp(() async {
    vault = await Directory.systemTemp.createTemp('vault_trip_edit_day_test');
    addTearDown(() => vault.delete(recursive: true));
    trip = File('${vault.path}/trip.md')..writeAsStringSync(_trip);
    File('${vault.path}/list.md').writeAsStringSync(_list);
  });

  // 真實的檔案 IO 不會跟著假時鐘前進；每一步 await 都要 pump 一次才會往下走
  Future<void> settle(WidgetTester tester, [int times = 40]) async {
    for (var i = 0; i < times; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  /// 等到 [finder] 出現（讀檔是真實 IO，慢的機器要等比較久）
  Future<void> waitFor(WidgetTester tester, Finder finder) async {
    for (var i = 0; i < 300 && finder.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pump(const Duration(milliseconds: 400));
  }

  /// 按儲存，等到編輯畫面真的關閉（寫檔是真實 IO，慢的機器要等比較久）
  Future<void> saveAndWait(WidgetTester tester) async {
    await tester.tap(find.byTooltip('儲存'));
    for (
      var i = 0;
      i < 300 && find.byTooltip('儲存').evaluate().isNotEmpty;
      i++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle();
  }

  Future<void> openDetail(WidgetTester tester, {String content = _trip}) async {
    trip.writeAsStringSync(content);
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final note =
        SchemaParser(
              SchemaLoader().parse(schemaSource),
            ).parse(filePath: 'trip.md', content: content)
            as ItineraryNote;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsProvider.overrideWith(() => _FakeSettings(vault.path)),
          builtInSchemaSourceProvider.overrideWith((ref) async => schemaSource),
        ],
        child: MaterialApp(
          builder: legacyMaterialBridge,
          home: ItineraryDetailScreen(note: note),
        ),
      ),
    );
    await settle(tester);
  }

  /// 開行程頁，再進第一天的單日頁，時間軸縮放選「小」（每小時 56，方便算拖曳距離）。
  /// 項目層級的編輯（點項目、點空白新增、拖曳、調時長）都在單日頁。
  Future<void> openDayPage(
    WidgetTester tester, {
    String content = _trip,
  }) async {
    await openDetail(tester, content: content);
    await tester.tap(find.byKey(const Key('open-day-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('day-zoom')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('day-zoom-0')));
    await tester.pumpAndSettle();
  }

  testWidgets('區塊編輯：改項目文字、引用景點接在選取的項目之後', (tester) async {
    await openDetail(tester);
    await tester.tap(find.byTooltip(_editDay1));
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
      _trip.replaceFirst('- 早餐', '- 早餐吃飯糰\n- [[list#甲飯店|甲飯店]]'),
    );
    // 回到行程頁，顯示最新內容
    expect(find.byTooltip('儲存'), findsNothing);
    expect(find.textContaining('甲飯店'), findsOneWidget);
  });

  testWidgets('區塊編輯：點項目以外的空白處，項目取消選取並收起鍵盤', (tester) async {
    await openDetail(tester);
    await tester.tap(find.byTooltip(_editDay1));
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

  testWidgets('時間：全日改成有時間，寫成行首前綴；再改回全日就拿掉', (tester) async {
    await openDetail(tester);
    await tester.tap(find.byTooltip(_editDay1));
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
      _trip.replaceFirst('- 早餐', '- 09:00 早餐吃飯糰'),
    );

    // 再開一次：全日打開 → 拿掉時間
    await tester.tap(find.byTooltip(_editDay1));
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
    expect(trip.readAsStringSync(), _trip.replaceFirst('- 早餐', '- 早餐吃飯糰'));
  });

  testWidgets('時間：已有起訖的項目顯示範圍，沒動就不寫檔；取消不改', (tester) async {
    const content = '## 📋 行程概要\n\n### 📆 2025/10/18（六）\n- 9:00 ~ 10:30 早餐\n';
    await openDetail(tester, content: content);
    await tester.tap(find.byTooltip(_editDay1));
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
    await tester.tap(find.byTooltip(_editDay1));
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
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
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

    testWidgets('檔案在畫面載入後被改過：提示內容已變更，不開編輯畫面', (tester) async {
      await openDayPage(tester, content: content);
      trip.writeAsStringSync(content.replaceFirst('早餐', '別的'));
      await tester.tap(first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('item-view-edit')));
      await settle(tester);
      expect(find.byTooltip('儲存'), findsNothing);
      expect(find.text(dayNotEditableMessage), findsOneWidget);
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

  testWidgets('依時間排序：只在編輯畫面內調整順序，儲存後寫入，時間與內容不變', (tester) async {
    const content =
        '## 📋 行程概要\n\n### 📆 2025/10/18（六）\n- 10:00-11:00 B\n- 備註\n- 9:00 A\n';
    await openDetail(tester, content: content);
    await tester.tap(find.byTooltip(_editDay1));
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
    await tester.tap(find.byTooltip(_editDay1));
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
    await tester.tap(find.byTooltip(_editDay1));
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
      _trip.replaceFirst('- 早餐', '- [[list#甲飯店|甲飯店]]早餐'),
    );
  });

  testWidgets('沒有修改就儲存：不寫檔', (tester) async {
    await openDetail(tester);
    final before = trip.statSync().modified;
    await tester.tap(find.byTooltip(_editDay1));
    await waitFor(tester, find.byTooltip('儲存'));
    await saveAndWait(tester);
    expect(trip.readAsStringSync(), _trip);
    expect(trip.statSync().modified, before);
  });

  testWidgets('有修改按返回：確認後才放棄', (tester) async {
    await openDetail(tester);
    await tester.tap(find.byTooltip(_editDay1));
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
    expect(trip.readAsStringSync(), _trip);
  });

  testWidgets('檔案在開啟編輯前被改過：提示內容已變更，不開編輯畫面', (tester) async {
    await openDetail(tester);
    trip.writeAsStringSync(_trip.replaceFirst('早餐', '早午餐'));
    await tester.tap(find.byTooltip(_editDay1));
    await waitFor(tester, find.text(dayNotEditableMessage));
    expect(find.text(dayNotEditableMessage), findsOneWidget);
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
      _trip.replaceFirst('- 休息\n', '- 休息\n\n### 📆 2025/10/20（一）\n'),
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
    expect(trip.readAsStringSync(), _trip);

    await tester.tap(find.byTooltip('更多 📆 2025/10/18（六）'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('刪除這一天'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, '刪除'));
    await settle(tester);

    expect(
      trip.readAsStringSync(),
      _trip.replaceFirst('### 📆 2025/10/18（六）\n- 早餐\n\n', ''),
    );
    expect(find.byTooltip(_editDay1), findsNothing);
  });

  testWidgets('刪除一天：內容在讀取後被改過就中止，不寫入', (tester) async {
    await openDetail(tester);
    final changed = _trip.replaceFirst('- 早餐', '- 別處改過');
    trip.writeAsStringSync(changed);
    await tester.tap(find.byTooltip('更多 📆 2025/10/18（六）'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('刪除這一天'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, '刪除'));
    await settle(tester);

    expect(trip.readAsStringSync(), changed);
    expect(find.text(dayNotEditableMessage), findsOneWidget);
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

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/providers/day_view_mode_provider.dart';
import 'package:vault_trip/services/schema/section_patcher.dart';
import 'package:vault_trip/services/schema/stay_place.dart';
import 'package:vault_trip/views/itinerary/day_screen.dart';

import 'regressions/screen_harness.dart';
import 'support/fakes.dart';
import 'support/map_view.dart';
import 'support/sync_vault.dart';

const _path = '行程-0316加碼一天.md';
const _old = '- 示範膠囊旅館（備選，還沒決定）';

void main() {
  group('linkStayText', () {
    const link = '[[P#甲|甲]]';
    for (final (name, text, expected) in [
      ('原文當顯示名稱', '甲飯店（含早餐）', '[[P#甲|甲飯店（含早餐）]]'),
      ('核取方塊留在外面', '[x] 甲飯店', '[x] [[P#甲|甲飯店]]'),
      ('連結的特殊字元', '甲 | [本館]', '[[P#甲|甲    本館]]'),
      ('指錯的連結只換目標', '[[P#錯|甲店]]（含早餐）', '[[P#甲|甲店]]（含早餐）'),
      ('指錯的連結沒有顯示名稱', '[[P#錯]]', '[[P#甲|錯]]'),
      ('有網址時加在前面', '[甲店](https://a.b)', '[[P#甲|甲]] [甲店](https://a.b)'),
    ]) {
      test(name, () => expect(linkStayText(text, link), expected));
    }
  });

  group('replaceStayText', () {
    String replace(String content) => replaceStayText(
      content: content,
      schema: builtInSchema,
      text: '甲',
      replacement: '乙',
    );

    test('只改住宿區塊最上層、寫法相同的行，其餘逐字不動（含 CRLF）', () {
      const before =
          '## 🛏️ 住宿\r\n\r\n* 甲  \r\n  - 甲\r\n\r\n- 甲飯店\r\n- 甲\r\n\r\n## 📝 備註\r\n\r\n- 甲\r\n';
      expect(
        replace(before),
        '## 🛏️ 住宿\r\n\r\n* 乙\r\n  - 甲\r\n\r\n- 甲飯店\r\n- 乙\r\n\r\n## 📝 備註\r\n\r\n- 甲\r\n',
      );
    });

    test('那一行已經不在就不改', () {
      expect(
        () => replace('## 🛏️ 住宿\n\n- 丙\n'),
        throwsA(isA<SectionNotFoundException>()),
      );
    });
  });

  group('今晚住宿卡片', () {
    late Vault vault;
    setUp(() {
      useFakeGoogleMaps();
      vault = sampleVault();
    });

    Future<void> open(WidgetTester tester) => vault.pump(
      tester,
      DayScreen(
        note: itineraryOf(vault.read(_path), _path),
        section: '📋 行程概要',
        index: 0,
      ),
      size: const Size(900, 2400),
      extra: [
        initialDayViewModeProvider.overrideWithValue(DayViewMode.timeline),
      ],
    );

    final hint = find.byKey(const Key('day-stay-link-1'));

    Future<void> pick(WidgetTester tester) async {
      await tester.ensureVisible(hint);
      await tester.tap(hint);
      await settle(tester);
      await tester.tap(find.widgetWithText(ListTile, '示範飯店'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('stay-link-dialog')), findsOneWidget);
    }

    testWidgets('只有對不到的提示；確認後改成連結，提示消失', (tester) async {
      await open(tester);
      expect(find.byKey(const Key('day-stay-link-0')), findsNothing);
      final before = vault.read(_path);
      await pick(tester);
      await tester.tap(find.byKey(const Key('stay-link-confirm')));
      await settle(tester);
      expect(
        vault.read(_path),
        before.replaceFirst(_old, '- [[景點-東京#示範飯店|示範膠囊旅館（備選，還沒決定）]]'),
      );
      expect(hint, findsNothing);
    });

    testWidgets('取消不改檔案', (tester) async {
      await open(tester);
      final before = vault.read(_path);
      await pick(tester);
      await tester.tap(find.text('取消'));
      await settle(tester);
      expect(vault.read(_path), before);
      expect(hint, findsOneWidget);
    });

    testWidgets('確認前檔案被改過：不寫入，重新載入', (tester) async {
      await open(tester);
      await pick(tester);
      final changed = vault.read(_path).replaceFirst(_old, '- 別間旅館');
      vault.write(_path, changed);
      await tester.tap(find.byKey(const Key('stay-link-confirm')));
      await settle(tester);
      expect(vault.read(_path), changed);
      expect(find.textContaining('別間旅館'), findsWidgets);
    });

    testWidgets('寫法相同的兩筆：確認視窗說明會一起改', (tester) async {
      vault.write(
        _path,
        '${vault.read(_path)}$_old\n  - 入住：2027-03-20\n  - 退房：2027-03-21\n',
      );
      await open(tester);
      await pick(tester);
      expect(find.textContaining('有 2 筆寫法相同的住宿'), findsOneWidget);
      await tester.tap(find.byKey(const Key('stay-link-confirm')));
      await settle(tester);
      expect(vault.read(_path), isNot(contains(_old)));
    });

    testWidgets('一份景點清單都沒有：不提示；窄螢幕大字不溢出', (tester) async {
      await open(tester);
      tester.view.physicalSize = const Size(360, 1600);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      vault.write('景點-東京.md', '## 📝 備註\n');
      await open(tester);
      expect(find.byKey(const Key('day-stay-box')), findsOneWidget);
      expect(hint, findsNothing);
    });
  });
}

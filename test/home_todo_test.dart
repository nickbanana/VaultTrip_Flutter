import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/states/settings_state.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';
import 'package:vault_trip/views/home/home_screen.dart';

class _FakeSettings extends SettingsNotifier {
  final String vaultPath;
  _FakeSettings(this.vaultPath);

  @override
  Future<SettingsState> build() async =>
      SettingsState(vaultPath: vaultPath, isLoading: false);
}

String _note(String title, String todos, {String day = '2025/10/18（六）'}) =>
    '# $title\n\n## 📋 行程概要\n\n\n### 📆 $day\n- 早餐\n\n'
    '## ✅ 待辦事項\n\n$todos\n## 📎 備註\n\n手寫\n';

const _todosA =
    '- [ ] 沒有日期的事\n'
    '- [ ] 訂晚餐 📅 2025-10-18\n'
    '- [ ] 逾期的事 📅 2025-10-10\n'
    '- [x] 辦網卡 📅 2025-10-01\n';
const _todosB = '- [ ] 買票 🛫 2025-10-15 📅 2025-10-20\n';

void main() {
  final builtIn = File('assets/schemas/trip_schema_v1.yml').readAsStringSync();
  late Directory vault;

  setUp(() async {
    vault = await Directory.systemTemp.createTemp('vault_trip_home_todo');
    addTearDown(() => vault.delete(recursive: true));
    File('${vault.path}/a.md').writeAsStringSync(_note('行程甲', _todosA));
    File(
      '${vault.path}/b.md',
    ).writeAsStringSync(_note('行程乙', _todosB, day: '2025/10/20（一）'));
  });

  Future<void> settle(WidgetTester tester, [int times = 40]) async {
    for (var i = 0; i < times; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  /// 寫檔是真的檔案 IO，慢的機器上固定次數的 pump 不夠；輪詢到檔案變成預期內容才比對
  Future<void> waitForFile(
    WidgetTester tester,
    File file,
    bool Function(String) ok,
  ) async {
    for (var i = 0; i < 300 && !ok(file.readAsStringSync()); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> waitFor(WidgetTester tester, Finder finder) async {
    for (var i = 0; i < 300 && finder.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> openHome(
    WidgetTester tester, {
    DateTime? now,
    String? vaultSchema,
  }) async {
    if (vaultSchema != null) {
      File('${vault.path}/schema.yml').writeAsStringSync(vaultSchema);
    }
    tester.view.physicalSize = const Size(900, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsProvider.overrideWith(() => _FakeSettings(vault.path)),
          builtInSchemaSourceProvider.overrideWith((ref) async => builtIn),
        ],
        child: MaterialApp(
          builder: legacyMaterialBridge,
          home: HomeScreen(clock: () => now ?? DateTime(2025, 10, 17, 9)),
        ),
      ),
    );
    await waitFor(tester, find.text('待辦事項'));
    await settle(tester, 10);
  }

  testWidgets('彙整所有行程的待辦：分組、標示來源，已完成的收起', (tester) async {
    await openHome(tester);
    expect(find.text('待辦事項'), findsOneWidget);
    // 進行中：逾期的、買票（🛫 已開始）；還沒到：訂晚餐；沒有日期
    expect(find.text('進行中'), findsOneWidget);
    expect(find.text('還沒到'), findsOneWidget);
    expect(find.text('沒有日期'), findsOneWidget);
    double y(String text) => tester.getTopLeft(find.textContaining(text)).dy;
    expect(y('逾期的事'), lessThan(y('訂晚餐')));
    expect(y('買票'), lessThan(y('訂晚餐')));
    expect(y('訂晚餐'), lessThan(y('沒有日期的事')));
    // 來源
    expect(find.text('行程甲'), findsWidgets);
    expect(find.text('行程乙'), findsOneWidget);
    // 已完成預設收起
    expect(find.textContaining('辦網卡'), findsNothing);
    await tester.tap(find.byKey(const Key('home-todo-done-toggle')));
    await tester.pumpAndSettle();
    expect(find.textContaining('辦網卡'), findsOneWidget);
  });

  testWidgets('在首頁勾選：只改那一份行程的那一行', (tester) async {
    await openHome(tester);
    final target = find.ancestor(
      of: find.textContaining('買票'),
      matching: find.byType(Row),
    );
    await tester.tap(
      find.descendant(of: target.first, matching: find.byType(Checkbox)),
    );
    await tester.pumpAndSettle();
    await waitForFile(
      tester,
      File('${vault.path}/b.md'),
      (t) => t.contains('[x]'),
    );
    expect(
      File('${vault.path}/b.md').readAsStringSync(),
      _note('行程乙', _todosB.replaceFirst('[ ]', '[x]'), day: '2025/10/20（一）'),
    );
    expect(
      File('${vault.path}/a.md').readAsStringSync(),
      _note('行程甲', _todosA),
    );
  });

  testWidgets('新增：多份行程時先選哪一份', (tester) async {
    await openHome(tester);
    await tester.tap(find.byKey(const Key('home-todo-add')));
    await waitFor(tester, find.text('新增到哪一份行程？'));
    await tester.pumpAndSettle();
    expect(find.text('新增到哪一份行程？'), findsOneWidget);
    // 選項依筆記順序：甲、乙
    await tester.tap(find.byKey(const Key('home-todo-note-1')));
    await waitFor(tester, find.byKey(const Key('todo-text')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('todo-text')), '訂飯店');
    await tester.pump();
    await tester.tap(find.byKey(const Key('todo-save')));
    await tester.pumpAndSettle();
    await waitForFile(
      tester,
      File('${vault.path}/b.md'),
      (t) => t.contains('訂飯店'),
    );
    expect(
      File('${vault.path}/b.md').readAsStringSync(),
      _note('行程乙', '$_todosB- [ ] 訂飯店\n', day: '2025/10/20（一）'),
    );
    expect(
      File('${vault.path}/a.md').readAsStringSync(),
      _note('行程甲', _todosA),
    );
  });

  testWidgets('「還沒到」超過 5 筆：只顯示日期最近的 5 筆，可展開全部', (tester) async {
    final many = [
      for (var i = 1; i <= 8; i++) '- [ ] 未來的事$i 📅 2025-11-0$i\n',
    ].join();
    File('${vault.path}/a.md').writeAsStringSync(_note('行程甲', many));
    File('${vault.path}/b.md').deleteSync();
    await openHome(tester);
    for (var i = 1; i <= 5; i++) {
      expect(find.textContaining('未來的事$i'), findsOneWidget);
    }
    expect(find.textContaining('未來的事6'), findsNothing);
    expect(find.text('還有 3 筆，顯示全部'), findsOneWidget);
    await tester.tap(find.byKey(const Key('home-todo-upcoming-toggle')));
    await tester.pumpAndSettle();
    expect(find.textContaining('未來的事8'), findsOneWidget);
    expect(find.text('只顯示最近 5 筆'), findsOneWidget);
    await tester.tap(find.byKey(const Key('home-todo-upcoming-toggle')));
    await tester.pumpAndSettle();
    expect(find.textContaining('未來的事8'), findsNothing);
  });

  testWidgets('出發前倒數期間也顯示待辦', (tester) async {
    await openHome(tester, now: DateTime(2025, 10, 1));
    expect(find.text('距離出發還有'), findsOneWidget);
    expect(find.text('待辦事項'), findsOneWidget);
  });

  testWidgets('只有一份行程：新增直接開面板，不用選', (tester) async {
    File('${vault.path}/b.md').deleteSync();
    await openHome(tester);
    await tester.tap(find.byKey(const Key('home-todo-add')));
    await waitFor(tester, find.byKey(const Key('todo-text')));
    expect(find.text('新增到哪一份行程？'), findsNothing);
  });

  testWidgets('還沒有任何待辦：顯示說明與新增', (tester) async {
    File('${vault.path}/a.md').writeAsStringSync(_note('行程甲', ''));
    File('${vault.path}/b.md').deleteSync();
    await openHome(tester);
    expect(find.text('還沒有待辦事項。'), findsOneWidget);
    expect(find.byKey(const Key('home-todo-add')), findsOneWidget);
  });

  testWidgets('旅途資料夾的舊 schema 沒有待辦區塊：首頁不顯示待辦', (tester) async {
    final old = builtIn.replaceFirst(
      RegExp(r'      # 待辦事項.*?        todos: true\n', dotAll: true),
      '',
    );
    await openHome(tester, vaultSchema: old);
    // 等首頁載入完成（今天的標題出現）
    await waitFor(tester, find.textContaining('今天', findRichText: true));
    expect(find.text('待辦事項'), findsNothing);
  });
}

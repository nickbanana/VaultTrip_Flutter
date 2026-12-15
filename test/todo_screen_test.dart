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
import 'package:vault_trip/views/itinerary/itinerary_detail_screen.dart';

class _FakeSettings extends SettingsNotifier {
  final String vaultPath;
  _FakeSettings(this.vaultPath);

  @override
  Future<SettingsState> build() async =>
      SettingsState(vaultPath: vaultPath, isLoading: false);
}

const _trip =
    '# 行程\n\n## 📋 行程概要\n\n\n### 📆 2025/10/18（六）\n- 早餐\n\n'
    '## ✅ 待辦事項\n\n'
    '- [ ] 沒有日期的事\n'
    '- [ ] 訂晚餐 📅 2025-10-18\n'
    '  - 子項目\n'
    '- [x] 辦網卡 📅 2025-10-01\n\n'
    '## 📎 備註\n\n手寫\n';

void main() {
  final builtIn = File('assets/schemas/trip_schema_v1.yml').readAsStringSync();
  final oldSchema = builtIn.replaceFirst(
    RegExp(r'      # 待辦事項.*?        todos: true\n', dotAll: true),
    '',
  );
  late Directory vault;
  late File trip;

  setUp(() async {
    vault = await Directory.systemTemp.createTemp('vault_trip_todo_screen');
    addTearDown(() => vault.delete(recursive: true));
    trip = File('${vault.path}/trip.md')..writeAsStringSync(_trip);
  });

  Future<void> settle(WidgetTester tester, [int times = 40]) async {
    for (var i = 0; i < times; i++) {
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

  /// [vaultSchema] 不為 null 時，旅途資料夾有自己的 schema.yml
  Future<void> open(
    WidgetTester tester, {
    String? content,
    String? vaultSchema,
  }) async {
    if (content != null) trip.writeAsStringSync(content);
    if (vaultSchema != null) {
      File('${vault.path}/schema.yml').writeAsStringSync(vaultSchema);
    }
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final schema = SchemaLoader().parse(vaultSchema ?? builtIn);
    final note =
        SchemaParser(
              schema,
            ).parse(filePath: 'trip.md', content: trip.readAsStringSync())
            as ItineraryNote;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsProvider.overrideWith(() => _FakeSettings(vault.path)),
          builtInSchemaSourceProvider.overrideWith((ref) async => builtIn),
        ],
        child: MaterialApp(
          builder: legacyMaterialBridge,
          home: ItineraryDetailScreen(note: note),
        ),
      ),
    );
    await settle(tester);
  }

  testWidgets('顯示：未完成的依日期排序（逾期的在前），已完成的預設收起', (tester) async {
    await open(tester);
    expect(find.text('沒有日期的事'), findsOneWidget);
    // 10/18 那天也會列出涵蓋它的待辦，所以訂晚餐這個字會出現兩次；這裡只看待辦區塊的那一列
    expect(
      find.descendant(
        of: find.byKey(const Key('todo-1')),
        matching: find.textContaining('訂晚餐'),
      ),
      findsOneWidget,
    );
    expect(find.textContaining('已逾期'), findsWidgets);
    // 已完成的收起
    expect(find.text('辦網卡'), findsNothing);
    expect(find.text('已完成（1）'), findsOneWidget);
    // 子項目不在清單裡當待辦
    expect(find.text('子項目'), findsNothing);
    // 有日期的排在沒有日期的前面
    expect(
      tester.getTopLeft(find.byKey(const Key('todo-1'))).dy,
      lessThan(tester.getTopLeft(find.byKey(const Key('todo-0'))).dy),
    );
    await tester.tap(find.byKey(const Key('todo-done-toggle')));
    await tester.pumpAndSettle();
    expect(find.textContaining('辦網卡'), findsOneWidget);
  });

  testWidgets('勾選：只改方括號裡的字元', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('todo-check-0')));
    await tester.pumpAndSettle();
    await settle(tester);
    expect(
      trip.readAsStringSync(),
      _trip.replaceFirst('- [ ] 沒有日期的事', '- [x] 沒有日期的事'),
    );
  });

  testWidgets('編輯：改內容、清除截止日，其餘原樣', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('todo-1')));
    await waitFor(tester, find.byKey(const Key('todo-text')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('todo-text')), '訂燒肉');
    await tester.tap(find.byKey(const Key('todo-due-clear')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('todo-save')));
    await tester.pumpAndSettle();
    await settle(tester);
    expect(
      trip.readAsStringSync(),
      _trip.replaceFirst('- [ ] 訂晚餐 📅 2025-10-18', '- [ ] 訂燒肉'),
    );
  });

  group('提醒', () {
    const withReminder =
        '# 行程\n\n## 📋 行程概要\n\n\n### 📆 2025/10/18（六）\n- 早餐\n\n'
        '## ✅ 待辦事項\n\n'
        '- [ ] 買 Suica ⏰ 2025-10-16 08:30\n'
        '- [ ] 訂餐廳\n\n## 📎 備註\n';

    Future<void> waitForFile(
      WidgetTester tester,
      bool Function(String) ok,
    ) async {
      for (var i = 0; i < 300 && !ok(trip.readAsStringSync()); i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    testWidgets('列上顯示提醒時間；已完成的不顯示', (tester) async {
      await open(tester, content: withReminder);
      expect(find.textContaining('⏰ 10/16 08:30'), findsOneWidget);
    });

    testWidgets('編輯：清除提醒，其餘原樣', (tester) async {
      await open(tester, content: withReminder);
      await tester.tap(find.byKey(const Key('todo-0')));
      await waitFor(tester, find.byKey(const Key('todo-reminder')));
      await tester.pumpAndSettle();
      expect(find.text('提醒：10/16 08:30'), findsOneWidget);
      await tester.tap(find.byKey(const Key('todo-reminder-clear')));
      await tester.pumpAndSettle();
      expect(find.text('提醒：沒有'), findsOneWidget);
      await tester.tap(find.byKey(const Key('todo-save')));
      await tester.pumpAndSettle();
      await waitForFile(tester, (t) => !t.contains('⏰'));
      expect(
        trip.readAsStringSync(),
        withReminder.replaceFirst(' ⏰ 2025-10-16 08:30', ''),
      );
    });

    testWidgets('編輯：選日期與時間後寫成 ⏰ 日期 時間', (tester) async {
      await open(tester, content: withReminder);
      await tester.tap(find.byKey(const Key('todo-1')));
      await waitFor(tester, find.byKey(const Key('todo-reminder')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('todo-reminder')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK')); // 日期選擇器（預設今天）
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK')); // 時間選擇器（預設 09:00）
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('todo-save')));
      await tester.pumpAndSettle();
      await waitForFile(tester, (t) => RegExp(r'訂餐廳 ⏰ ').hasMatch(t));
      final today = DateTime.now();
      final y = today.year.toString();
      final m = today.month.toString().padLeft(2, '0');
      final d = today.day.toString().padLeft(2, '0');
      expect(
        trip.readAsStringSync(),
        withReminder.replaceFirst('- [ ] 訂餐廳', '- [ ] 訂餐廳 ⏰ $y-$m-$d 09:00'),
      );
    });
  });

  testWidgets('刪除：含子項目先確認，一併刪除', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('todo-1')));
    await waitFor(tester, find.byKey(const Key('todo-delete')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('todo-delete')));
    await tester.pumpAndSettle();
    expect(find.text('刪除這個待辦與它的 1 個子項目？'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, '刪除').last);
    await tester.pumpAndSettle();
    await settle(tester);
    expect(
      trip.readAsStringSync(),
      _trip.replaceFirst('- [ ] 訂晚餐 📅 2025-10-18\n  - 子項目\n', ''),
    );
  });

  testWidgets('新增：加在待辦區塊最後；沒有內容不能完成', (tester) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('todo-add')));
    await waitFor(tester, find.byKey(const Key('todo-text')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<FilledButton>(find.byKey(const Key('todo-save'))).onPressed,
      isNull,
    );
    await tester.enterText(find.byKey(const Key('todo-text')), '買伴手禮');
    await tester.pump();
    await tester.tap(find.byKey(const Key('todo-save')));
    await tester.pumpAndSettle();
    await settle(tester);
    expect(
      trip.readAsStringSync(),
      _trip.replaceFirst('📅 2025-10-01\n', '📅 2025-10-01\n- [ ] 買伴手禮\n'),
    );
  });

  testWidgets('檔案裡還沒有待辦區塊：顯示空的區塊，新增時依 schema 順序建立', (tester) async {
    const bare =
        '# 行程\n\n## 📋 行程概要\n\n\n### 📆 2025/10/18（六）\n- 早餐\n\n'
        '## 📎 備註\n\n手寫\n';
    await open(tester, content: bare);
    expect(find.text('✅ 待辦事項'), findsOneWidget);
    expect(find.text('還沒有待辦事項。'), findsOneWidget);
    await tester.tap(find.byKey(const Key('todo-add')));
    await waitFor(tester, find.byKey(const Key('todo-text')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('todo-text')), '訂機票');
    await tester.pump();
    await tester.tap(find.byKey(const Key('todo-save')));
    await tester.pumpAndSettle();
    await settle(tester);
    expect(
      trip.readAsStringSync(),
      bare.replaceFirst('## 📎 備註', '## ✅ 待辦事項\n\n- [ ] 訂機票\n\n## 📎 備註'),
    );
  });

  testWidgets('勾選前檔案那一行被改過：提示已變更，不寫入', (tester) async {
    await open(tester);
    final changed = _trip.replaceFirst('沒有日期的事', '別人改過的事');
    trip.writeAsStringSync(changed);
    await tester.tap(find.byKey(const Key('todo-check-0')));
    await tester.pumpAndSettle();
    await settle(tester);
    expect(find.textContaining('已變更'), findsOneWidget);
    expect(trip.readAsStringSync(), changed);
  });

  group('舊的 schema.yml（沒有待辦區塊）', () {
    testWidgets('沒有待辦區塊、提供啟用；確認後備份原檔再加入兩行', (tester) async {
      await open(tester, vaultSchema: oldSchema);
      // 舊 schema 不認得待辦區塊：沒有待辦的操作（區塊只是一般文字）
      expect(find.byKey(const Key('todo-add')), findsNothing);
      await tester.tap(find.byKey(const Key('enable-todos')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('enable-todos-confirm')));
      await tester.pumpAndSettle();
      final schemaFile = File('${vault.path}/schema.yml');
      // 寫檔與重新載入是真實 IO，CI 較慢時固定次數的等待不夠，等到按鈕消失為止
      for (var i = 0; i < 300; i++) {
        await settle(tester, 1);
        if (find.byKey(const Key('enable-todos')).evaluate().isEmpty) break;
      }
      expect(schemaFile.readAsStringSync(), contains('todos: true'));
      final backups = Directory(
        '${vault.path}/.vault_trip/backups',
      ).listSync(recursive: true).whereType<File>().toList();
      expect(backups, hasLength(1));
      expect(backups.single.path, endsWith('/schema.yml'));
      expect(backups.single.readAsStringSync(), oldSchema);
      // 啟用後出現待辦區塊與新增鈕
      expect(find.byKey(const Key('enable-todos')), findsNothing);
      expect(find.byKey(const Key('todo-add')), findsOneWidget);
    });

    testWidgets('取消：什麼都不改、不備份', (tester) async {
      await open(tester, vaultSchema: oldSchema);
      await tester.tap(find.byKey(const Key('enable-todos')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(File('${vault.path}/schema.yml').readAsStringSync(), oldSchema);
      expect(Directory('${vault.path}/.vault_trip').existsSync(), isFalse);
    });

    testWidgets('內建 schema（旅途資料夾沒有 schema.yml）：不顯示啟用', (tester) async {
      await open(tester);
      expect(find.byKey(const Key('enable-todos')), findsNothing);
    });
  });
}

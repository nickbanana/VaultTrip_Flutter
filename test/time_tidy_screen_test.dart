import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/states/settings_state.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';
import 'package:vault_trip/views/settings/schema_editor_screen.dart';

class _FakeSettings extends SettingsNotifier {
  final String vaultPath;
  _FakeSettings(this.vaultPath);

  @override
  Future<SettingsState> build() async =>
      SettingsState(vaultPath: vaultPath, isLoading: false);
}

const _messy =
    '# 行程\n\n## 📋 行程概要\n\n### 📆 2025/10/18（六）\n\n'
    '- 9:00 早餐\n'
    '- 10：30～11：45 逛街\n'
    '- 13:00-14:00 午餐\n\n'
    '### 📆 2025/10/19（日）\n\n'
    '- 8:30 出發\n'
    '- 晚餐（8:00-9:00）\n\n'
    '## 📎 備註\n\n手寫\n';

void main() {
  final builtIn = File('assets/schemas/trip_schema_v1.yml').readAsStringSync();
  late Directory vault;
  late File trip;

  setUp(() async {
    vault = await Directory.systemTemp.createTemp('vault_trip_time_tidy');
    addTearDown(() => vault.delete(recursive: true));
    File('${vault.path}/schema.yml').writeAsStringSync(builtIn);
    trip = File('${vault.path}/trip.md')..writeAsStringSync(_messy);
  });

  /// 等到 [file] 的內容符合 [done]（寫檔是真實 IO，CI 的機器比較慢，不能只靠固定的等待次數）
  Future<void> waitForFile(
    WidgetTester tester,
    File file,
    bool Function(String content) done,
  ) async {
    for (var i = 0; i < 500 && !done(file.readAsStringSync()); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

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
    expect(finder, findsWidgets);
  }

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsProvider.overrideWith(() => _FakeSettings(vault.path)),
          builtInSchemaSourceProvider.overrideWith((ref) async => builtIn),
        ],
        child: MaterialApp(
          builder: legacyMaterialBridge,
          home: const SchemaEditorScreen(),
        ),
      ),
    );
    await settle(tester);
  }

  List<File> backups() => Directory(
    '${vault.path}/.vault_trip/backups',
  ).listSync(recursive: true).whereType<File>().toList();

  Future<void> openSheet(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('schema-time-tidy')));
    await waitFor(tester, find.byKey(const Key('tidy-confirm')));
    await tester.pumpAndSettle();
  }

  testWidgets('預覽列出要整理的行（原本 → 整理後），預設全選；整理後只改時間、先備份', (tester) async {
    await open(tester);
    await openSheet(tester);
    expect(find.text('9:00  →  09:00'), findsOneWidget);
    expect(find.text('10：30～11：45  →  10:30-11:45'), findsOneWidget);
    expect(find.text('8:30  →  08:30'), findsOneWidget);
    // 已經是標準寫法、句子中間的時間不列
    expect(find.textContaining('13:00-14:00  →'), findsNothing);
    expect(find.textContaining('8:00-9:00  →'), findsNothing);
    expect(find.text('整理（3 行）'), findsOneWidget);

    await tester.tap(find.byKey(const Key('tidy-confirm')));
    await tester.pumpAndSettle();
    await waitForFile(tester, trip, (c) => c != _messy);
    await settle(tester);

    expect(
      trip.readAsStringSync(),
      _messy
          .replaceFirst('- 9:00 早餐', '- 09:00 早餐')
          .replaceFirst('- 10：30～11：45 逛街', '- 10:30-11:45 逛街')
          .replaceFirst('- 8:30 出發', '- 08:30 出發'),
    );
    expect(backups(), hasLength(1));
    expect(backups().single.path, endsWith('/trip.md'));
    expect(backups().single.readAsStringSync(), _messy);
    await waitFor(tester, find.textContaining('已整理 3 行（1 份行程）'));
  });

  testWidgets('取消勾選的行不動', (tester) async {
    await open(tester);
    await openSheet(tester);
    await tester.tap(find.byKey(const Key('tidy-item-1')));
    await tester.pump();
    expect(find.text('整理（2 行）'), findsOneWidget);
    await tester.tap(find.byKey(const Key('tidy-confirm')));
    await tester.pumpAndSettle();
    await waitForFile(tester, trip, (c) => c != _messy);
    await settle(tester);
    final text = trip.readAsStringSync();
    expect(text, contains('- 09:00 早餐'));
    expect(text, contains('- 10：30～11：45 逛街')); // 沒勾選，維持原樣
    expect(text, contains('- 08:30 出發'));
  });

  testWidgets('全不選：不能整理', (tester) async {
    await open(tester);
    await openSheet(tester);
    await tester.tap(find.byKey(const Key('tidy-file-0')));
    await tester.pump();
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('tidy-confirm')))
          .onPressed,
      isNull,
    );
  });

  testWidgets('取消：不改檔、不備份', (tester) async {
    await open(tester);
    await openSheet(tester);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(trip.readAsStringSync(), _messy);
    expect(Directory('${vault.path}/.vault_trip').existsSync(), isFalse);
  });

  testWidgets('都已是標準寫法：只提示，不開預覽', (tester) async {
    trip.writeAsStringSync(
      _messy
          .replaceFirst('- 9:00', '- 09:00')
          .replaceFirst('10：30～11：45', '10:30-11:45')
          .replaceFirst('- 8:30', '- 08:30'),
    );
    await open(tester);
    await tester.tap(find.byKey(const Key('schema-time-tidy')));
    await settle(tester);
    expect(find.textContaining('沒有需要整理的時間'), findsOneWidget);
    expect(find.byKey(const Key('tidy-confirm')), findsNothing);
  });

  testWidgets('預覽後、按整理前檔案那一行被改過：提示已變更，不寫入也不備份', (tester) async {
    await open(tester);
    await openSheet(tester);
    final changed = _messy.replaceFirst('早餐', '早午餐');
    trip.writeAsStringSync(changed);
    await tester.tap(find.byKey(const Key('tidy-confirm')));
    await tester.pumpAndSettle();
    await waitFor(tester, find.textContaining('已變更'));
    expect(find.textContaining('已變更'), findsOneWidget);
    expect(trip.readAsStringSync(), changed);
    expect(Directory('${vault.path}/.vault_trip').existsSync(), isFalse);
  });

  group('改分隔符號之後', () {
    Future<void> changeSeparatorToTilde(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('schema-entry-separator')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('separator-choice-2'))); // ' ~ '
      await tester.pump();
      await tester.tap(find.byKey(const Key('separator-save')));
      await tester.pumpAndSettle();
      await settle(tester);
    }

    // 存檔後要重新載入 schema 與行程再掃描，對話框會晚一點才出現
    Future<void> waitForPrompt(WidgetTester tester) =>
        waitFor(tester, find.byKey(const Key('tidy-now')));

    testWidgets('既有行程有寫法不同的行：問要不要整理；整理後用新的分隔符號', (tester) async {
      await open(tester);
      await changeSeparatorToTilde(tester);
      await waitForPrompt(tester);
      expect(find.textContaining('4 行'), findsOneWidget);
      await tester.tap(find.byKey(const Key('tidy-now')));
      await waitFor(tester, find.byKey(const Key('tidy-confirm')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('tidy-confirm')));
      await tester.pumpAndSettle();
      await waitForFile(tester, trip, (c) => c != _messy);
      await settle(tester);
      final text = trip.readAsStringSync();
      expect(text, contains('- 10:30 ~ 11:45 逛街'));
      expect(text, contains('- 13:00 ~ 14:00 午餐'));
      expect(text, contains('- 09:00 早餐'));
    });

    testWidgets('稍後：不整理', (tester) async {
      await open(tester);
      await changeSeparatorToTilde(tester);
      await waitForPrompt(tester);
      await tester.tap(find.byKey(const Key('tidy-later')));
      await tester.pumpAndSettle();
      expect(trip.readAsStringSync(), _messy);
    });

    testWidgets('既有行程沒有需要整理的：不打擾', (tester) async {
      trip.writeAsStringSync(
        '# 行程\n\n## 📋 行程概要\n\n### 📆 2025/10/18（六）\n\n- 早餐\n',
      );
      await open(tester);
      await changeSeparatorToTilde(tester);
      // 存檔是真實 IO，提示出現的時間不固定（CI 慢的機器會更晚）：先等到提示，
      // 再多等一輪掃描，確認沒有跳出整理的詢問
      await waitFor(tester, find.textContaining('已更新 schema.yml'));
      await settle(tester);
      expect(find.byKey(const Key('tidy-now')), findsNothing);
      expect(find.textContaining('已更新 schema.yml'), findsOneWidget);
    });
  });
}

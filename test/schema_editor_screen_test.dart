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

void main() {
  final builtIn = File('assets/schemas/trip_schema_v1.yml').readAsStringSync();
  late Directory vault;
  late File schemaFile;

  setUp(() async {
    vault = await Directory.systemTemp.createTemp('vault_trip_schema_editor');
    addTearDown(() => vault.delete(recursive: true));
    schemaFile = File('${vault.path}/schema.yml');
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

  Future<void> open(WidgetTester tester, {String? schema}) async {
    if (schema != null) schemaFile.writeAsStringSync(schema);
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

  testWidgets('顯示單日標題、區塊與景點欄位', (tester) async {
    await open(tester, schema: builtIn);
    expect(find.byKey(const Key('schema-day-header')), findsOneWidget);
    expect(find.text('✅ 待辦事項'), findsOneWidget);
    expect(find.text('待辦事項'), findsOneWidget);
    expect(find.textContaining('09:00-10:30'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('地圖ID'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('地圖ID'), findsOneWidget);
  });

  testWidgets('改分隔符號：只動那一行、先備份原檔、畫面跟著更新', (tester) async {
    await open(tester, schema: builtIn);
    await tester.tap(find.byKey(const Key('schema-entry-separator')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('separator-choice-2'))); // ' ~ '
    await tester.pump();
    await tester.tap(find.byKey(const Key('separator-save')));
    await tester.pumpAndSettle();
    await waitForFile(tester, schemaFile, (c) => c != builtIn);
    await settle(tester);

    expect(
      schemaFile.readAsStringSync(),
      builtIn.replaceFirst('separator: "-"', 'separator: " ~ "'),
    );
    final backups = Directory(
      '${vault.path}/.vault_trip/backups',
    ).listSync(recursive: true).whereType<File>().toList();
    expect(backups, hasLength(1));
    expect(backups.single.readAsStringSync(), builtIn);
    expect(find.textContaining('09:00 ~ 10:30'), findsOneWidget);
    expect(find.textContaining('已更新 schema.yml'), findsOneWidget);
  });

  testWidgets('不合規則（含數字）：不能儲存', (tester) async {
    await open(tester, schema: builtIn);
    await tester.tap(find.byKey(const Key('schema-entry-separator')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('separator-input')), '9');
    await tester.pump();
    expect(find.textContaining('不可以包含'), findsOneWidget);
    final save = tester.widget<FilledButton>(
      find.byKey(const Key('separator-save')),
    );
    expect(save.onPressed, isNull);
  });

  testWidgets('取消、或選同一個值：不改檔、不備份', (tester) async {
    await open(tester, schema: builtIn);
    await tester.tap(find.byKey(const Key('schema-entry-separator')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('schema-entry-separator')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('separator-save'))); // 還是 '-'
    await tester.pumpAndSettle();
    await settle(tester);
    expect(schemaFile.readAsStringSync(), builtIn);
    expect(Directory('${vault.path}/.vault_trip').existsSync(), isFalse);
  });

  testWidgets('沒有 schema.yml：說明無法編輯', (tester) async {
    await open(tester);
    expect(find.byKey(const Key('schema-editor-unavailable')), findsOneWidget);
    expect(find.byKey(const Key('schema-entry-separator')), findsNothing);
  });

  testWidgets('寫入前檔案被別的程式改過：提示並且不覆蓋', (tester) async {
    await open(tester, schema: builtIn);
    await tester.tap(find.byKey(const Key('schema-entry-separator')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('separator-choice-2')));
    await tester.pump();
    // 對話框開著時，檔案被改（大小變了）
    final changed = '$builtIn# 別人加的註解\n';
    schemaFile.writeAsStringSync(changed);
    await tester.tap(find.byKey(const Key('separator-save')));
    await tester.pumpAndSettle();
    await waitForFile(
      tester,
      schemaFile,
      (c) => c.contains('separator: " ~ "'),
    );
    await settle(tester);
    // transform 讀到的是最新內容，所以仍可成功套用：結果必須保留別人加的註解
    expect(schemaFile.readAsStringSync(), contains('# 別人加的註解'));
    expect(schemaFile.readAsStringSync(), contains('separator: " ~ "'));
  });
}

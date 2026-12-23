import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/services/storage/vault_storage.dart';
import 'package:vault_trip/states/settings_state.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';
import 'package:vault_trip/views/home/home_screen.dart';
import 'package:vault_trip/views/itinerary/shopping_list_screen.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';

class _FakeNotes extends ParsedNotesNotifier {
  final List<ParsedNote> notes;
  _FakeNotes(this.notes);

  @override
  Future<ParsedNotesState> build() async =>
      ParsedNotesState(isLoading: false, notes: notes);
}

class _FakeSettings extends SettingsNotifier {
  @override
  Future<SettingsState> build() async =>
      const SettingsState(isLoading: false, vaultPath: '/trip');
}

class _NoVaultSettings extends SettingsNotifier {
  @override
  Future<SettingsState> build() async => const SettingsState(isLoading: false);
}

void main() {
  final schemaSource = File(
    'assets/schemas/trip_schema_v1.yml',
  ).readAsStringSync();
  final schema = SchemaLoader().parse(schemaSource);
  // 範例行程只有 2025/03/01、2025/03/02 兩天
  final note = SchemaParser(schema).parse(
    filePath: 'itinerary_sample.md',
    content: File(
      'test/fixtures/sample_trip/itinerary_sample.md',
    ).readAsStringSync(),
  );

  Future<void> pumpHome(WidgetTester tester, DateTime now) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsProvider.overrideWith(() => _FakeSettings()),
          vaultStorageProvider.overrideWith(
            (ref) async => const NoVaultStorage(),
          ),
          parsedNotesProvider.overrideWith(() => _FakeNotes([note])),
          builtInSchemaSourceProvider.overrideWith((ref) async => schemaSource),
        ],
        child: MaterialApp(
          builder: legacyMaterialBridge,
          home: HomeScreen(clock: () => now),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('行程第一天：今天與明天都有行程', (tester) async {
    await pumpHome(tester, DateTime(2025, 3, 1, 9, 30));
    expect(
      find.textContaining('今天  2025/3/1', findRichText: true),
      findsOneWidget,
    );
    expect(
      find.textContaining('明天  2025/3/2', findRichText: true),
      findsOneWidget,
    );
    expect(find.textContaining('2025/03/01'), findsWidgets);
    expect(find.textContaining('2025/03/02'), findsWidgets);
  });

  testWidgets('行程最後一天：明天已經沒有行程', (tester) async {
    await pumpHome(tester, DateTime(2025, 3, 2, 23, 0));
    expect(find.textContaining('2025/03/02（日）'), findsOneWidget);
    expect(find.textContaining('行程已結束'), findsOneWidget);
  });

  testWidgets('出發前兩天以上：只顯示倒數，不顯示今天、明天', (tester) async {
    await pumpHome(tester, DateTime(2025, 2, 20, 23, 59));
    expect(find.text('距離出發還有'), findsOneWidget);
    expect(find.text('9'), findsOneWidget);
    expect(find.text('天'), findsOneWidget);
    expect(find.text('第一天 2025/3/1（六）'), findsOneWidget);
    expect(find.textContaining('今天', findRichText: true), findsNothing);
    expect(find.textContaining('明天', findRichText: true), findsNothing);
  });

  testWidgets('出發前兩天：仍是倒數', (tester) async {
    await pumpHome(tester, DateTime(2025, 2, 27));
    expect(find.text('距離出發還有'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
  });

  testWidgets('出發前一天：明天就是第一天', (tester) async {
    await pumpHome(tester, DateTime(2025, 2, 28));
    expect(find.text('距離出發還有'), findsNothing);
    expect(find.textContaining('今天還沒出發'), findsOneWidget);
    expect(find.textContaining('2025/03/01（六）'), findsOneWidget);
  });

  testWidgets('記帳卡片：旅途中有「記一筆」與「選日期」，倒數期間不顯示', (tester) async {
    tester.view.physicalSize = const Size(900, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await pumpHome(tester, DateTime(2025, 3, 1, 9, 30));
    expect(find.byKey(const Key('home-expense-card')), findsOneWidget);
    expect(find.byKey(const Key('home-expense-add')), findsOneWidget);
    expect(find.byKey(const Key('home-expense-pick')), findsOneWidget);
    expect(find.byKey(const Key('home-expense-today')), findsOneWidget);
    expect(find.byKey(const Key('home-expense-trip')), findsOneWidget);
  });

  testWidgets('記帳卡片：出發前不顯示', (tester) async {
    await pumpHome(tester, DateTime(2025, 2, 20));
    expect(find.byKey(const Key('home-expense-card')), findsNothing);
  });

  testWidgets('記帳卡片：行程結束後只顯示合計（有花費才出現），沒有按鈕', (tester) async {
    await pumpHome(tester, DateTime(2025, 3, 5));
    expect(find.byKey(const Key('home-expense-add')), findsNothing);
    expect(find.byKey(const Key('home-expense-pick')), findsNothing);
    expect(find.byKey(const Key('home-expense-today')), findsNothing);
  });

  testWidgets('還沒選資料夾：顯示歡迎畫面與選擇按鈕', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsProvider.overrideWith(() => _NoVaultSettings()),
          parsedNotesProvider.overrideWith(() => _FakeNotes(const [])),
          builtInSchemaSourceProvider.overrideWith((ref) async => schemaSource),
        ],
        child: const MaterialApp(
          builder: legacyMaterialBridge,
          home: HomeScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('歡迎使用 Vault Trip'), findsOneWidget);
    expect(find.text('選擇旅途資料夾'), findsOneWidget);
    expect(find.text('今天'), findsNothing);
  });

  testWidgets('搜尋 FAB：長按展開代購清單，點了進代購清單頁', (tester) async {
    await pumpHome(tester, DateTime(2025, 3, 1, 9, 30));
    expect(find.byKey(const Key('open-search')), findsOneWidget);
    await tester.longPress(find.byKey(const Key('open-search')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('fab-shopping')));
    await tester.pumpAndSettle();
    expect(find.byType(ShoppingListScreen), findsOneWidget);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/wishlist_provider.dart';
import 'package:vault_trip/views/itinerary/day_screen.dart';
import 'package:vault_trip/views/itinerary/itinerary_list_screen.dart';
import 'package:vault_trip/views/settings/schema_editor_screen.dart';

import 'regressions/screen_harness.dart';
import 'support/fakes.dart';
import 'support/sync_vault.dart';

String _trip(List<int> days) =>
    '## 📋 行程概要\n\n'
    '${[for (final d in days) '### 📆 2027/02/$d（日）\n\n- 09:00 早餐$d\n'].join('\n')}';

void main() {
  late Vault vault;
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    vault = Vault.create();
  });

  Future<void> pick(WidgetTester tester, [int? day]) async {
    await tester.tap(find.byKey(const Key('day-list-add')));
    await tester.pumpAndSettle();
    if (day != null) {
      await tester.tap(find.text('$day').last);
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('OK'));
    await settle(tester);
    await tester.pumpAndSettle();
  }

  Future<void> confirm(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('new-day-confirm')));
    await settle(tester, 10);
  }

  String title(WidgetTester tester) =>
      tester.widget<Text>(find.byKey(const Key('day-screen-title'))).data!;

  testWidgets('一天一份：預設隔天、放進 schema 的資料夾，建好直接開那天', (tester) async {
    vault
      ..write('schema.yml', '$builtInSchemaSource\nfolders:\n  itinerary: 行程\n')
      ..write('20.md', _trip([20]))
      ..write('21.md', _trip([21]));
    await vault.pump(tester, const ItineraryListScreen());
    await pick(tester);
    expect(find.text('行程/行程-0222.md'), findsOneWidget);
    await confirm(tester);
    expect(find.byType(DayScreen), findsOneWidget);
    expect(title(tester), startsWith('2/22'));
    expect(vault.read('行程/行程-0222.md'), contains('### 📆 2027/02/22（一）'));
    expect(vault.read('21.md'), _trip([21]));
  });

  testWidgets('整趟一份：預設加進那一份，也可以改成新檔案', (tester) async {
    vault.write('旅途/整趟.md', _trip([20, 21]));
    await vault.pump(tester, const ItineraryListScreen());
    await pick(tester);
    await confirm(tester);
    expect(vault.read('旅途/整趟.md'), contains('### 📆 2027/02/22'));
    await tester.binding.handlePopRoute();
    await settle(tester);

    await pick(tester);
    await tester.tap(find.byKey(const Key('new-day-own-file')));
    await tester.pumpAndSettle();
    await confirm(tester);
    expect(vault.read('旅途/行程-0223.md'), contains('### 📆 2027/02/23'));
  });

  testWidgets('那天已經有了：只是打開，不建立', (tester) async {
    vault.write('20.md', _trip([20]));
    await vault.pump(tester, const ItineraryListScreen());
    await pick(tester, 20);
    expect(find.byType(DayScreen), findsOneWidget);
    expect(title(tester), startsWith('2/20'));
    expect(vault.dir.listSync(), hasLength(1));
  });

  testWidgets('還沒有任何行程：也能新增第一天', (tester) async {
    await vault.pump(tester, const ItineraryListScreen());
    await pick(tester);
    await confirm(tester);
    expect(find.byType(DayScreen), findsOneWidget);
    expect(vault.dir.listSync(), hasLength(1));
  });

  testWidgets('schema 編輯器：設定位置，寫法不對不能存', (tester) async {
    vault
      ..write('schema.yml', builtInSchemaSource)
      ..write('地點/景點.md', '## 🏨 住宿\n');
    await vault.pump(tester, const SchemaEditorScreen());
    final row = find.byKey(const Key('schema-folder-places'));
    expect(
      find.descendant(of: row, matching: find.text('沒有設定，依現有的筆記判斷')),
      findsOneWidget,
    );
    await tester.tap(row);
    await settle(tester);
    final input = find.byKey(const Key('schema-folder-input'));
    final save = find.byKey(const Key('schema-folder-save'));
    await tester.enterText(input, '../外面');
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    await tester.tap(find.widgetWithText(ActionChip, '地點'));
    await tester.pumpAndSettle();
    await tester.tap(save);
    await settle(tester, 10);
    expect(vault.read('schema.yml'), contains('folders:'));
    expect(
      find.descendant(of: row, matching: find.text('地點/')),
      findsOneWidget,
    );
  });

  testWidgets('換待選資料夾：有 schema.yml 就寫進去，沒有才記在手機', (tester) async {
    for (final own in [true, false]) {
      final vault = Vault.create();
      if (own) vault.write('schema.yml', builtInSchemaSource);
      vault.write('想去/甲.md', '- **甲**\n');
      late Future<void> saved;
      await tester.pumpWidget(const SizedBox());
      await vault.pump(
        tester,
        launcher((_, ref) => saved = saveWishlistFolder(ref, '想去')),
      );
      await tester.tap(find.text('go'));
      await settle(tester, 10);
      await saved;
      final container = containerOf(tester, Scaffold);
      await tester.runAsync(() => container.read(schemaStatusProvider.future));
      await container.read(wishlistFolderProvider.future);
      expect(container.read(effectiveWishlistFolderProvider), '想去');
      expect(
        await container.read(wishlistFolderProvider.future),
        own ? isNull : '想去',
      );
      if (own) {
        expect(vault.read('schema.yml'), contains('wishlist: "想去"'));
      }
    }
  });
}

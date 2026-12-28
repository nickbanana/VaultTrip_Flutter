import 'package:vault_trip/l10n/app_localizations.dart';
import 'support/l10n.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/main.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/providers/vault_storage_provider.dart';
import 'package:vault_trip/services/schema/schema_parser.dart';
import 'package:vault_trip/services/storage/vault_storage.dart';
import 'package:vault_trip/states/settings_state.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';
import 'package:vault_trip/views/export/export_day_screen.dart';
import 'package:vault_trip/views/itinerary/day_screen.dart';
import 'package:vault_trip/views/itinerary/itinerary_detail_screen.dart';
import 'package:vault_trip/views/itinerary/itinerary_list_screen.dart';
import 'package:vault_trip/views/itinerary/shopping_list_screen.dart';
import 'package:vault_trip/views/itinerary/wishlist_screen.dart';
import 'package:vault_trip/views/search/search_screen.dart';
import 'package:vault_trip/widgets/common/messages.dart';

import 'support/fakes.dart';

const _section = '📋 行程概要';

class _FakeNotes extends ParsedNotesNotifier {
  final List<ParsedNote> notes;
  _FakeNotes(this.notes);

  @override
  Future<ParsedNotesState> build() async => ParsedNotesState(notes: notes);
}

class _SwitchableSettings extends FakeSettings {
  _SwitchableSettings() : super('/trip');

  void switchTo(String path) =>
      state = AsyncValue.data(SettingsState(vaultPath: path));
}

void main() {
  final note =
      SchemaParser(builtInSchema).parse(
            filePath: 'trip.md',
            content:
                '## $_section\n\n### 📆 2025/03/01（六）\n- 09:00-10:00 淺草寺\n\n'
                '### 📆 2025/03/02（日）\n- 09:00-10:00 上野公園\n',
          )
          as ItineraryNote;
  late _SwitchableSettings settings;

  Future<void> pumpMain(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsProvider.overrideWith(() => settings = _SwitchableSettings()),
          vaultStorageProvider.overrideWith(
            (ref) async => const NoVaultStorage(),
          ),
          parsedNotesProvider.overrideWith(() => _FakeNotes([note])),
          builtInSchemaSourceProvider.overrideWith(
            (ref) async => builtInSchemaSource,
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: testLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: testLocale,

          builder: legacyMaterialBridge,
          home: MainPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder tab(String label) => find.descendant(
    of: find.byType(NavigationBar),
    matching: find.text(label),
  );

  Future<void> tapTab(WidgetTester tester, String label) async {
    await tester.tap(tab(label));
    await tester.pumpAndSettle();
  }

  int selected(WidgetTester tester) =>
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex;

  /// 行程導覽 → 單日頁（和行程頁、月曆用同一個入口）
  Future<void> openDay(WidgetTester tester) async {
    await tapTab(tester, '行程導覽');
    openDayScreen(
      tester.element(find.byType(ItineraryListScreen)),
      note: note,
      section: _section,
      index: 0,
    );
    await tester.pumpAndSettle();
    expect(find.byType(DayScreen), findsOneWidget);
  }

  testWidgets('單日頁保留底部導覽列，返回鍵回到上一頁', (tester) async {
    await pumpMain(tester);
    await openDay(tester);
    expect(find.byType(NavigationBar).hitTestable(), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(DayScreen), findsNothing);
    expect(find.byType(ItineraryListScreen), findsOneWidget);
    expect(selected(tester), 1);
  });

  testWidgets('單日頁的提示出現時，「新增項目」往上讓開（有底部導覽列）', (tester) async {
    await pumpMain(tester);
    await openDay(tester);
    final add = find.byKey(const Key('day-add'));
    final before = tester.getRect(add);
    ScaffoldMessenger.of(
      tester.element(add),
    ).showSnackBar(const SnackBar(content: Text('已移到 3/15')));
    await tester.pumpAndSettle();
    final bar = tester.getRect(find.byType(SnackBar));
    expect(tester.getRect(add).bottom, lessThanOrEqualTo(bar.top));
    expect(tester.getRect(add).top, lessThan(before.top));
    expect(
      bar.bottom,
      lessThanOrEqualTo(tester.getRect(find.byType(NavigationBar)).top),
    );
  });

  testWidgets('整頁畫面關掉後的提示，也不蓋住「新增項目」', (tester) async {
    await pumpMain(tester);
    await openDay(tester);
    final add = find.byKey(const Key('day-add'));
    final navigator = Navigator.of(tester.element(add), rootNavigator: true);
    navigator.push(
      MaterialPageRoute<void>(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => popWithMessage(context, '已儲存'),
            child: const Text('存檔'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('存檔'));
    await tester.pumpAndSettle();
    expect(find.text('已儲存'), findsOneWidget);
    expect(
      tester.getRect(add).bottom,
      lessThanOrEqualTo(tester.getRect(find.byType(SnackBar)).top),
    );
  });

  testWidgets('搜尋與待選行程也保留導覽列', (tester) async {
    await pumpMain(tester);
    await tester.tap(find.byKey(const Key('open-search')));
    await tester.pumpAndSettle();
    expect(find.byType(SearchScreen), findsOneWidget);
    expect(find.byType(NavigationBar).hitTestable(), findsOneWidget);

    await tapTab(tester, '行程導覽');
    openWishlist(tester.element(find.byType(ItineraryListScreen)));
    await tester.pumpAndSettle();
    expect(find.byType(WishlistScreen), findsOneWidget);
    expect(find.byType(NavigationBar).hitTestable(), findsOneWidget);
  });

  testWidgets('切到別的分頁再回來仍停在單日頁；再點目前分頁回到第一頁', (tester) async {
    await pumpMain(tester);
    await openDay(tester);
    await tapTab(tester, '代購清單');
    expect(find.byType(ShoppingListScreen), findsOneWidget);
    expect(find.byType(DayScreen), findsNothing);

    await tapTab(tester, '行程導覽');
    expect(find.byType(DayScreen), findsOneWidget);
    await tapTab(tester, '行程導覽');
    expect(find.byType(DayScreen), findsNothing);
    expect(find.byType(ItineraryListScreen), findsOneWidget);
  });

  testWidgets('返回鍵只影響目前的分頁', (tester) async {
    await pumpMain(tester);
    await openDay(tester);
    await tapTab(tester, '代購清單');
    // 代購清單在第一頁：交給系統（離開 app），不會動到行程導覽
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tapTab(tester, '行程導覽');
    expect(find.byType(DayScreen), findsOneWidget);
  });

  testWidgets('匯出頁蓋滿整頁，返回後單日頁與導覽列都在', (tester) async {
    await pumpMain(tester);
    await openDay(tester);
    openExportDayScreen(
      tester.element(find.byType(DayScreen)),
      note: note,
      section: _section,
      index: 0,
    );
    await tester.pumpAndSettle();
    expect(find.byType(ExportDayScreen), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(DayScreen), findsOneWidget);
    expect(find.byType(NavigationBar).hitTestable(), findsOneWidget);
  });

  testWidgets('點通知或小工具：平常開在分頁裡，上面有整頁表單時疊在表單上', (tester) async {
    await pumpMain(tester);
    final main = tester.state<MainPageState>(find.byType(MainPage));
    Route<void> trip() => MaterialPageRoute<void>(
      builder: (_) => ItineraryDetailScreen(note: note),
    );
    main.openPage(trip());
    await tester.pumpAndSettle();
    expect(find.byType(ItineraryDetailScreen), findsOneWidget);
    expect(find.byType(NavigationBar).hitTestable(), findsOneWidget);

    openExportTripScreen(tester.element(find.byType(ItineraryDetailScreen)));
    await tester.pumpAndSettle();
    main.openPage(trip());
    await tester.pumpAndSettle();
    expect(find.byType(ItineraryDetailScreen).hitTestable(), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(ExportDayScreen), findsOneWidget);
  });

  testWidgets('換旅途資料夾後，各分頁回到第一頁，不留舊資料夾的頁面', (tester) async {
    await pumpMain(tester);
    await openDay(tester);
    await tapTab(tester, '代購清單');
    settings.switchTo('/other');
    await tester.pumpAndSettle();
    await tapTab(tester, '行程導覽');
    expect(find.byType(DayScreen), findsNothing);
    expect(find.byType(ItineraryListScreen), findsOneWidget);
  });
}

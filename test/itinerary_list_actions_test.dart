import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/states/settings_state.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';
import 'package:vault_trip/views/export/export_day_screen.dart';
import 'package:vault_trip/views/itinerary/itinerary_list_screen.dart';
import 'package:vault_trip/views/itinerary/wishlist_screen.dart';

class _FakeNotes extends ParsedNotesNotifier {
  @override
  Future<ParsedNotesState> build() async =>
      const ParsedNotesState(isLoading: false, notes: []);
}

class _FakeSettings extends SettingsNotifier {
  @override
  Future<SettingsState> build() async =>
      const SettingsState(isLoading: false, vaultPath: '/trip');
}

void main() {
  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsProvider.overrideWith(() => _FakeSettings()),
          parsedNotesProvider.overrideWith(() => _FakeNotes()),
        ],
        child: MaterialApp(
          builder: legacyMaterialBridge,
          home: const ItineraryListScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('搜尋鈕只負責搜尋；待選行程與匯出在右上角', (tester) async {
    await pump(tester);
    expect(find.byType(FloatingActionButton), findsOneWidget);
    expect(find.byKey(const Key('list-wishlist')), findsOneWidget);
    expect(find.byKey(const Key('trips-export')), findsOneWidget);
    await tester.longPress(find.byKey(const Key('open-search')));
    await tester.pump();
    expect(find.byType(FloatingActionButton), findsOneWidget);
    expect(find.byKey(const Key('list-wishlist')), findsOneWidget);
  });

  Future<void> tapAndOpen(WidgetTester tester, Key key) async {
    await tester.tap(find.byKey(key));
    // 先一格讓路由推進去，再等轉場跑完（頁面載入中，不能用 pumpAndSettle）
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    });
  }

  testWidgets('右上角：待選行程進待選頁', (tester) async {
    await pump(tester);
    await tapAndOpen(tester, const Key('list-wishlist'));
    expect(find.byType(WishlistScreen), findsOneWidget);
  });

  testWidgets('右上角：匯出行程進匯出頁', (tester) async {
    await pump(tester);
    await tapAndOpen(tester, const Key('trips-export'));
    expect(find.byType(ExportDayScreen), findsOneWidget);
  });
}

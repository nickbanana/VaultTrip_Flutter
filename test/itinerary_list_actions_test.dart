import 'support/l10n.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';
import 'package:vault_trip/views/export/export_day_screen.dart';
import 'package:vault_trip/views/itinerary/itinerary_list_screen.dart';
import 'package:vault_trip/views/itinerary/wishlist_screen.dart';

import 'support/fakes.dart';

class _FakeNotes extends ParsedNotesNotifier {
  @override
  Future<ParsedNotesState> build() async => const ParsedNotesState(notes: []);
}

void main() {
  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsProvider.overrideWith(() => FakeSettings('/trip')),
          parsedNotesProvider.overrideWith(() => _FakeNotes()),
        ],
        child: MaterialApp(
          localizationsDelegates: testLocalizationsDelegates,
          supportedLocales: const [Locale('zh', 'TW')],
          locale: testLocale,

          builder: legacyMaterialBridge,
          home: const ItineraryListScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('有搜尋鈕；待選行程與匯出在右上角', (tester) async {
    await pump(tester);
    expect(find.byType(FloatingActionButton), findsOneWidget);
    expect(find.byKey(const Key('list-wishlist')), findsOneWidget);
    expect(find.byKey(const Key('trips-export')), findsOneWidget);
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

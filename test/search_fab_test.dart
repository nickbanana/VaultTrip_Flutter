import 'support/l10n.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/providers/search_provider.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';
import 'package:vault_trip/views/search/search_screen.dart';
import 'package:vault_trip/widgets/common/search_fab.dart';

void main() {
  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [searchIndexProvider.overrideWith((ref) async => [])],
        child: MaterialApp(
          localizationsDelegates: testLocalizationsDelegates,
          supportedLocales: const [Locale('zh', 'TW')],
          locale: testLocale,

          builder: legacyMaterialBridge,
          home: const Scaffold(
            body: SizedBox.expand(),
            floatingActionButton: SearchFab(),
          ),
        ),
      ),
    );
  }

  testWidgets('點一下直接開全域搜尋', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const Key('open-search')));
    await tester.pumpAndSettle();
    expect(find.byType(SearchScreen), findsOneWidget);
  });

  testWidgets('長按不展開任何選單，仍是搜尋圖示', (tester) async {
    await pump(tester);
    await tester.longPress(find.byKey(const Key('open-search')));
    await tester.pump();
    expect(find.byIcon(Icons.close), findsNothing);
    expect(find.byIcon(Icons.search), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsOneWidget);
  });
}

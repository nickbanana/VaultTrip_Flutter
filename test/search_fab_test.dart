import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';
import 'package:vault_trip/views/search/search_screen.dart';
import 'package:vault_trip/widgets/common/search_fab.dart';

void main() {
  Future<void> pump(WidgetTester tester, SearchFab fab) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          builder: legacyMaterialBridge,
          home: Scaffold(
            body: const SizedBox.expand(),
            floatingActionButton: fab,
          ),
        ),
      ),
    );
  }

  testWidgets('點一下直接開全域搜尋', (tester) async {
    await pump(tester, const SearchFab());
    await tester.tap(find.byKey(const Key('open-search')));
    await tester.pumpAndSettle();
    expect(find.byType(SearchScreen), findsOneWidget);
  });

  testWidgets('沒有其他功能時長按不展開', (tester) async {
    await pump(tester, const SearchFab());
    await tester.longPress(find.byKey(const Key('open-search')));
    await tester.pump();
    expect(find.byIcon(Icons.close), findsNothing);
    expect(find.byIcon(Icons.search), findsOneWidget);
  });

  testWidgets('長按展開：第一個項目最靠近搜尋鈕，點項目執行並收起', (tester) async {
    var shopping = 0;
    await pump(
      tester,
      SearchFab(
        actions: [
          SearchFabAction(
            key: const Key('a1'),
            icon: Icons.shopping_basket_outlined,
            label: '代購清單',
            onPressed: () => shopping++,
          ),
          SearchFabAction(
            key: const Key('a2'),
            icon: Icons.ios_share,
            label: '匯出行程',
            onPressed: () {},
          ),
        ],
      ),
    );
    expect(find.text('代購清單'), findsNothing);

    await tester.longPress(find.byKey(const Key('open-search')));
    await tester.pumpAndSettle();
    final search = tester.getTopLeft(find.byKey(const Key('open-search'))).dy;
    final a1 = tester.getTopLeft(find.byKey(const Key('a1'))).dy;
    final a2 = tester.getTopLeft(find.byKey(const Key('a2'))).dy;
    expect(a1, lessThan(search));
    expect(a2, lessThan(a1));

    await tester.tap(find.byKey(const Key('a1')));
    await tester.pumpAndSettle();
    expect(shopping, 1);
    expect(find.text('代購清單'), findsNothing);
  });

  testWidgets('展開時點搜尋鈕只收起，不開搜尋', (tester) async {
    await pump(
      tester,
      SearchFab(
        actions: [
          SearchFabAction(
            icon: Icons.ios_share,
            label: '匯出行程',
            onPressed: () {},
          ),
        ],
      ),
    );
    await tester.longPress(find.byKey(const Key('open-search')));
    await tester.pumpAndSettle();
    expect(find.text('匯出行程'), findsOneWidget);
    await tester.tap(find.byKey(const Key('open-search')));
    await tester.pumpAndSettle();
    expect(find.text('匯出行程'), findsNothing);
    expect(find.byType(SearchScreen), findsNothing);
  });
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/providers/day_view_mode_provider.dart';
import 'package:vault_trip/views/itinerary/day_screen.dart';
import 'package:vault_trip/views/itinerary/itinerary_detail_screen.dart';

import 'regressions/screen_harness.dart';

const _trip =
    '## 📋 行程概要\n\n### 📆 2025/10/18（六）\n- 09:00-10:00 早餐\n- 11:00 午餐\n\n'
    '### 📆 2025/10/19（日）\n- 14:00-15:00 咖啡\n';

void main() {
  test('預設時間軸；啟動帶入的值是初始值；select 會更新', () async {
    final fresh = ProviderContainer();
    addTearDown(fresh.dispose);
    expect(fresh.read(dayViewModeProvider), DayViewMode.timeline);

    final saved = ProviderContainer(
      overrides: [
        initialDayViewModeProvider.overrideWithValue(DayViewMode.list),
      ],
    );
    addTearDown(saved.dispose);
    expect(saved.read(dayViewModeProvider), DayViewMode.list);
    await saved.read(dayViewModeProvider.notifier).select(DayViewMode.timeline);
    expect(saved.read(dayViewModeProvider), DayViewMode.timeline);
  });

  test('存的文字認不得就用預設', () {
    expect(dayViewModeFrom('list'), DayViewMode.list);
    expect(dayViewModeFrom('map'), DayViewMode.map);
    expect(dayViewModeFrom('別的'), DayViewMode.timeline);
    expect(dayViewModeFrom(null), DayViewMode.timeline);
  });

  testWidgets('單日頁切到清單，換天後仍是清單，再切回時間軸', (tester) async {
    final vault = Vault.create()..write('trip.md', _trip);
    await vault.pump(
      tester,
      DayScreen(note: itineraryOf(_trip), section: '📋 行程概要', index: 0),
    );
    Finder option(String text) => find.descendant(
      of: find.byKey(const Key('day-view-mode')),
      matching: find.text(text),
    );
    expect(find.byKey(const Key('day-view-toggle')), findsNothing);
    expect(find.byKey(const Key('timeline-grid')), findsOneWidget);

    await tester.tap(option('清單'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('timeline-grid')), findsNothing);
    expect(find.textContaining('早餐'), findsOneWidget);

    await tester.tap(find.byKey(const Key('day-next')));
    await tester.pumpAndSettle();
    expect(find.textContaining('咖啡'), findsOneWidget);
    expect(find.byKey(const Key('timeline-grid')), findsNothing);

    await tester.tap(option('時間軸'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('timeline-grid')), findsOneWidget);
  });

  testWidgets('行程詳細頁仍有自己的切換鈕', (tester) async {
    final vault = Vault.create()..write('trip.md', _trip);
    await vault.pump(tester, ItineraryDetailScreen(note: itineraryOf(_trip)));
    expect(find.byKey(const Key('day-view-toggle')), findsWidgets);
  });
}

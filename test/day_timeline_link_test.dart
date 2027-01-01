import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/providers/day_view_mode_provider.dart';
import 'package:vault_trip/theme/legacy_material_bridge.dart';
import 'package:vault_trip/widgets/itinerary/day_timeline.dart';

import 'support/l10n.dart';

const _content = '- 09:00-10:00 散步\n- 11:00-12:00 午餐\n- 住宿 旅館\n- 帶傘\n';

void main() {
  final moved = <int>[];
  final resized = <int>[];
  int? selected;
  var labels = <int, String>{};

  setUp(() {
    moved.clear();
    resized.clear();
    selected = null;
    labels = {0: '2–4'};
  });

  Future<void> pump(
    WidgetTester tester, {
    bool linked = true,
    int? now,
    bool editable = false,
  }) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          localizationsDelegates: testLocalizationsDelegates,
          supportedLocales: const [Locale('zh', 'TW')],
          locale: testLocale,
          builder: legacyMaterialBridge,
          home: Scaffold(
            body: SingleChildScrollView(
              child: StatefulBuilder(
                builder: (context, setState) => DayContent(
                  content: _content,
                  sourcePath: null,
                  view: linked ? DayViewMode.map : DayViewMode.timeline,
                  hourHeight: 80,
                  onEditItem: (_, _) async {},
                  onAddItem: editable ? (_) async {} : null,
                  onMoveItem: editable
                      ? (_, _, start) async => moved.add(start)
                      : null,
                  onResizeItem: editable
                      ? (_, _, end) async => resized.add(end)
                      : null,
                  mapLink: linked
                      ? TimelineMapLink(
                          labels: labels,
                          mapped: const {0, 2},
                          selected: selected,
                          onSelect: (i) => setState(() => selected = i),
                          nowMinutes: now,
                          itemKey: (i) => ValueKey('scroll-$i'),
                          nowKey: const ValueKey('scroll-now'),
                        )
                      : null,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  final dialog = find.byKey(const Key('item-view-dialog'));

  for (final (name, key, index) in [
    ('有時間的項目', 'timeline-event-0', 0),
    ('全日項目', 'all-day-item-2', 2),
  ]) {
    testWidgets('$name有點：第一下選取，已選取再點才開視窗', (tester) async {
      await pump(tester);
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
      expect(selected, index);
      expect(dialog, findsNothing);
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
      expect(dialog, findsOneWidget);
    });
  }

  testWidgets('沒有點的項目：點一下就開視窗', (tester) async {
    for (final key in ['timeline-event-1', 'all-day-item-3']) {
      await pump(tester);
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
      expect(dialog, findsOneWidget);
      expect(selected, isNull);
      await tester.tap(find.byKey(const Key('item-view-close')));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('顯示編號；捲動定位用的 key 掛在項目上', (tester) async {
    await pump(tester);
    expect(
      find.descendant(
        of: find.byKey(const Key('timeline-label-0')),
        matching: find.text('2–4'),
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('timeline-label-1')), findsNothing);
    for (final i in [0, 2]) {
      expect(find.byKey(ValueKey('scroll-$i')), findsOneWidget);
    }
  });

  testWidgets('全日項目有編號時也顯示（整天都沒寫時間的日子）', (tester) async {
    labels = {0: '1', 2: '2'};
    await pump(tester);
    expect(find.byKey(const Key('timeline-label-2')), findsOneWidget);
    expect(find.byKey(const Key('timeline-label-3')), findsNothing);
  });

  testWidgets('現在時間線畫在對的高度；超出格線範圍時不畫', (tester) async {
    // 格線 09:00 起，每小時 80
    await pump(tester, now: 10 * 60 + 30);
    final line = find.byKey(const Key('timeline-now'));
    expect(
      tester.getCenter(line).dy -
          tester.getTopLeft(find.byKey(const Key('timeline-grid'))).dy,
      closeTo(120, 1),
    );
    expect(find.byKey(const ValueKey('scroll-now')), findsOneWidget);
    await pump(tester, now: 8 * 60);
    expect(line, findsNothing);
    await pump(tester, now: 13 * 60);
    expect(line, findsNothing);
  });

  testWidgets('接上地圖後，長按拖曳與調時長仍會呼叫回呼', (tester) async {
    await pump(tester, editable: true, now: 9 * 60 + 30);
    Future<void> drag(Finder at, double dy) async {
      final g = await tester.startGesture(tester.getCenter(at));
      await tester.pump(const Duration(milliseconds: 600));
      await g.moveBy(Offset(0, dy));
      await tester.pump();
      await g.up();
      await tester.pumpAndSettle();
    }

    await drag(find.byKey(const Key('timeline-event-0')), 80);
    expect(moved, [600]);
    await drag(find.byKey(const Key('timeline-move-0-resize')), 80);
    expect(resized, [660]);
    expect(selected, isNull);
  });

  testWidgets('不帶 mapLink：點一下就開視窗、沒有編號與現在線', (tester) async {
    await pump(tester, linked: false);
    expect(find.byKey(const Key('timeline-label-0')), findsNothing);
    expect(find.byKey(const Key('timeline-now')), findsNothing);
    await tester.tap(find.byKey(const Key('timeline-event-0')));
    await tester.pumpAndSettle();
    expect(dialog, findsOneWidget);
  });
}

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/widgets/map/day_route_map.dart';
import 'package:vault_trip/widgets/map/numbered_marker.dart';

import 'support/fakes.dart';

const a = LatLng(35, 139);
const b = LatLng(35.01, 139.01);
const c = LatLng(35.02, 139.02);

RoutePin pin(LatLng p, [String label = '1']) => (
  id: '${p.latitude}',
  label: label,
  name: '景點$label',
  position: p,
  onTap: () {},
);

LoosePin place(LatLng p, [VoidCallback? onTap]) =>
    (id: '${p.latitude}', name: '景點', position: p, onTap: onTap ?? () {});

DayRouteMap m(
  List<LatLng> points, {
  String dayKey = 'day',
  List<LatLng> focus = const [],
  int token = 0,
  List<LatLng> line = const [],
  List<LoosePin> loose = const [],
  List<LoosePin> unscheduled = const [],
  List<LatLng> fallback = const [],
}) => DayRouteMap(
  dayKey: dayKey,
  pins: [for (final p in points) pin(p)],
  line: line,
  loose: loose,
  unscheduled: unscheduled,
  fallback: fallback,
  focus: focus,
  focusToken: token,
);

GoogleMap theMap(WidgetTester tester) =>
    tester.widget<GoogleMap>(find.byType(GoogleMap));

List<Marker> markersWith(GoogleMap map, String prefix) => [
  for (final x in map.markers)
    if (x.markerId.value.startsWith(prefix)) x,
];

Iterable<Object?> cameraMoves() => mapCalls
    .where((c) => c.method == 'camera#animate')
    .map((c) => (c.arguments as Map)['cameraUpdate']);

void main() {
  setUp(useFakeGoogleMaps);

  Future<void> pump(WidgetTester tester, DayRouteMap map) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: map)));
    await tester.pumpAndSettle();
  }

  test('鏡頭：首次、換天、點有增減才縮放；順序改變不動；選取才對準', () {
    expect(cameraMoveFor(null, m([a, b])), CameraMove.fit);
    expect(cameraMoveFor(m([a, b]), m([b, a])), CameraMove.none);
    expect(cameraMoveFor(m([a, b]), m([a, b, c])), CameraMove.fit);
    expect(cameraMoveFor(m([a, b]), m([a])), CameraMove.fit);
    expect(cameraMoveFor(m([a]), m([a], dayKey: 'x')), CameraMove.fit);
    expect(
      cameraMoveFor(m([a, b]), m([a, b], focus: [a], token: 1)),
      CameraMove.focus,
    );
    // 取消選取、只有沒排的景點改變
    expect(
      cameraMoveFor(m([a, b], focus: [a], token: 1), m([a, b], token: 1)),
      CameraMove.none,
    );
    expect(
      cameraMoveFor(m([a]), m([a], unscheduled: [place(c)])),
      CameraMove.none,
    );
  });

  test('縮放範圍：當天的點；一個都沒有才用沒排的景點，再沒有才用備用的', () {
    expect(fitTargets(m([], fallback: [b])), [b]);
    expect(fitTargets(m([], unscheduled: [place(c)], fallback: [b])), [c]);
    expect(fitTargets(m([a], loose: [place(b)], unscheduled: [place(c)])), [
      a,
      b,
    ]);
    expect(fitTargets(m([], unscheduled: [place(c)])), [c]);
    expect(fitTargets(m([])), isEmpty);
  });

  testWidgets('沒排的景點都掛同一個 cluster，當天的不掛', (tester) async {
    await pump(
      tester,
      m([a, b], loose: [place(c)], unscheduled: [place(c), place(b)]),
    );
    final map = theMap(tester);
    expect(map.clusterManagers, hasLength(1));
    expect(markersWith(map, 'unscheduled_'), hasLength(2));
    expect(
      markersWith(map, 'unscheduled_').every(
        (x) =>
            x.clusterManagerId == map.clusterManagers.single.clusterManagerId,
      ),
      isTrue,
    );
    for (final prefix in ['stop_', 'loose_']) {
      expect(markersWith(map, prefix), isNotEmpty);
      expect(
        markersWith(map, prefix).every((x) => x.clusterManagerId == null),
        isTrue,
      );
    }
  });

  testWidgets('點標記呼叫 onTap，不開氣泡', (tester) async {
    var tapped = 0;
    await pump(tester, m([a], unscheduled: [place(c, () => tapped++)]));
    final marker = markersWith(theMap(tester), 'unscheduled_').single;
    expect(marker.consumeTapEvents, isTrue);
    marker.onTap!();
    expect(tapped, 1);
  });

  testWidgets('連線照站序、可以重複經過同一點', (tester) async {
    await pump(tester, m([a, b], line: [a, b, a]));
    final line = theMap(tester).polylines.single;
    expect(line.points, [a, b, a]);
    expect(line.patterns, isNotEmpty, reason: '虛線');
  });

  testWidgets('不到兩站沒有連線', (tester) async {
    await pump(tester, m([a], line: [a]));
    expect(theMap(tester).polylines, isEmpty);
  });

  testWidgets('打開時縮放到所有點；座標全相同時用 zoom 15', (tester) async {
    await pump(tester, m([a, b]));
    expect(
      cameraMoves().single,
      CameraUpdate.newLatLngBounds(
        LatLngBounds(southwest: a, northeast: b),
        48,
      ).toJson(),
    );

    mapCalls.clear();
    await pump(tester, m([a, a], dayKey: 'x'));
    expect(cameraMoves().single, CameraUpdate.newLatLngZoom(a, 15).toJson());
  });

  testWidgets('順序改變不動鏡頭；選取的點對準', (tester) async {
    await pump(tester, m([a, b]));
    mapCalls.clear();
    await pump(tester, m([b, a]));
    expect(cameraMoves(), isEmpty);
    await pump(tester, m([b, a], focus: [a], token: 1));
    expect(cameraMoves(), hasLength(1));
  });

  testWidgets('點 cluster 放大到它的範圍；裡面座標全相同時放大到該點', (tester) async {
    await pump(tester, m([a], unscheduled: [place(b), place(c)]));
    mapCalls.clear();
    final manager = theMap(tester).clusterManagers.single;
    void tap(LatLng sw, LatLng ne) => manager.onClusterTap!(
      Cluster(
        manager.clusterManagerId,
        const [MarkerId('x'), MarkerId('y')],
        position: sw,
        bounds: LatLngBounds(southwest: sw, northeast: ne),
      ),
    );
    tap(b, c);
    tap(c, c);
    await tester.pumpAndSettle();
    expect(cameraMoves(), [
      CameraUpdate.newLatLngBounds(
        LatLngBounds(southwest: b, northeast: c),
        48,
      ).toJson(),
      CameraUpdate.newLatLngZoom(c, 17).toJson(),
    ]);
  });

  testWidgets('地圖建立完成前移除元件：不丟例外', (tester) async {
    final ready = mapReady = Completer<void>();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: m([a, b]))));
    await tester.pumpWidget(const SizedBox());
    ready.complete();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(cameraMoves(), isEmpty);
  });

  testWidgets('編號圖畫得出來，同樣的編號只畫一次', (tester) async {
    await tester.runAsync(() async {
      final cache = NumberedMarkerCache(pixelRatio: 2);
      Future<BitmapDescriptor> of(String label) => cache.of(
        label,
        fill: Colors.red,
        text: Colors.white,
        selected: false,
      );
      final one = await of('1');
      expect(one, isA<BytesMapBitmap>());
      expect(identical(await of('1'), one), isTrue);
      expect(identical(await of('1·4'), one), isFalse);
    });
  });
}

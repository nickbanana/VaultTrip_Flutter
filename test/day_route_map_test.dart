import 'dart:async';
import 'dart:ui' show instantiateImageCodec;

import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/widgets/map/day_route_map.dart';
import 'package:vault_trip/widgets/map/numbered_marker.dart';

import 'support/fakes.dart';

const a = LatLng(35, 139);
const b = LatLng(35.01, 139.01);
const c = LatLng(35.02, 139.02);

RoutePin pin(LatLng p, [String label = '1', VoidCallback? onTap]) => (
  id: '${p.latitude}',
  label: label,
  name: '景點$label',
  position: p,
  onTap: onTap ?? () {},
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
  List<LoosePin> hotels = const [],
  List<LoosePin> unscheduled = const [],
  List<LatLng> fallback = const [],
  MapDot? dot,
  bool flowing = false,
}) => DayRouteMap(
  dayKey: dayKey,
  pins: [for (final p in points) pin(p)],
  line: line,
  loose: loose,
  hotels: hotels,
  unscheduled: unscheduled,
  fallback: fallback,
  dot: dot,
  flowing: flowing,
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

  testWidgets('飯店：畫成圖示，鏡頭範圍包含它；紅點停在飯店時點了等於點飯店', (tester) async {
    var taps = 0;
    final map = m(
      [a],
      hotels: [place(b, () => taps++)],
      dot: (from: b, to: a, fraction: 0),
    );
    expect(fitTargets(map), [a, b]);
    expect(cameraMoveFor(m([a]), map), CameraMove.fit);
    await tester.runAsync(() async {
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: map)));
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();
    final hotel = markersWith(theMap(tester), 'hotel_').single;
    expect(hotel.anchor, const Offset(0.5, 0.5), reason: '圖畫好了');
    markersWith(theMap(tester), 'now').single.onTap!();
    expect(taps, 1);
  });

  test('飯店太遠會讓當天的點疊在一起時，鏡頭只看當天的點', () {
    const far = LatLng(35.44, 138.8);
    const near = LatLng(35.03, 139.03);
    // 每間分開看
    expect(fitTargets(m([a, b], hotels: [place(near), place(far)])), [
      a,
      b,
      near,
    ]);
    // 只有一個點不會疊；沒有點時看飯店
    expect(fitTargets(m([a], hotels: [place(far)])), [a, far]);
    expect(fitTargets(m([], hotels: [place(near), place(far)])), [near, far]);
    // 兩站只差約 50 公尺：約 1 公里的飯店仍在畫面裡，約 4 公里的不在
    const beside = LatLng(35.0005, 139);
    const walk = LatLng(35.01, 139);
    expect(fitTargets(m([a, beside], hotels: [place(walk), place(near)])), [
      a,
      beside,
      walk,
    ]);
  });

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

  testWidgets('停在站上的紅點畫在角落，中間是透明的，看得到編號', (tester) async {
    await tester.runAsync(() async {
      final cache = NumberedMarkerCache(pixelRatio: 1);
      final icon =
          await cache.dot(
                fill: Colors.red,
                border: Colors.white,
                diameter: 22,
                corner: true,
              )
              as BytesMapBitmap;
      final codec = await instantiateImageCodec(icon.byteData);
      final image = (await codec.getNextFrame()).image;
      final data = (await image.toByteData())!;
      int alpha(int x, int y) => data.getUint8((y * image.width + x) * 4 + 3);
      final center = image.width ~/ 2;
      expect(alpha(center, center), 0);
      expect(alpha(center - 4, center + 5), 0);
      expect(alpha(image.width - 11, 11), 255);
    });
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

  group('紅點', () {
    final mid = pointAlong(a, b, 0.5);
    MapDot at(double fraction) => (from: a, to: b, fraction: fraction);

    Future<void> show(
      WidgetTester tester,
      MapDot? dot, {
      bool flowing = false,
      String dayKey = 'day',
      bool ticking = true,
      bool still = false,
    }) => tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: still),
          child: TickerMode(
            enabled: ticking,
            child: Scaffold(
              body: m(
                [a, b],
                line: [a, b],
                dayKey: dayKey,
                dot: dot,
                flowing: flowing,
              ),
            ),
          ),
        ),
      ),
    );

    LatLng? marker(WidgetTester tester, String id) =>
        markersWith(theMap(tester), id).firstOrNull?.position;

    test('pointAlong 頭尾與中點', () {
      expect(pointAlong(a, b, 0), a);
      expect(pointAlong(a, b, 1), b);
      expect(mid.latitude, closeTo(35.005, 1e-9));
      expect(mid.longitude, closeTo(139.005, 1e-9));
    });

    testWidgets('dot 為 null 時沒有紅點', (tester) async {
      await show(tester, null);
      expect(marker(tester, 'now'), isNull);
      expect(marker(tester, 'flow'), isNull);
    });

    testWidgets('位置改變：400 毫秒滑到新位置，倒退也一樣', (tester) async {
      await show(tester, at(0.5));
      expect(marker(tester, 'now'), mid, reason: '第一次直接出現');
      await tester.pump(const Duration(seconds: 1));
      await show(tester, at(0));
      await tester.pump(const Duration(milliseconds: 200));
      expect(
        marker(tester, 'now')!.longitude,
        allOf(greaterThan(a.longitude), lessThan(mid.longitude)),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(marker(tester, 'now'), a);
    });

    testWidgets('換天：紅點直接出現在新位置，不從前一天滑過來', (tester) async {
      await show(tester, at(0.5));
      await tester.pump(const Duration(seconds: 1));
      await show(tester, at(0), dayKey: 'x');
      expect(marker(tester, 'now'), a);
    });

    testWidgets('亮點用 2.5 秒滑到下一站，停到第 10 秒再滑下一次', (tester) async {
      await show(tester, at(0.5), flowing: true);
      await tester.pump();
      final seen = <double>[];
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 500));
        seen.add(marker(tester, 'flow')!.longitude);
      }
      expect(seen, [...seen]..sort());
      expect(seen.toSet(), hasLength(4));
      expect(seen.first, greaterThan(mid.longitude));
      expect(seen.last, lessThan(b.longitude));
      // 停的時候沒有亮點，也不畫任何一格（省電的重點）
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      expect(marker(tester, 'flow'), isNull);
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.pump(const Duration(seconds: 7));
      expect(marker(tester, 'flow'), isNull);
      expect(tester.binding.hasScheduledFrame, isFalse);
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        marker(tester, 'flow')!.longitude,
        inExclusiveRange(mid.longitude, seen.last),
      );
      await show(tester, null);
    });

    testWidgets('停的時候不再需要流動：之後不會再滑', (tester) async {
      await show(tester, at(0.5), flowing: true);
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
      await show(tester, at(0.5));
      await tester.pump(const Duration(seconds: 10));
      expect(marker(tester, 'flow'), isNull);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('更新不超過每 100 毫秒一次', (tester) async {
      await show(tester, at(0), flowing: true);
      await tester.pump();
      mapCalls.clear();
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      final updates = mapCalls.where((c) => c.method == 'markers#update');
      expect(updates.length, inInclusiveRange(5, 10));
      await show(tester, null);
    });

    testWidgets('不流動、TickerMode 關閉時沒有排程中的畫面', (tester) async {
      await show(tester, at(0));
      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse);
      await show(tester, at(0), flowing: true, ticking: false);
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.binding.hasScheduledFrame, isFalse);
      await show(tester, at(0));
    });

    testWidgets('動畫時只送移動的亮點，其他標記與連線不重送', (tester) async {
      final unscheduled = [place(c)];
      Widget build() => MaterialApp(
        home: Scaffold(
          body: m(
            [a, b],
            line: [a, b],
            loose: [place(const LatLng(35.03, 139))],
            unscheduled: unscheduled,
            dot: at(0),
            flowing: true,
          ),
        ),
      );
      await tester.pumpWidget(build());
      await tester.pump();
      mapCalls.clear();
      await tester.pump(const Duration(milliseconds: 1000));
      final changed = {
        for (final c in mapCalls.where((c) => c.method == 'markers#update'))
          for (final x in (c.arguments as Map)['markersToChange'] as List)
            (x as Map)['markerId'],
      };
      expect(changed, {'flow'});
      final lines = [
        for (final c in mapCalls.where((c) => c.method == 'polylines#update'))
          ...(c.arguments as Map)['polylinesToChange'] as List,
      ];
      expect(lines, isEmpty);
      await show(tester, null);
    });

    testWidgets('停在站上時點紅點等於點那一站；亮點不擋住站的標記', (tester) async {
      var tapped = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DayRouteMap(
              dayKey: 'day',
              pins: [pin(a, '1', () => tapped++), pin(b, '2')],
              line: const [a, b],
              dot: at(0),
              flowing: true,
            ),
          ),
        ),
      );
      final markers = theMap(tester).markers;
      Marker byId(String id) =>
          markers.singleWhere((x) => x.markerId.value == id);
      byId('now').onTap!();
      expect(tapped, 1);
      expect(
        byId('flow').zIndexInt,
        lessThan(markersWith(theMap(tester), 'stop_').first.zIndexInt),
      );
      await show(tester, null);
    });

    testWidgets('系統關閉動畫：沒有亮點、紅點直接到位，這段線加粗', (tester) async {
      await show(tester, at(0.5), flowing: true, still: true);
      await tester.pumpAndSettle();
      expect(marker(tester, 'flow'), isNull);
      final segment = theMap(
        tester,
      ).polylines.singleWhere((l) => l.polylineId.value == 'segment');
      expect(segment.points, [mid, b]);
      expect(segment.width, 6);
      await show(tester, at(0), still: true);
      expect(marker(tester, 'now'), a);
    });

    testWidgets('動畫不會移動鏡頭', (tester) async {
      await show(tester, at(0));
      await tester.pumpAndSettle();
      mapCalls.clear();
      await show(tester, at(0.5), flowing: true);
      await tester.pump(const Duration(seconds: 3));
      expect(cameraMoves(), isEmpty);
      await show(tester, null);
    });
  });
}

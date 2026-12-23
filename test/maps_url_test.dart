import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/services/maps_url.dart';

void main() {
  test('?q=緯度,經度', () {
    final p = parseMapsUrlCoordinates(
      'https://maps.google.com/?q=35.6586,139.7454',
    );
    expect(p, (latitude: 35.6586, longitude: 139.7454));
  });

  test('?api=1&query=緯度,經度（含 %2C）', () {
    expect(
      parseMapsUrlCoordinates(
        'https://www.google.com/maps/search/?api=1&query=35.1%2C139.2',
      ),
      (latitude: 35.1, longitude: 139.2),
    );
  });

  test('/@緯度,經度,縮放', () {
    expect(
      parseMapsUrlCoordinates(
        'https://www.google.com/maps/place/Tokyo+Tower/@35.6586,139.7454,17z',
      ),
      (latitude: 35.6586, longitude: 139.7454),
    );
  });

  test('!3d!4d 優先於 /@（前者是地點本身）', () {
    const url =
        'https://www.google.com/maps/place/X/@35.0,139.0,17z/data=!3m1!4b1!4m6!3m5!1s0x0:0x1!8m2!3d35.6586!4d139.7454';
    expect(parseMapsUrlCoordinates(url), (
      latitude: 35.6586,
      longitude: 139.7454,
    ));
  });

  test('負的經緯度', () {
    expect(
      parseMapsUrlCoordinates('https://maps.google.com/?q=-33.8568,151.2153'),
      (latitude: -33.8568, longitude: 151.2153),
    );
  });

  test('Markdown 連結也能解析', () {
    expect(
      parseMapsUrlCoordinates(
        '[淺草寺](https://maps.google.com/?q=35.7148,139.7967)',
      ),
      (latitude: 35.7148, longitude: 139.7967),
    );
  });

  test('沒有座標（只有名稱與 place id）或超出範圍時回傳 null', () {
    expect(
      parseMapsUrlCoordinates(
        'https://www.google.com/maps/search/?api=1&query=Sample+Hotel&query_place_id=ChIJ_FAKE_0001',
      ),
      isNull,
    );
    expect(
      parseMapsUrlCoordinates('https://maps.google.com/?q=95.0,10.0'),
      isNull,
    );
    expect(parseMapsUrlCoordinates(''), isNull);
  });

  group('googleMapsDirectionsUri', () {
    test('有座標：目的地用座標，預設大眾運輸', () {
      final uri = googleMapsDirectionsUri(
        coordinates: (latitude: 35.7148, longitude: 139.7967),
        name: '淺草寺',
      )!;
      expect(uri.host, 'www.google.com');
      expect(uri.path, '/maps/dir/');
      expect(uri.queryParameters, {
        'api': '1',
        'destination': '35.7148,139.7967',
        'travelmode': 'transit',
      });
    });

    test('有地圖 ID：一併帶上', () {
      final uri = googleMapsDirectionsUri(
        coordinates: (latitude: 1.5, longitude: 2.5),
        placeId: ' ChIJabc ',
      )!;
      expect(uri.queryParameters['destination_place_id'], 'ChIJabc');
    });

    test('沒有座標：用名稱加地址搜尋，也可以只有名稱', () {
      expect(
        googleMapsDirectionsUri(
          name: '築地場外市場',
          address: '築地 4 丁目',
        )!.queryParameters['destination'],
        '築地場外市場 築地 4 丁目',
      );
      expect(
        googleMapsDirectionsUri(name: '築地場外市場')!.queryParameters['destination'],
        '築地場外市場',
      );
    });

    test('可改交通方式；什麼都沒有時回傳 null', () {
      expect(
        googleMapsDirectionsUri(
          name: 'x',
          travelMode: 'walking',
        )!.queryParameters['travelmode'],
        'walking',
      );
      expect(googleMapsDirectionsUri(name: '  ', address: ''), isNull);
    });
  });

  group('整天路線', () {
    ({double latitude, double longitude}) pt(int i) =>
        (latitude: 35.0 + i / 100, longitude: 139.0 + i / 100);

    test('起點、終點與中途點用 | 分隔，預設走路', () {
      final uri = googleMapsRouteUri([pt(0), pt(1), pt(2), pt(3)])!;
      expect(uri.host, 'www.google.com');
      expect(uri.path, '/maps/dir/');
      expect(uri.queryParameters['api'], '1');
      expect(uri.queryParameters['origin'], '35.0,139.0');
      expect(uri.queryParameters['destination'], '35.03,139.03');
      expect(uri.queryParameters['waypoints'], '35.01,139.01|35.02,139.02');
      expect(uri.queryParameters['travelmode'], 'walking');
      expect(uri.toString(), contains('%7C'));
    });

    test('兩站沒有中途點；不到兩站或超過上限回傳 null', () {
      final two = googleMapsRouteUri([pt(0), pt(1)], travelMode: 'driving')!;
      expect(two.queryParameters.containsKey('waypoints'), isFalse);
      expect(two.queryParameters['travelmode'], 'driving');
      expect(googleMapsRouteUri([pt(0)]), isNull);
      expect(googleMapsRouteUri([for (var i = 0; i < 12; i++) pt(i)]), isNull);
      expect(
        googleMapsRouteUri([
          for (var i = 0; i < 11; i++) pt(i),
        ]).toString().length,
        lessThan(2048),
      );
    });

    test('切段：前後段共用一站，每段最多 11 站', () {
      expect(routeSegments(0), isEmpty);
      expect(routeSegments(1), isEmpty);
      expect(routeSegments(2), [(from: 0, to: 1)]);
      expect(routeSegments(11), [(from: 0, to: 10)]);
      expect(routeSegments(12), [(from: 0, to: 10), (from: 10, to: 11)]);
      expect(routeSegments(21), [(from: 0, to: 10), (from: 10, to: 20)]);
      expect(routeSegments(5, maxStops: 3), [
        (from: 0, to: 2),
        (from: 2, to: 4),
      ]);
    });

    test('導航連結可指定出發座標（兩站之間的大眾運輸）', () {
      final uri = googleMapsDirectionsUri(origin: pt(0), coordinates: pt(1))!;
      expect(uri.queryParameters['origin'], '35.0,139.0');
      expect(uri.queryParameters['destination'], '35.01,139.01');
      expect(uri.queryParameters['travelmode'], 'transit');
      expect(
        googleMapsDirectionsUri(
          coordinates: pt(1),
        )!.queryParameters.containsKey('origin'),
        isFalse,
      );
    });
  });
}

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
}

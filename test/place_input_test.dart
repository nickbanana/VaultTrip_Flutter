import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/services/place_input.dart';

void main() {
  test('直接貼座標：保留原字串，接受括號與全形逗號', () {
    expect(parseCoordinateInput('35.7148, 139.7967'), (
      latitude: '35.7148',
      longitude: '139.7967',
    ));
    expect(parseCoordinateInput(' (35.7148，139.7967) '), (
      latitude: '35.7148',
      longitude: '139.7967',
    ));
  });

  test('分享的整段文字：取網址裡的座標', () {
    expect(
      parseCoordinateInput(
        '淺草寺\nhttps://www.google.com/maps/place/x/@35.7,139.7,17z',
      ),
      (latitude: '35.7', longitude: '139.7'),
    );
  });

  test('認不出的輸入回傳 null', () {
    for (final input in [
      '91, 10',
      '10, 181',
      'https://maps.app.goo.gl/abc',
      '',
    ]) {
      expect(parseCoordinateInput(input), isNull, reason: input);
    }
  });

  test('從網址取 place id', () {
    expect(
      placeIdFromUrl(
        'https://www.google.com/maps/search/?api=1&query=a&query_place_id=ChIJ_x-1',
      ),
      'ChIJ_x-1',
    );
    expect(placeIdFromUrl('https://maps.app.goo.gl/abc'), isNull);
  });
}

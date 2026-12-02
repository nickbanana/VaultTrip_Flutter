import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/services/place_input.dart';
import 'package:vault_trip/services/share/maps_share.dart';

const _pin =
    'https://www.google.com/maps/search/35.775895,+140.317670?entry=tts';

SharedPlace _parse(String url) => parseSharedPlace(Uri.parse(url));

String _place(String name, [String data = '!8m2!3d35.1!4d139.2']) =>
    'https://www.google.com/maps/place/$name/@1.0,2.0,17z/data=$data';

void main() {
  test('店家：名稱取自路徑、座標取 !3d!4d 而不是 @', () {
    expect(
      _parse(
        'https://www.google.com/maps/place/%E3%82%89%E3%81%82%E3%82%81%E3%82%93clover/@35.7767428,140.3156547,17.21z/data=!4m10!3m9!1s0x60228b132304275d:0x9837954b442592b1!8m2!3d35.7782824!4d140.3203081!16s%2Fg%2F11b6jgs1p9?entry=tts',
      ),
      (name: 'らあめんclover', latitude: '35.7782824', longitude: '140.3203081'),
    );
  });

  test('圖釘：沒有名稱', () {
    expect(_parse(_pin), (
      name: null,
      latitude: '35.775895',
      longitude: '140.317670',
    ));
  });

  test('?q= 格式：逗號前當名稱；q 是座標時取座標', () {
    expect(
      _parse(
        'https://www.google.com/maps?q=%E6%B7%BA%E8%8D%89%E5%AF%BA,+Tokyo&ftid=0x1',
      ),
      (name: '淺草寺', latitude: null, longitude: null),
    );
    expect(_parse('https://www.google.com/maps?q=35.1,139.2'), (
      name: null,
      latitude: '35.1',
      longitude: '139.2',
    ));
  });

  test('名稱的 + 轉空白', () {
    expect(_parse(_place('Hotel+Welco+Narita')).name, 'Hotel Welco Narita');
  });

  test('只有 @ 沒有地點座標：座標為 null', () {
    final place = _parse(_place('a', 'x'));
    expect(place.latitude, isNull);
    expect(place.longitude, isNull);
  });

  test('座標超出範圍：null', () {
    expect(_parse(_place('a', '!3d95.0!4d139.2')).latitude, isNull);
  });

  test('無效的 % 編碼不當掉', () {
    expect(() => _parse(_place('abc%E3')), returnsNormally);
  });

  test('名稱去掉換行與前導 #', () {
    expect(_parse(_place('%23%23+a%0Ab')).name, 'a b');
  });

  test('findMapsUrl：只接受 Google 地圖網址', () {
    expect(
      findMapsUrl('店名\nhttps://maps.app.goo.gl/x').toString(),
      'https://maps.app.goo.gl/x',
    );
    for (final text in [
      'https://example.com',
      'http://maps.app.goo.gl/x',
      'https://google.com.evil.example/maps',
      'https://www.google.com/search?q=a',
      '沒有網址',
    ]) {
      expect(findMapsUrl(text), isNull, reason: text);
    }
  });

  test('手動新增的座標框認得圖釘網址', () {
    expect(parseCoordinateInput(_pin), (
      latitude: '35.775895',
      longitude: '140.31767',
    ));
  });
}

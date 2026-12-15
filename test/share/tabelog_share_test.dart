import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/services/share/tabelog_share.dart';

const _url = 'https://tabelog.com/tw/shizuoka/A2205/A220503/22000227/';

void main() {
  test('店名在第一行、網址在第二行', () {
    expect(parseTabelogShare('網元料理 德造丸 本店\n$_url'), (
      name: '網元料理 德造丸 本店',
      url: Uri.parse(_url),
    ));
  });

  test('沒有店名：name 為 null', () {
    expect(parseTabelogShare(_url)?.name, isNull);
  });

  test('名稱去掉換行與前導 #', () {
    expect(parseTabelogShare('## a\nb\n$_url')?.name, 'a b');
  });

  test('只接受 https 的 Tabelog 網址', () {
    for (final text in [
      'https://example.com',
      'http://tabelog.com/x',
      'https://tabelog.com.evil.example/x',
      '沒有網址',
    ]) {
      expect(parseTabelogShare(text), isNull, reason: text);
    }
  });

  test('座標取自 JSON-LD 的 GeoCoordinates', () {
    expect(
      parseTabelogCoordinates(
        '{"geo":{"@type":"GeoCoordinates","latitude":34.77077733825868,'
        '"longitude":139.04355717453296},"priceRange":"x"}',
      ),
      (latitude: '34.77077733825868', longitude: '139.04355717453296'),
    );
  });

  test('座標：沒有或超出範圍回傳 null', () {
    expect(parseTabelogCoordinates('<html></html>'), isNull);
    expect(
      parseTabelogCoordinates(
        '"GeoCoordinates","latitude":95.0,"longitude":139.0',
      ),
      isNull,
    );
  });

  group('tabelogAppUri', () {
    final expected = Uri.parse('tabelog-tourists://rstdtl/22000227/top/');

    test('s.、www.、無子網域與有無語系路徑都能解析', () {
      for (final url in [
        'https://s.tabelog.com/tw/shizuoka/A2205/A220503/22000227/',
        'https://tabelog.com/tw/shizuoka/A2205/A220503/22000227/',
        'https://www.tabelog.com/shizuoka/A2205/A220503/22000227',
        'https://tabelog.com/shizuoka/A2205/A220503/22000227/dtlrvwlst/',
      ]) {
        expect(tabelogAppUri(Uri.parse(url)), expected, reason: url);
      }
    });

    test('非 Tabelog、非 https、沒有 ID 回傳 null', () {
      expect(tabelogAppUri(Uri.parse('https://example.com/22000227/')), isNull);
      expect(
        tabelogAppUri(Uri.parse('http://tabelog.com/a/22000227/')),
        isNull,
      );
      expect(tabelogAppUri(Uri.parse('https://tabelog.com/tw/')), isNull);
    });
  });
}

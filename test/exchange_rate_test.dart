import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/services/currency/exchange_rate.dart';

void main() {
  group('currencyCodeOf', () {
    test('常見的中文單位對應到代碼；三個英文字母直接用；認不得回傳 null', () {
      expect(currencyCodeOf('円'), 'JPY');
      expect(currencyCodeOf('台幣'), 'TWD');
      expect(currencyCodeOf(' 美金 '), 'USD');
      expect(currencyCodeOf('krw'), 'KRW');
      expect(currencyCodeOf('蚊'), isNull);
    });
  });

  group('parseExchangeRate', () {
    test('單一匯率格式', () {
      final r = parseExchangeRate(
        '{"date":"2027-03-01","base":"JPY","quote":"TWD","rate":0.2134}',
        'JPY',
        'TWD',
      )!;
      expect(r.rate, 0.2134);
      expect(r.date, '2027-03-01');
      expect((r.from, r.to), ('JPY', 'TWD'));
    });

    test('舊的 rates 格式', () {
      final r = parseExchangeRate(
        '{"base":"JPY","date":"2027-03-01","rates":{"TWD":0.21}}',
        'JPY',
        'TWD',
      )!;
      expect(r.rate, 0.21);
    });

    test('看不懂、不是正數、不是 JSON：null', () {
      expect(parseExchangeRate('{"rate":0}', 'JPY', 'TWD'), isNull);
      expect(parseExchangeRate('{"rate":"x"}', 'JPY', 'TWD'), isNull);
      expect(parseExchangeRate('{"rates":{"USD":1}}', 'JPY', 'TWD'), isNull);
      expect(parseExchangeRate('<html>', 'JPY', 'TWD'), isNull);
    });
  });
}

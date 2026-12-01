import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/utils/number_format.dart';

void main() {
  test('整數加千分位', () {
    expect(formatThousands('0'), '0');
    expect(formatThousands('999'), '999');
    expect(formatThousands('1000'), '1,000');
    expect(formatThousands('12000'), '12,000');
    expect(formatThousands('1234567'), '1,234,567');
  });

  test('負數與小數只改整數部分', () {
    expect(formatThousands('-1234.5'), '-1,234.5');
    expect(formatThousands('1234.5678'), '1,234.5678');
  });

  test('不是純數字就原樣回傳', () {
    expect(formatThousands(''), '');
    expect(formatThousands('約 3000'), '約 3000');
    expect(formatThousands('1,000'), '1,000');
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/widgets/markdown/open_wikilink.dart';

void main() {
  test('景點連結的 subpath 取出景點名稱', () {
    expect(placeFocusName('#淺草寺'), '淺草寺');
    expect(placeFocusName('#🗺️ 周邊地點#淺草寺'), '淺草寺');
    expect(placeFocusName(''), isNull);
    expect(placeFocusName('#'), isNull);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/services/ai/ai_segment.dart';

void main() {
  test('版本碼是 FNV-1a 32 位元', () {
    expect(aiVersion(''), '811c9dc5');
    expect(aiVersion('foobar'), 'bf9cf968');
  });

  test('版本碼不受換行字元影響', () {
    expect(aiVersion('- 甲\r\n- 乙'), aiVersion('- 甲\n- 乙'));
    expect(aiVersion('- 甲\n- 乙'), isNot(aiVersion('- 甲\n- 丙')));
  });

  test('段落名稱', () {
    expect(dayTarget(DateTime(2027, 2, 5)), 'day/2027-02-05');
    expect(
      sectionTarget('旅途/行程-東京.md', '🛍️ 購物/代購事項'),
      'section/旅途/行程-東京#🛍️ 購物/代購事項',
    );
    expect(placeTarget('景點-東京.md', '淺草寺'), 'place/景點-東京#淺草寺');
    expect(wishTarget('谷根千散步'), 'wish/谷根千散步');
  });

  test('包裝：版本用原文算，內容用顯示的文字，換行統一', () {
    const raw = '### 標題\r\n- 訂房代碼：A1';
    expect(
      wrapSegment(
        target: 'day/2027-02-20',
        raw: raw,
        shown: '### 標題\r\n- 訂房代碼：〔已隱藏1〕',
      ),
      '@@蕉遊 day/2027-02-20 v=${aiVersion(raw)}\n'
      '### 標題\n- 訂房代碼：〔已隱藏1〕\n'
      '@@蕉遊 end',
    );
  });

  test('參考內容標明不能修改', () {
    expect(wrapReference('景點', '- 淺草寺'), '@@參考 景點（不能修改）\n- 淺草寺\n@@參考 end');
  });
}

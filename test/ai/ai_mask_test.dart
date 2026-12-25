import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/services/ai/ai_mask.dart';

AiMasked _mask(String raw, {bool codes = true, bool clients = true}) =>
    maskFields(raw, hideBookingCodes: codes, hideClients: clients);

void main() {
  test('訂房代碼與委託人依序編號，其他文字不變', () {
    const raw =
        '- 示範飯店\n'
        '  - 訂房代碼：DEMO-12345\n'
        '  - Confirmation: X9\n'
        '- [ ] 退熱貼\n'
        '\t* 委託：小明\n'
        '  - 委託人： 媽媽\n'
        '  - 數量：2';
    final masked = _mask(raw);
    expect(
      masked.text,
      '- 示範飯店\n'
      '  - 訂房代碼：〔已隱藏1〕\n'
      '  - Confirmation: 〔已隱藏2〕\n'
      '- [ ] 退熱貼\n'
      '\t* 委託：〔已隱藏3〕\n'
      '  - 委託人： 〔已隱藏4〕\n'
      '  - 數量：2',
    );
    expect(masked.bookingCodes, 2);
    expect(masked.clients, 2);
  });

  test('沒有項目符號也換', () {
    expect(_mask('預約代碼：ABC').text, '預約代碼：〔已隱藏1〕');
  });

  test('空值與一般文字不換', () {
    const raw = '- 訂房代碼：\n- 交通委託辦理\n- 記得帶訂房代碼\n- 委託\n- 說明：委託：小明';
    final masked = _mask(raw);
    expect(masked.text, raw);
    expect(masked.bookingCodes + masked.clients, 0);
  });

  test('寫在備註或句子裡的代碼也隱藏到行尾', () {
    final masked = _mask('- 備註：預約代碼：ABC 123\n- 櫃檯報訂房代碼: A1');
    expect(masked.text, '- 備註：預約代碼：〔已隱藏1〕\n- 櫃檯報訂房代碼: 〔已隱藏2〕');
    expect(masked.bookingCodes, 2);
  });

  test('CRLF 保留', () {
    expect(_mask('- 委託：小明\r\n- 甲\r\n').text, '- 委託：〔已隱藏1〕\r\n- 甲\r\n');
  });

  test('關掉就不換，但照樣回報數量', () {
    const raw = '- 訂房代碼：A1\n- 委託：小明';
    final none = _mask(raw, codes: false, clients: false);
    expect(none.text, raw);
    expect((none.bookingCodes, none.clients), (1, 1));
    // 編號只算有隱藏的
    expect(_mask(raw, codes: false).text, '- 訂房代碼：A1\n- 委託：〔已隱藏1〕');
  });
}

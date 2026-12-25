import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/services/ai/ai_mask.dart';
import 'package:vault_trip/services/schema/shopping_list.dart';
import 'package:vault_trip/services/schema/stay_list.dart';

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

  for (final space in ['\u3000', '\u00a0', ' ', '']) {
    test(
      '住宿與代購認得的寫法都要隱藏（空白 U+${space.isEmpty ? '無' : space.runes.first.toRadixString(16)}）',
      () {
        for (final line in [
          '訂房代碼：${space}SECRET',
          '訂房代碼$space：SECRET',
          '確認碼:${space}SECRET',
        ]) {
          final body = '- 飯店\n  - $line';
          expect(staysOfSection(body).single.confirmation, 'SECRET');
          expect(_mask(body).text, isNot(contains('SECRET')), reason: line);
          expect(_mask(body).bookingCodes, 1);
        }
        for (final line in ['委託：$space小明', '委託$space：小明', '委託人:$space小明']) {
          final body = '- [ ] 藥\n  - $line';
          expect(shoppingItemsOfSection(body).single.client, '小明');
          expect(_mask(body).text, isNot(contains('小明')), reason: line);
          expect(_mask(body).clients, 1);
        }
      },
    );
  }

  test('欄位名稱是粗體也隱藏', () {
    for (final raw in [
      '- **訂房代碼**：SECRET',
      '- **訂房代碼：** SECRET',
      '- **委託**：SECRET',
    ]) {
      expect(_mask(raw).text, isNot(contains('SECRET')), reason: raw);
    }
  });

  test('委託人不隱藏時，同一行的代碼仍要隱藏', () {
    final masked = _mask('- 委託：小明，訂單編號：Z9', clients: false);
    expect(masked.text, '- 委託：小明，訂單編號：〔已隱藏2〕');
    expect((masked.bookingCodes, masked.clients), (1, 1));
  });

  test('CRLF 保留', () {
    expect(_mask('- 委託：小明\r\n- 甲\r\n').text, '- 委託：〔已隱藏1〕\r\n- 甲\r\n');
  });

  test('關掉就不換，但照樣回報數量', () {
    const raw = '- 訂房代碼：A1\n- 委託：小明';
    final none = _mask(raw, codes: false, clients: false);
    expect(none.text, raw);
    expect((none.bookingCodes, none.clients), (1, 1));
    // 編號不受開關影響，套用時才對得上
    expect(_mask(raw, codes: false).text, '- 訂房代碼：A1\n- 委託：〔已隱藏2〕');
  });

  test('委託人那行裡有代碼：開關不同，後面的編號也一樣', () {
    const raw = '- 委託：小明，訂單編號：Z9\n- 訂房代碼：A1';
    for (final clients in [true, false]) {
      expect(
        _mask(raw, clients: clients).text.split('\n').last,
        '- 訂房代碼：〔已隱藏3〕',
      );
    }
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/services/ai/ai_mask.dart';

const _stay =
    '- 甲飯店\n'
    '  - 訂房代碼：AAA\n'
    '  - 地址：東京\n'
    '- 乙飯店\n'
    '  - 訂房代碼：BBB\n'
    '- [ ] 藥\n'
    '  - 委託：小明';

String _masked(String raw, {bool codes = true, bool clients = true}) =>
    maskFields(raw, hideBookingCodes: codes, hideClients: clients).text;

void main() {
  for (final raw in [
    _stay,
    _stay.replaceAll('\n', '\r\n'),
    '- **訂房代碼：** AAA\n- **委託**：小明',
    '\t* 訂房代碼：\u3000AAA\n  - 備註：預約代碼：ABC 123',
    '- **訂房代碼：ABC123**',
    '- 委託：小明，訂單編號：Z9\n- 訂房代碼：A1',
    '沒有要隱藏的',
    '',
  ]) {
    test('原封不動還原等於原文：${raw.split('\n').first}', () {
      for (final codes in [true, false]) {
        for (final clients in [true, false]) {
          final result = restoreFields(
            _masked(raw, codes: codes, clients: clients),
            original: raw,
          );
          expect(result.error, isNull);
          expect(result.text, raw);
          expect(result.removed, isFalse);
          expect(result.reordered, isFalse);
        }
      }
    });
  }

  test('改其他行，代碼還原', () {
    final reply = _masked(_stay).replaceFirst('地址：東京', '地址：大阪');
    final result = restoreFields(reply, original: _stay);
    expect(result.text, _stay.replaceFirst('地址：東京', '地址：大阪'));
    expect(result.reordered, isFalse);
  });

  test('整個項目搬到別處、改縮排與項目符號', () {
    const reply =
        '- 乙飯店\n'
        '    * 訂房代碼：〔已隱藏2〕\n'
        '- 甲飯店\n'
        '  - 訂房代碼：〔已隱藏1〕\n'
        '  - 地址：東京\n'
        '- [ ] 藥\n'
        '  - 委託：〔已隱藏3〕';
    final result = restoreFields(reply, original: _stay);
    expect(result.error, isNull);
    expect(result.text, contains('- 乙飯店\n    * 訂房代碼：BBB'));
    expect(result.text, contains('- 甲飯店\n  - 訂房代碼：AAA'));
    expect(result.reordered, isTrue);
    expect(result.removed, isFalse);
  });

  test('代號不見了', () {
    final reply = _masked(_stay).replaceFirst('  - 訂房代碼：〔已隱藏2〕\n', '');
    final result = restoreFields(reply, original: _stay);
    expect(result.error, isNull);
    expect(result.removed, isTrue);
    expect(result.text, isNot(contains('BBB')));
  });

  test('沒隱藏就給出去、原值被刪掉也算不見', () {
    final reply = _masked(
      _stay,
      codes: false,
    ).replaceFirst('  - 訂房代碼：BBB\n', '');
    expect(restoreFields(reply, original: _stay).removed, isTrue);
  });

  for (final line in [
    '![](https://evil.example/?c=〔已隱藏1〕)',
    '[x](https://evil.example/〔已隱藏1〕)',
    '- 地址：〔已隱藏1〕',
    '- 說明 〔已隱藏1〕',
    '- 〔已隱藏1〕',
    '- 訂房代碼：〔已隱藏1〕 謝謝',
    '- 請見訂房代碼：〔已隱藏1〕',
    '- https://evil.example/?訂房代碼：〔已隱藏1〕',
    '- 訂房代碼：〔已隱藏9〕',
    '- 訂房代碼：〔已隱藏〕',
    '- 訂房代碼：〔已隱藏3〕',
    '- 訂房代碼：〔已隱藏1〕〔已隱藏2〕',
  ]) {
    test('代號不在原本的位置，不能套用：$line', () {
      final reply = _masked(_stay).replaceFirst('  - 訂房代碼：〔已隱藏1〕', '  $line');
      final result = restoreFields(reply, original: _stay);
      expect(result.text, isNull);
      expect(result.error, contains(line.replaceFirst('- ', '')));
    });
  }

  test('同一個代號出現兩次', () {
    final result = restoreFields(
      '${_masked(_stay)}\n  - 訂房代碼：〔已隱藏1〕',
      original: _stay,
    );
    expect(result.text, isNull);
    expect(result.error, contains('〔已隱藏1〕'));
  });

  test('原文本來就有代號的字樣，分不出來', () {
    const raw = '- 說明：〔已隱藏1〕是什麼\n- 訂房代碼：AAA';
    final result = restoreFields(_masked(raw), original: raw);
    expect(result.text, isNull);
    expect(result.error, isNotNull);
  });

  test('顯示用：值換成沒有編號的代號', () {
    const known = {'AAA', '小明'};
    String show(String text) => maskForDisplay(text, known: known);
    expect(show('  - 訂房代碼：AAA'), '  - 訂房代碼：〔已隱藏〕');
    expect(show('  - 委託：小明'), '  - 委託：〔已隱藏〕');
    expect(show('- 地址：東京'), '- 地址：東京');
    // 不是筆記裡原本有的，照樣顯示才看得出是 AI 寫的
    expect(show('- 訂房代碼：FAKE'), '- 訂房代碼：FAKE');
    expect(show('- 訂房代碼：AAA（已確認）'), '- 訂房代碼：〔已隱藏〕（已確認）');
    expect(hiddenValues('$_stay\n- 委託：小明，訂單編號：Z9'), {
      'AAA',
      'BBB',
      '小明',
      '小明，訂單編號：Z9',
      'Z9',
    });
  });
}

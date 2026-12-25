import '../schema/stay_list.dart' show confirmationKeys;

/// 隱藏欄位後的文字；兩個數量是找到幾處，不管有沒有隱藏
typedef AiMasked = ({String text, int bookingCodes, int clients});

/// 代購項目的委託人欄位（與 `shopping_list.dart` 的寫法一致）
const List<String> _clientKeys = ['委託', '委託人'];

/// 訂房代碼：寫在一行的哪裡都算，值到行尾（寧可多藏，不要外流）
final String _code =
    '(?:${confirmationKeys.map(RegExp.escape).join('|')})[ \\t]*[:：]';

/// 委託人：只認整行是欄位的
final String _client =
    '^[ \\t]*(?:[-*+][ \\t]+)?(?:${_clientKeys.join('|')})[ \\t]*[:：]';

/// 捕獲組：1 訂房代碼的欄位、2 委託人的欄位、3 值前的空白、4 值（不含行尾空白與 CR）
final RegExp _hidden = RegExp(
  '(?:($_code)|($_client))([ \\t]*)(\\S(?:[^\\r\\n]*\\S)?)',
  multiLine: true,
  caseSensitive: false,
);

/// 隱藏的值換成的代號，寫回時用它換回原值
String aiHiddenToken(int number) => '〔已隱藏$number〕';

/// 把訂房代碼與委託人欄位的值換成 `〔已隱藏N〕`（N 從 1 起），其他字元不變。
/// 沒寫欄位名稱的代碼認不出來。
AiMasked maskFields(
  String raw, {
  required bool hideBookingCodes,
  required bool hideClients,
}) {
  var codes = 0, clients = 0, hidden = 0;
  final text = raw.replaceAllMapped(_hidden, (m) {
    final code = m.group(1);
    code != null ? codes++ : clients++;
    if (!(code != null ? hideBookingCodes : hideClients)) return m.group(0)!;
    return '${code ?? m.group(2)}${m.group(3)}${aiHiddenToken(++hidden)}';
  });
  return (text: text, bookingCodes: codes, clients: clients);
}

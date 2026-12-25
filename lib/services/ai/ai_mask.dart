import '../schema/stay_list.dart' show confirmationKeys;

/// 隱藏欄位後的文字；兩個數量是找到幾處，不管有沒有隱藏
typedef AiMasked = ({String text, int bookingCodes, int clients});

/// 代購項目的委託人欄位（與 `shopping_list.dart` 的寫法一致）
const List<String> _clientKeys = ['委託', '委託人'];

/// 欄位名稱與冒號兩旁可以有的字元：任何空白（含全形與不換行空白，解析器也認得）
/// 與粗體、斜體符號
const String _gap = r'(?:[^\S\r\n]|[*_])*';

/// 不含行尾空白與 CR 的值
const String _value = r'\S(?:[^\r\n]*\S)?';

/// 訂房代碼：寫在一行的哪裡都算，值到行尾（寧可多藏，不要外流）
final RegExp _code = RegExp(
  '((?:${confirmationKeys.map(RegExp.escape).join('|')})$_gap[:：]$_gap)$_value',
  caseSensitive: false,
);

/// 委託人：只認整行是欄位的
final RegExp _client = RegExp(
  '^([^\\S\\r\\n]*(?:(?:[-*+]|\\d+[.)])[^\\S\\r\\n]+)?'
  '$_gap(?:${_clientKeys.join('|')})$_gap[:：]$_gap)$_value',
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
  final lines = raw.split('\n');
  for (var i = 0; i < lines.length; i++) {
    final client = _client.firstMatch(lines[i]);
    if (client != null) {
      clients++;
      if (hideClients) {
        lines[i] = lines[i].replaceRange(
          client.group(1)!.length,
          client.end,
          aiHiddenToken(++hidden),
        );
        continue;
      }
    }
    lines[i] = lines[i].replaceFirstMapped(_code, (m) {
      codes++;
      return hideBookingCodes
          ? '${m.group(1)}${aiHiddenToken(++hidden)}'
          : m.group(0)!;
    });
  }
  return (text: lines.join('\n'), bookingCodes: codes, clients: clients);
}

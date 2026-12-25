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

/// 原文裡一處可以隱藏的欄位
class _Field {
  /// 從 1 起。每一處都佔一個編號，不管這次有沒有隱藏，還原時才對得上
  final int number;
  final int line;

  /// 值在那一行裡的位移
  final int start, end;
  final bool isClient;
  const _Field(this.number, this.line, this.start, this.end, this.isClient);
}

/// 依出現順序找出所有欄位。委託人那行裡還有代碼時，兩個都算（代碼在後）。
List<_Field> _fieldsOf(List<String> lines) {
  final fields = <_Field>[];
  for (var i = 0; i < lines.length; i++) {
    for (final (match, isClient) in [
      (_client.firstMatch(lines[i]), true),
      (_code.firstMatch(lines[i]), false),
    ]) {
      if (match == null) continue;
      fields.add(
        _Field(
          fields.length + 1,
          i,
          match.start + match.group(1)!.length,
          match.end,
          isClient,
        ),
      );
    }
  }
  return fields;
}

/// 把訂房代碼與委託人欄位的值換成 `〔已隱藏N〕`，其他字元不變。
/// 沒寫欄位名稱的代碼認不出來。
AiMasked maskFields(
  String raw, {
  required bool hideBookingCodes,
  required bool hideClients,
}) {
  final lines = raw.split('\n');
  final fields = _fieldsOf(lines);
  final replaced = <int>{};
  for (final f in fields) {
    if (!(f.isClient ? hideClients : hideBookingCodes)) continue;
    // 委託人已經藏到行尾，同一行的代碼跟著不見了
    if (!replaced.add(f.line)) continue;
    lines[f.line] = lines[f.line].replaceRange(
      f.start,
      f.end,
      aiHiddenToken(f.number),
    );
  }
  final clients = fields.where((f) => f.isClient).length;
  return (
    text: lines.join('\n'),
    bookingCodes: fields.length - clients,
    clients: clients,
  );
}

/// 給差異畫面用：值換成沒有編號的代號
String maskForDisplay(String text) => maskFields(
  text,
  hideBookingCodes: true,
  hideClients: true,
).text.replaceAll(_token, '〔已隱藏〕');

/// 還原後的內容。不能套用時 [text] 為 null，[error] 是原因。
/// [removed]：有隱藏欄位的那一行不見了或被改掉；[reordered]：代號的先後和原本不同。
typedef AiRestored = ({
  String? text,
  String? error,
  bool removed,
  bool reordered,
});

final RegExp _token = RegExp(r'〔已隱藏(\d*)〕');
const String _tokenStart = '〔已隱藏';

/// 縮排與項目符號；搬動項目時可以改
final RegExp _lead = RegExp(r'^\s*(?:(?:[-*+]|\d+[.)])\s+)?');

String _withoutLead(String text) => text.replaceFirst(_lead, '');

/// 把 [reply] 裡的代號換回 [original] 的原值。
///
/// 代號只能待在原本那種位置：前面的整段文字（不含縮排與項目符號）和原本那一行
/// 一字不差，後面到行尾沒有別的字。否則 AI 可以把代碼搬進網址帶出去
/// （見設計文件「代號還原的限制」）。有任何一個不符合就整段不還原。
AiRestored restoreFields(String reply, {required String original}) {
  AiRestored fail(String error) =>
      (text: null, error: error, removed: false, reordered: false);

  if (original.contains(_tokenStart)) {
    return fail('筆記裡本來就有「$_tokenStart」的字樣，分不出哪些是代號');
  }
  final source = original.split('\n');
  final fields = {for (final f in _fieldsOf(source)) f.number: f};

  final lines = reply.split('\n');
  final order = <int>[];
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    if (!line.contains(_tokenStart)) continue;
    final match = _token.firstMatch(line);
    final number = int.tryParse(match?.group(1) ?? '');
    final field = fields[number];
    if (match == null || field == null) {
      return fail('有不是蕉遊給的代號：${line.trim()}');
    }
    final from = source[field.line];
    if (line.substring(match.end).trim().isNotEmpty ||
        _withoutLead(line.substring(0, match.start)) !=
            _withoutLead(from.substring(0, field.start))) {
      return fail('隱藏的資料被放到別的地方：${line.trim()}');
    }
    if (order.contains(number)) {
      return fail('${match.group(0)} 出現了兩次');
    }
    order.add(number!);
    lines[i] = line.replaceRange(
      match.start,
      match.end,
      from.substring(field.start, field.end),
    );
  }

  final left = [for (final line in lines) _withoutLead(line).trimRight()];
  var removed = false;
  for (final index in {for (final f in fields.values) f.line}) {
    if (!left.remove(_withoutLead(source[index]).trimRight())) removed = true;
  }
  return (
    text: lines.join('\n'),
    error: null,
    removed: removed,
    reordered: [
      for (var i = 1; i < order.length; i++) order[i] < order[i - 1],
    ].contains(true),
  );
}

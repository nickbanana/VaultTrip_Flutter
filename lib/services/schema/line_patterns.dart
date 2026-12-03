import '../../models/vault_schema.dart';

/// 解析與改寫共用的行比對規則；都套用在 trim 過的一行上

/// H2 標題；捕獲組是標題文字
final RegExp h2Pattern = RegExp(r'^##\s+(.*)');

/// 標題行與欄位行裡的 `{key}`
final RegExp placeholderPattern = RegExp(r'\{([^{}]*)\}');

/// 項目的標題行；捕獲組依序對應 `item.headerKeys`
RegExp itemHeaderPattern(ItemSchema item) =>
    _lineRegex(item.header.split(placeholderPattern));

/// 一個欄位行；捕獲組依序對應 `field.keys`
RegExp fieldLinePattern(FieldSchema field) {
  if (field.type == FieldType.checkbox) {
    // `- [x] 標籤`：方框內的字元是資料（x 或空白）
    return _lineRegex(['- [', '] ${field.label}']);
  }
  // `- 標籤：值`；座標是 `- 標籤：緯度, 經度`
  return _lineRegex([
    '- ${field.label}：',
    for (var i = 1; i < field.keys.length; i++) ', ',
    '',
  ]);
}

/// 靜態文字片段以 `(.*)` 連接，且必須從行首開始符合
RegExp _lineRegex(List<String> staticParts) {
  final buffer = StringBuffer('^');
  for (var i = 0; i < staticParts.length; i++) {
    buffer.write(RegExp.escape(staticParts[i]));
    if (i < staticParts.length - 1) buffer.write('(.*)');
  }
  return RegExp(buffer.toString(), multiLine: true);
}

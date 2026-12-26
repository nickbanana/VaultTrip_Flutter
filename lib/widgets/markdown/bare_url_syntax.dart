import 'package:markdown/markdown.dart' as m;

/// 直接寫在文字裡的網址。補套件內建的兩個不足：
/// - 只認空白等少數符號後面的網址，`網址：https://…`（全形冒號，app 自己也這樣寫）點不到。
/// - 網址已經有 `%E6` 這類編碼時會再編碼一次，開到錯的頁面。
class BareUrlSyntax extends m.InlineSyntax {
  /// 到空白、`<` 或全形標點為止（後面常接「，備註」）
  static const String _url =
      r'https?://[-_a-z0-9]+(?:\.[-_a-z0-9]+)+'
      r'[^\s<，。、；：！？（）「」『』【】〔〕《》]*';

  /// 半形字元只認這些後面的網址（和套件相同）；全形字元後面都可以
  static const String _before = '\n\t *_~(>';

  static final RegExp _trailing = RegExp(r'''[?!.,:;*_~'"]$''');

  BareUrlSyntax() : super(_url, caseSensitive: false);

  @override
  bool tryMatch(m.InlineParser parser, [int? startMatchPos]) {
    final at = startMatchPos ?? parser.pos;
    if (at > 0) {
      final before = parser.source.codeUnitAt(at - 1);
      if (before < 0x80 && !_before.contains(String.fromCharCode(before))) {
        return false;
      }
    }
    final match = pattern.matchAsPrefix(parser.source, at);
    if (match == null) return false;
    var url = match[0]!;
    while (_trailing.hasMatch(url) ||
        url.endsWith(')') &&
            ')'.allMatches(url).length > '('.allMatches(url).length) {
      url = url.substring(0, url.length - 1);
    }
    final uri = Uri.tryParse(url);
    if (uri == null) return false;
    parser
      ..writeText()
      ..addNode(m.Element.text('a', url)..attributes['href'] = '$uri')
      ..consume(url.length);
    return true;
  }

  /// 網址結尾的標點不算在內，用掉的長度和比對到的不同，所以全部在 [tryMatch] 處理
  @override
  bool onMatch(m.InlineParser parser, Match match) => false;
}

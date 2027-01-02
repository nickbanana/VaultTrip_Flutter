import '../images/image_links.dart';
import 'wikilink_resolver.dart';

/// 內部連結轉成 markdown 連結時使用的自訂 scheme
const wikiLinkScheme = 'obsidian-link:';

/// 將 `[[目標#標題|顯示文字]]` 轉成 `[顯示文字](obsidian-link:編碼後的目標)`。
///
/// 嵌入的圖片 `![[圖.png|300]]` 轉成 `![圖.png](obsidian-link:…)`（尺寸略過）。
/// 圍籬程式碼區塊、同一行內的 code span、其他的 `![[嵌入]]` 與 `\[[` 都保持原樣。
String preprocessWikiLinks(String markdown) {
  if (!markdown.contains('[[')) return markdown;

  _Fence? fence;
  return markdown
      .split('\n')
      .map((line) {
        final openFence = fence;
        if (openFence != null) {
          if (openFence.staysOpenOn(line)) {
            if (openFence.isClosedBy(line)) fence = null;
            return line;
          }
          fence = null;
        }
        fence = _Fence.tryOpen(line);
        return fence != null ? line : _convertLine(line);
      })
      .join('\n');
}

/// 產生連結的 href
String encodeWikiLinkHref(WikiLinkTarget target) {
  // encodeComponent 不處理的字元中，有些在 markdown 連結裡有特殊意義
  final encoded = Uri.encodeComponent(target.link).replaceAllMapped(
    RegExp(r"[()*~!'_]"),
    (m) => '%${m[0]!.codeUnitAt(0).toRadixString(16).toUpperCase()}',
  );
  return '$wikiLinkScheme$encoded';
}

/// 還原 [encodeWikiLinkHref] 的結果；不是內部連結時回傳 null
WikiLinkTarget? decodeWikiLinkHref(String href) {
  if (!href.startsWith(wikiLinkScheme)) return null;
  final link = Uri.decodeComponent(href.substring(wikiLinkScheme.length));
  final hash = link.indexOf('#');
  return hash == -1
      ? WikiLinkTarget(path: link)
      : WikiLinkTarget(
          path: link.substring(0, hash),
          subpath: link.substring(hash),
        );
}

// 依序嘗試：跳脫字元、code span、嵌入、內部連結。前三者原樣保留。
final _token = RegExp(
  r'(?<escape>\\[\\`\[!])'
  r'|(?<code>(?<!`)(?<ticks>`+)(?!`).*?(?<!`)\k<ticks>(?!`))'
  r'|(?<embed>!\[\[.*?\]\])'
  r'|\[\[(?<link>(?:(?!\[\[|\]\]).)+)\]\]',
);

String _convertLine(String line) => line.replaceAllMapped(_token, (match) {
  match as RegExpMatch;
  final embed = match.namedGroup('embed');
  if (embed != null) {
    final target = parseLinktext(embed.substring(3, embed.length - 2));
    if (!isImagePath(target.path)) return embed;
    final name = target.path.substring(target.path.lastIndexOf('/') + 1);
    return '![${_escape(name)}](${encodeWikiLinkHref(target)})';
  }
  final raw = match.namedGroup('link');
  if (raw == null) return match[0]!;

  final target = parseLinktext(raw);
  if (target.link.isEmpty) return match[0]!;
  return '[${_escape(target.displayText)}](${encodeWikiLinkHref(target)})';
});

String _escape(String text) => text.replaceAllMapped(
  RegExp(r'[\\`*_\[\]<>~|!&]'),
  (match) => '\\${match[0]}',
);

/// 開啟中的圍籬程式碼區塊
class _Fence {
  final String marker;
  final bool inBlockquote;

  _Fence(this.marker, {required this.inBlockquote});

  // 圍籬可出現在引用或清單項目中
  static final _open = RegExp(
    r'^\s*(?:(?:>|[-*+]|\d+[.)])\s*)*?(`{3,}|~{3,})([^\n]*)$',
  );
  static final _close = RegExp(r'^[\s>]*(`{3,}|~{3,})\s*$');
  static final _blockquote = RegExp(r'^\s*>');

  static _Fence? tryOpen(String line) {
    final match = _open.firstMatch(line);
    if (match == null) return null;
    final marker = match[1]!;
    // ``` 的 info string 不能有反引號，否則是 code span
    if (marker.startsWith('`') && match[2]!.contains('`')) return null;
    return _Fence(marker, inBlockquote: _blockquote.hasMatch(line));
  }

  /// 引用內的圍籬在引用結束時也跟著結束
  bool staysOpenOn(String line) => !inBlockquote || _blockquote.hasMatch(line);

  bool isClosedBy(String line) {
    final closing = _close.firstMatch(line)?[1];
    return closing != null &&
        closing[0] == marker[0] &&
        closing.length >= marker.length;
  }
}

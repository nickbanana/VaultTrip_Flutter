import '../../providers/wikilink_index_provider.dart';
import '../wikilink/wikilink_resolver.dart';

/// 在連結的標題或顯示文字裡有特殊意義的字元
final RegExp _linkSpecialChars = RegExp(r'[#|^:\[\]\\]');
final RegExp _whitespace = RegExp(r'\s+');

String _linkText(String name) =>
    name.replaceAll(_linkSpecialChars, ' ').replaceAll(_whitespace, ' ').trim();

/// 把 [content]（在 [sourcePath]）裡指到 [listPath] 的景點 [oldName] 的連結改成 [newName]。
///
/// 只換標題那一段；顯示文字和舊名稱一樣時也跟著換，自己取的顯示文字保留。
/// 檔案的寫法、表格裡的 `\|` 與其他文字都不動。
({String content, int count}) rewritePlaceLinks(
  String content, {
  required String sourcePath,
  required VaultLinkIndex index,
  required String listPath,
  required String oldName,
  required String newName,
}) {
  final heading = _linkText(newName);
  var count = 0;
  final updated = content.replaceAllMapped(wikilinkPattern, (m) {
    final raw = m.group(1)!;
    final target = parseLinktext(raw);
    final parts = target.subpath.split('#').where((s) => s.isNotEmpty).toList();
    if (parts.isEmpty || parts.last.startsWith('^')) return m.group(0)!;
    // `#景點`，或帶上層標題的 `#區塊#景點`
    if (!headingMatches(oldName, parts.last)) return m.group(0)!;
    if (index.resolve(target.path, sourcePath: sourcePath) != listPath) {
      return m.group(0)!;
    }
    count++;
    final path = raw.substring(0, raw.indexOf('#'));
    final subpath = [
      ...parts.take(parts.length - 1),
      heading,
    ].map((s) => '#$s').join();
    final pipe = raw.indexOf('|');
    if (pipe < 0) return '[[$path$subpath]]';
    final separator = raw[pipe - 1] == r'\' ? r'\|' : '|';
    final alias = target.alias;
    final shown = alias != null && _linkText(alias) == _linkText(oldName)
        ? heading
        : raw.substring(pipe + 1);
    return '[[$path$subpath$separator$shown]]';
  });
  return (content: updated, count: count);
}

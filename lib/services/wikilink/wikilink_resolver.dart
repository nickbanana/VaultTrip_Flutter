/// Obsidian `[[ ]]` 內部連結的解析（純 Dart，不讀檔案內容）。
///
/// 規則比照 Obsidian 1.15.1 的 `MetadataCache.getLinkpathDest`。
/// 已知差異：Dart 沒有內建 Unicode NFC 正規化，因此不處理 NFC/NFD 差異。
library;

/// `[[…]]`；捕獲組是括號裡的文字（含 `#標題` 與 `|別名`）
final RegExp wikilinkPattern = RegExp(r'\[\[([^\[\]]+)\]\]');

/// `[[路徑#標題|顯示文字]]` 拆解後的結果
class WikiLinkTarget {
  /// 目標路徑，不含 `#` 之後的部分；`[[#標題]]` 時為空字串
  final String path;

  /// 含開頭的 `#`，例如 `#標題`、`#A#B`、`#^block`；沒有時為空字串
  final String subpath;

  /// `|` 之後的顯示文字；沒有時為 null
  final String? alias;

  const WikiLinkTarget({required this.path, this.subpath = '', this.alias});

  /// 不含 alias 的連結文字（路徑 + subpath）
  String get link => '$path$subpath';

  /// 顯示文字：有 alias 用 alias，否則為 `路徑 > 標題`
  String get displayText =>
      alias ??
      link.split('#').where((part) => part.isNotEmpty).join(' > ').trim();
}

/// 解析 `[[` 與 `]]` 之間的文字
WikiLinkTarget parseLinktext(String raw) {
  var target = raw;
  String? alias;

  final pipe = raw.indexOf('|');
  if (pipe > 0) {
    final text = raw.substring(pipe + 1).trim();
    alias = text.isEmpty ? null : text;
    // 表格內會寫成 `\|`，這個反斜線不屬於路徑
    final end = raw[pipe - 1] == r'\' ? pipe - 1 : pipe;
    target = raw.substring(0, end);
  }

  target = target.replaceAll(_nonBreakingSpace, ' ').trim();
  final hash = target.indexOf('#');
  if (hash == -1) return WikiLinkTarget(path: target, alias: alias);
  return WikiLinkTarget(
    path: target.substring(0, hash),
    subpath: target.substring(hash),
    alias: alias,
  );
}

/// 檔名 → 檔案路徑的索引。所有路徑都是 vault 相對路徑，以 `/` 分隔。
class WikiLinkIndex {
  final Map<String, List<String>> _byName = {};

  WikiLinkIndex(Iterable<String> paths) {
    for (final path in paths) {
      _byName.putIfAbsent(_basename(path).toLowerCase(), () => []).add(path);
    }
  }

  /// 將 [linkpath]（不含 `#` 與 `|`）解析成檔案路徑，找不到時回傳 null。
  ///
  /// [sourcePath] 是連結所在筆記的路徑，用於相對路徑與同名檔案的優先順序。
  String? resolve(String linkpath, {String sourcePath = ''}) {
    if (linkpath.isEmpty) return sourcePath.isEmpty ? null : sourcePath;

    var wanted = linkpath.toLowerCase();
    var name = _basename(wanted);
    var candidates = name.contains('.') ? _byName[name] : null;
    if (candidates == null) {
      wanted = '$wanted.md';
      name = _basename(wanted);
      candidates = _byName[name];
    }
    if (candidates == null) return null;

    // 只有檔名且檔名唯一
    if (name == wanted && candidates.length == 1) return candidates.single;

    var sourceDir = _dirname(sourcePath).toLowerCase();

    if (wanted.startsWith('./') || wanted.startsWith('../')) {
      if (wanted.startsWith('./../')) wanted = wanted.substring(2);
      if (wanted.startsWith('./')) {
        wanted = wanted.substring(2);
      } else {
        while (wanted.startsWith('../')) {
          wanted = wanted.substring(3);
          sourceDir = _dirname(sourceDir);
        }
      }
      if (sourceDir.isNotEmpty) sourceDir = '$sourceDir/';
      wanted = '$sourceDir$wanted';
    }

    if (wanted.startsWith('/')) wanted = wanted.substring(1);
    for (final path in candidates) {
      if (path.toLowerCase() == wanted) return path;
    }
    if (linkpath.startsWith('/')) return null;

    // 寬鬆比對：純字串的 endsWith，所以 `預定資訊/住宿` 能對到 `02_預定資訊/住宿.md`。
    // 來源資料夾底下的優先，其次路徑短的優先。
    String? best;
    var bestIsNear = false;
    for (final path in candidates) {
      final lower = path.toLowerCase();
      if (!lower.endsWith(wanted)) continue;
      final isNear = lower.startsWith(sourceDir);
      final isBetter =
          best == null ||
          (isNear && !bestIsNear) ||
          (isNear == bestIsNear && path.length < best.length);
      if (isBetter) {
        best = path;
        bestIsNear = isNear;
      }
    }
    return best;
  }
}

/// 依 `#A#B` 在 [headings]（依文件順序）中找出目標標題的位置，找不到時回傳 null。
///
/// 巢狀標題須依序出現且層級遞增。`#^block` 區塊連結不處理。
int? findHeadingIndex(
  List<({int level, String text})> headings,
  String subpath,
) {
  final parts = subpath.split('#').where((part) => part.isNotEmpty).toList();
  if (parts.isEmpty) return null;

  var matched = 0;
  var level = 0;
  for (var i = 0; i < headings.length; i++) {
    final heading = headings[i];
    if (heading.level > level && headingMatches(heading.text, parts[matched])) {
      matched++;
      level = heading.level;
      if (matched == parts.length) return i;
    }
  }
  return null;
}

/// 比對標題時忽略標點、空白數量與大小寫
bool headingMatches(String heading, String subpathPart) =>
    _normalizeHeading(heading) == _normalizeHeading(subpathPart);

final _headingPunctuation = RegExp(r'[!"#$%&()*+,.:;<=>?@^`{|}~/\[\]\\\r\n]');
final _whitespace = RegExp(r'\s+');
final _nonBreakingSpace = RegExp('[  ]');

String _normalizeHeading(String text) => text
    .replaceAll(_headingPunctuation, ' ')
    .replaceAll(_whitespace, ' ')
    .trim()
    .toLowerCase();

String _basename(String path) => path.substring(path.lastIndexOf('/') + 1);

String _dirname(String path) {
  final slash = path.lastIndexOf('/');
  return slash == -1 ? '' : path.substring(0, slash);
}

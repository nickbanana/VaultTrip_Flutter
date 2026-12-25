import 'dart:math';
import 'dart:typed_data';

enum AiDiffKind { same, removed, added }

class AiDiffLine {
  final AiDiffKind kind;
  final String text;
  const AiDiffLine(this.kind, this.text);
}

/// 兩邊不同的部分相乘超過這個格數就不找共同的行，整段當成先刪後加
const int _maxCells = 4000000;

/// [before] 到 [after] 的逐行差異。同一處的刪除列在新增前面。
List<AiDiffLine> diffLines(String before, String after) {
  final a = before.isEmpty ? const <String>[] : before.split('\n');
  final b = after.isEmpty ? const <String>[] : after.split('\n');
  var head = 0;
  while (head < min(a.length, b.length) && a[head] == b[head]) {
    head++;
  }
  var tail = 0;
  while (tail < min(a.length, b.length) - head &&
      a[a.length - 1 - tail] == b[b.length - 1 - tail]) {
    tail++;
  }
  final x = a.sublist(head, a.length - tail);
  final y = b.sublist(head, b.length - tail);
  return [
    for (final line in a.take(head)) AiDiffLine(AiDiffKind.same, line),
    ..._middle(x, y),
    for (final line in a.skip(a.length - tail))
      AiDiffLine(AiDiffKind.same, line),
  ];
}

Iterable<AiDiffLine> _middle(List<String> x, List<String> y) sync* {
  if (x.length * y.length > _maxCells) {
    yield* x.map((l) => AiDiffLine(AiDiffKind.removed, l));
    yield* y.map((l) => AiDiffLine(AiDiffKind.added, l));
    return;
  }
  // length[i][j]：x[i..] 與 y[j..] 的最長共同子序列
  final length = [for (var i = 0; i <= x.length; i++) Uint16List(y.length + 1)];
  for (var i = x.length - 1; i >= 0; i--) {
    for (var j = y.length - 1; j >= 0; j--) {
      length[i][j] = x[i] == y[j]
          ? length[i + 1][j + 1] + 1
          : max(length[i + 1][j], length[i][j + 1]);
    }
  }
  var i = 0, j = 0;
  // 先收著，遇到相同的行才輸出：刪除在前、新增在後
  final added = <AiDiffLine>[];
  while (i < x.length || j < y.length) {
    if (i < x.length && j < y.length && x[i] == y[j]) {
      yield* added;
      added.clear();
      yield AiDiffLine(AiDiffKind.same, x[i]);
      i++;
      j++;
    } else if (j == y.length ||
        (i < x.length && length[i + 1][j] >= length[i][j + 1])) {
      yield AiDiffLine(AiDiffKind.removed, x[i++]);
    } else {
      added.add(AiDiffLine(AiDiffKind.added, y[j++]));
    }
  }
  yield* added;
}

/// 直接寫出來的網址（`https://…`、`www.…`）
final RegExp _bareUrl = RegExp(
  r'(?:[a-z][a-z0-9+.-]*://|\bwww\.)[^\s<>()\[\]"，。、；）」]+',
  caseSensitive: false,
);

/// Markdown 連結與圖片的目的地，以及 `[x]: 網址` 定義
final RegExp _destination = RegExp(
  r'(?:\]\(\s*|^\s*\[[^\]]+\]:\s*)(?:<([^>\n]*)>|([^\s)]+))',
  multiLine: true,
);

final RegExp _scheme = RegExp(r'^[a-z][a-z0-9+.-]*:', caseSensitive: false);

/// 文字裡所有會連到外面的網址；內部連結與相對路徑不算
Set<String> _urlsOf(String text) => {
  for (final m in _destination.allMatches(text))
    if ((m.group(1) ?? m.group(2)!) case final url
        when url.startsWith('//') || _scheme.hasMatch(url))
      url,
  for (final m in _bareUrl.allMatches(text)) m.group(0)!,
};

/// 顯示用的實際網域。看不出網域的顯示協定（`mailto:`）或原文。
String _hostOf(String url) {
  final full = url.toLowerCase().startsWith('www.') ? 'https://$url' : url;
  final uri = Uri.tryParse(full) ?? Uri.tryParse(full.replaceAll(' ', '%20'));
  if (uri != null && uri.host.isNotEmpty) return uri.host;
  return _scheme.firstMatch(url)?.group(0) ?? url;
}

/// [after] 有、[before] 沒有的網址，依網域去重複
List<({String url, String host})> newUrls(String before, String after) {
  final known = _urlsOf(before);
  final hosts = <String>{};
  return [
    for (final url in _urlsOf(after))
      if (!known.contains(url))
        if (_hostOf(url) case final host when hosts.add(host))
          (url: url, host: host),
  ];
}

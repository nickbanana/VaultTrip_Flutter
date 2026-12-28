import '../../models/vault_schema.dart';
import 'schema_loader.dart';
import 'package:vault_trip/l10n/active_l10n.dart';

/// 自動修改 schema.yml 時無法安全套用（版面不是預期的樣子）
class SchemaPatchException implements Exception {
  final String message;
  const SchemaPatchException(this.message);

  @override
  String toString() => message;
}

/// 待辦區塊在 schema 裡的標題（內建 schema 用的）
const String todoSectionHeading = '✅ 待辦事項';

final RegExp _entryStart = RegExp(r'^(\s*)-\s+heading:\s*(.*?)\s*$');

/// 拆成行（去掉行尾的 `\r`），連同原本的換行字元
({List<String> lines, String nl}) splitYamlLines(String text) => (
  lines: [
    for (final l in text.split('\n'))
      l.endsWith('\r') ? l.substring(0, l.length - 1) : l,
  ],
  nl: text.contains('\r\n') ? '\r\n' : '\n',
);

int yamlIndentOf(String line) => line.length - line.trimLeft().length;

bool isBlankOrComment(String line) {
  final t = line.trim();
  return t.isEmpty || t.startsWith('#');
}

String _unquote(String s) {
  var t = s.trim();
  // 引號後面的行尾註解
  final quoted = RegExp(r'''^("[^"]*"|'[^']*')\s+#''').firstMatch(t);
  if (quoted != null) t = quoted.group(1)!;
  final hash = t.indexOf(RegExp(r'\s#'));
  if (!t.startsWith('"') && !t.startsWith("'") && hash != -1) {
    t = t.substring(0, hash).trim();
  }
  if (t.length >= 2 &&
      ((t.startsWith('"') && t.endsWith('"')) ||
          (t.startsWith("'") && t.endsWith("'")))) {
    t = t.substring(1, t.length - 1);
  }
  return t;
}

/// 在 schema.yml 的行程筆記區塊清單裡加入待辦區塊（`todos: true`）。
///
/// 純文字插入，不重新序列化，所以註解與排版都保留：
/// - 已有同標題的區塊但沒寫 `todos`：在它的標題行下加 `todos: true`；
/// - 否則新增一個區塊，放在放單日項目（`items: day_item`）的區塊之後，沒有就放清單最後。
///
/// 版面看不懂（例如整份寫成一行的流程式 YAML）、已經有待辦區塊、或改完載入不了
/// 就丟 [SchemaPatchException]，不改任何東西。
String enableTodoSectionInSchemaText(String text) {
  final (:lines, :nl) = splitYamlLines(text);

  // notes: → itinerary: → sections:
  final itinerary = lines.indexWhere(
    (l) => RegExp(r'^\s*itinerary:\s*(#.*)?$').hasMatch(l),
  );
  if (itinerary == -1) throw const SchemaPatchException(_manual);
  final itineraryIndent = yamlIndentOf(lines[itinerary]);
  var sectionsLine = -1;
  for (var i = itinerary + 1; i < lines.length; i++) {
    if (isBlankOrComment(lines[i])) continue;
    if (yamlIndentOf(lines[i]) <= itineraryIndent) break;
    if (RegExp(r'^\s*sections:\s*(#.*)?$').hasMatch(lines[i])) {
      sectionsLine = i;
      break;
    }
  }
  if (sectionsLine == -1) throw const SchemaPatchException(_manual);
  final sectionsIndent = yamlIndentOf(lines[sectionsLine]);

  // 區塊清單的各項
  final starts = <int>[];
  var blockEnd = lines.length;
  for (var i = sectionsLine + 1; i < lines.length; i++) {
    final line = lines[i];
    if (isBlankOrComment(line)) continue;
    if (_entryStart.hasMatch(line)) {
      starts.add(i);
      continue;
    }
    final indent = yamlIndentOf(line);
    final isEntryBody =
        starts.isNotEmpty && indent > yamlIndentOf(lines[starts.last]);
    if (!isEntryBody) {
      blockEnd = i;
      break;
    }
  }
  if (starts.isEmpty || yamlIndentOf(lines[starts.first]) < sectionsIndent) {
    throw const SchemaPatchException(_manual);
  }
  final dash = yamlIndentOf(lines[starts.first]);
  final pad = ' ' * dash;

  int contentEnd(int k) {
    final from = starts[k];
    final to = k + 1 < starts.length ? starts[k + 1] : blockEnd;
    var end = from + 1;
    for (var i = from + 1; i < to; i++) {
      if (!isBlankOrComment(lines[i])) end = i + 1;
    }
    return end;
  }

  for (var k = 0; k < starts.length; k++) {
    final heading = _unquote(
      _entryStart.firstMatch(lines[starts[k]])!.group(2)!,
    );
    final body = lines.sublist(starts[k], contentEnd(k));
    if (body.any((l) => RegExp(r'^\s*(-\s+)?todos:').hasMatch(l))) {
      throw SchemaPatchException(activeL10n.errSchemaHasTodo);
    }
    if (heading == todoSectionHeading) {
      lines.insert(starts[k] + 1, '$pad  todos: true');
      return _checked(lines, nl);
    }
  }

  var anchor = starts.length - 1;
  for (var k = 0; k < starts.length; k++) {
    final body = lines.sublist(starts[k], contentEnd(k));
    if (body.any((l) => RegExp(r'^\s*items:\s*day_item\b').hasMatch(l))) {
      anchor = k;
      break;
    }
  }
  lines.insertAll(contentEnd(anchor), [
    '$pad- heading: "$todoSectionHeading"',
    '$pad  todos: true',
  ]);
  return _checked(lines, nl);
}

const String _manual = '無法自動加入：schema.yml 的行程區塊清單寫法不是預期的樣子，請手動加入待辦區塊';

String _checked(List<String> lines, String nl) {
  final result = lines.join(nl);
  final VaultSchema schema;
  try {
    schema = SchemaLoader().parse(result);
  } on FormatException {
    throw const SchemaPatchException(_manual);
  }
  if (schema.itinerary.todoHeading == null) {
    throw const SchemaPatchException(_manual);
  }
  return result;
}

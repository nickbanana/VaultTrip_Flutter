import '../../models/vault_schema.dart';
import 'schema_loader.dart';
import 'schema_text_patcher.dart';

/// 把 [s] 寫成 YAML 的雙引號字串（只跳脫反斜線與雙引號；換行與控制字元不允許）
String yamlDoubleQuoted(String s) {
  if (RegExp(r'[\x00-\x1f]').hasMatch(s)) {
    throw const SchemaPatchException('文字不可以包含換行或控制字元');
  }
  return '"${s.replaceAll(r'\', r'\\').replaceAll('"', r'\"')}"';
}

/// 設定 schema.yml 裡 `items.day_item.entry_time.separator`（行首時間範圍的分隔字串）。
///
/// 純文字修改，註解與排版保留：
/// - 已有 `separator:` 就只換它的值（行尾註解保留）；
/// - 有 `entry_time:` 但沒有 `separator:`，加在 `entry_time` 底下；
/// - 連 `entry_time:` 都沒有，加在 `day_item` 區塊最後。
/// 分隔字串不合 schema 的規則、或版面看不懂時丟 [SchemaPatchException]，不改任何東西。
String setEntryTimeSeparator(String text, String separator) {
  final problem = SchemaLoader.entrySeparatorProblem(separator);
  if (problem != null) throw SchemaPatchException('分隔符號$problem');
  final result = setSchemaScalar(text, const [
    'items',
    'day_item',
    'entry_time',
    'separator',
  ], yamlDoubleQuoted(separator));
  final VaultSchema schema;
  try {
    schema = SchemaLoader().parse(result);
  } on FormatException catch (e) {
    throw SchemaPatchException('改完的 schema.yml 無法載入：${e.message}');
  }
  if (schema.dayItem.entryTime.separator != separator) {
    throw const SchemaPatchException('無法自動修改：schema.yml 的寫法不是預期的樣子，請手動修改');
  }
  return result;
}

const String _manual = '無法自動修改：schema.yml 的寫法不是預期的樣子，請手動修改';

int _indentOf(String line) => line.length - line.trimLeft().length;

bool _blankOrComment(String line) {
  final t = line.trim();
  return t.isEmpty || t.startsWith('#');
}

/// 把 `key: 值  # 註解` 後面的部分拆成（值, 註解含前面的空白）
({String value, String comment}) _splitValueComment(String rest) {
  final t = rest.trimLeft();
  if (t.startsWith('"') || t.startsWith("'")) {
    final quote = t[0];
    var i = 1;
    while (i < t.length) {
      if (quote == '"' && t[i] == r'\') {
        i += 2;
        continue;
      }
      if (t[i] == quote) {
        if (quote == "'" && i + 1 < t.length && t[i + 1] == "'") {
          i += 2;
          continue;
        }
        break;
      }
      i++;
    }
    if (i >= t.length) throw const SchemaPatchException(_manual);
    final after = t.substring(i + 1);
    final trimmedAfter = after.trimLeft();
    if (trimmedAfter.isNotEmpty && !trimmedAfter.startsWith('#')) {
      throw const SchemaPatchException(_manual);
    }
    return (value: t.substring(0, i + 1), comment: after.trimRight());
  }
  final hash = t.indexOf(RegExp(r'\s#'));
  if (hash == -1) return (value: t.trimRight(), comment: '');
  return (value: t.substring(0, hash).trimRight(), comment: t.substring(hash));
}

/// 設定區塊式 YAML 裡 [path]（一串 mapping 的 key，最後一個是純量）的值，
/// [yamlValue] 已經是 YAML 的寫法（例如 `"-"`）。
///
/// 純文字修改：只動這一個值（或補上缺的 key），其他字元一個都不動，CRLF 保留。
/// 路徑上缺的 key 會一路補到最後一個存在的 key 底下。
/// 遇到看不懂的寫法（流程式 `{}`／`[]`、`|` 多行、帶引號的 key）就丟 [SchemaPatchException]。
String setSchemaScalar(String text, List<String> path, String yamlValue) {
  if (path.isEmpty) throw ArgumentError('path 不可為空');
  final nl = text.contains('\r\n') ? '\r\n' : '\n';
  final lines = text
      .split('\n')
      .map((l) => l.endsWith('\r') ? l.substring(0, l.length - 1) : l)
      .toList();

  // 目前所在的 mapping：它的子行範圍 [from, to)，與它自己的縮排（根是 -1）
  var parentIndent = -1;
  var from = 0;
  var to = lines.length;

  for (var depth = 0; depth < path.length; depth++) {
    final key = path[depth];
    final isLast = depth == path.length - 1;
    final keyPattern = RegExp('^(\\s*)${RegExp.escape(key)}:(.*)\$');

    // 這個 mapping 的子行縮排 = 範圍內第一個內容行的縮排
    int? childIndent;
    var found = -1;
    for (var i = from; i < to; i++) {
      if (_blankOrComment(lines[i])) continue;
      childIndent ??= _indentOf(lines[i]);
      if (_indentOf(lines[i]) != childIndent) continue;
      final m = keyPattern.firstMatch(lines[i]);
      if (m != null) {
        found = i;
        break;
      }
    }

    if (found == -1) {
      _insertMissing(
        lines,
        path.sublist(depth),
        yamlValue,
        before: _contentEnd(lines, from, to),
        indent: childIndent != null && childIndent > parentIndent
            ? childIndent
            : parentIndent + 2,
      );
      return lines.join(nl);
    }

    final match = keyPattern.firstMatch(lines[found])!;
    final indent = match.group(1)!.length;
    final rest = match.group(2)!;
    if (isLast) {
      final r = _splitValueComment(rest);
      if (r.value.isEmpty || r.value == '|' || r.value == '>') {
        throw const SchemaPatchException(_manual);
      }
      lines[found] = '${' ' * indent}$key: $yamlValue${r.comment}';
      return lines.join(nl);
    }

    // 中間的 key：必須是區塊式 mapping（冒號後面沒有內容）
    final r = _splitValueComment(rest);
    if (r.value.isNotEmpty) throw const SchemaPatchException(_manual);
    var end = found + 1;
    while (end < lines.length &&
        (_blankOrComment(lines[end]) || _indentOf(lines[end]) > indent)) {
      end++;
    }
    parentIndent = indent;
    from = found + 1;
    to = end;
  }
  throw const SchemaPatchException(_manual);
}

/// [from, to) 裡最後一個內容行（不是空行或註解）的下一行；沒有內容行就是 [from]
int _contentEnd(List<String> lines, int from, int to) {
  var end = from;
  for (var i = from; i < to; i++) {
    if (!_blankOrComment(lines[i])) end = i + 1;
  }
  return end;
}

void _insertMissing(
  List<String> lines,
  List<String> keys,
  String yamlValue, {
  required int before,
  required int indent,
}) {
  final added = <String>[];
  for (var i = 0; i < keys.length; i++) {
    final pad = ' ' * (indent + 2 * i);
    added.add(
      i == keys.length - 1 ? '$pad${keys[i]}: $yamlValue' : '$pad${keys[i]}:',
    );
  }
  lines.insertAll(before, added);
}

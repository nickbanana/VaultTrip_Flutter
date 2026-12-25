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

/// 設定 schema.yml 裡 `items.day_item.expenses.rate_to.rate`（花費換算的固定匯率）。
///
/// 做法同 [setEntryTimeSeparator]：只動這個值（沒有就補上），其他字元不動。
/// 匯率必須是大於 0 的數字，或改完載入不是預期的值時丟 [SchemaPatchException]。
String setExpenseRate(String text, double rate) {
  if (!rate.isFinite || rate <= 0) {
    throw const SchemaPatchException('匯率必須是大於 0 的數字');
  }
  final result = setSchemaScalar(text, const [
    'items',
    'day_item',
    'expenses',
    'rate_to',
    'rate',
  ], '$rate');
  final VaultSchema schema;
  try {
    schema = SchemaLoader().parse(result);
  } on FormatException catch (e) {
    throw SchemaPatchException('改完的 schema.yml 無法載入：${e.message}');
  }
  if (schema.dayItem.expenses.rate != rate) {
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
  if (t.startsWith('#')) return (value: '', comment: rest.trimRight());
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

/// 改區塊標題：[note] 是 `itinerary` 或 `place_list`，[index] 是它在 `sections`
/// 清單裡的第幾個（從 0 起）。
///
/// 只換那一行 `heading:` 的值（行尾註解保留），其餘字元不動。標題不合規則（空白、
/// 含換行、與同一種筆記的其他區塊重複）、版面看不懂、或改完載入不了就丟
/// [SchemaPatchException]，不改任何東西。
String renameSectionHeading(
  String text, {
  required String note,
  required int index,
  required String heading,
}) {
  final value = heading.trim();
  if (value.isEmpty) throw const SchemaPatchException('標題不可以空白');
  final result = _replaceEntryValue(
    text,
    path: ['notes', note, 'sections'],
    entryKey: 'heading',
    index: index,
    yamlValue: yamlDoubleQuoted(value),
  );
  final schema = _loadChecked(result);
  final sections = note == 'itinerary'
      ? schema.itinerary.sections
      : schema.placeList.sections;
  if (index >= sections.length || sections[index].heading != value) {
    throw const SchemaPatchException(_manual);
  }
  return result;
}

/// 改景點項目第 [index] 個欄位的標籤（`items.place_item.fields`）。
///
/// 只換那一行 `label:` 的值，key、型別與其他字元不動。標籤不合規則（空白、含換行、
/// 冒號與大括號、與其他欄位重複）、版面看不懂、或改完載入不了就丟 [SchemaPatchException]。
String renamePlaceFieldLabel(
  String text, {
  required int index,
  required String label,
}) {
  final value = label.trim();
  final problem = fieldLabelProblem(value);
  if (problem != null) throw SchemaPatchException(problem);
  final result = _replaceEntryValue(
    text,
    path: ['items', 'place_item', 'fields'],
    entryKey: 'label',
    index: index,
    yamlValue: yamlDoubleQuoted(value),
  );
  final schema = _loadChecked(result);
  final fields = schema.placeItem.fields;
  if (index >= fields.length || fields[index].label != value) {
    throw const SchemaPatchException(_manual);
  }
  return result;
}

/// 欄位標籤不能用的原因；可以用就回傳 null。檔案裡欄位行是 `- 標籤：值`，
/// 所以標籤不能有全形冒號，也不能有換行與大括號。
String? fieldLabelProblem(String label) {
  final v = label.trim();
  if (v.isEmpty) return '標籤不可以空白';
  if (RegExp(r'[\x00-\x1f]').hasMatch(v)) return '標籤不可以包含換行或控制字元';
  if (v.contains('：') || v.contains(':')) return '標籤不可以包含冒號';
  if (v.contains('{') || v.contains('}')) return '標籤不可以包含大括號';
  return null;
}

VaultSchema _loadChecked(String text) {
  try {
    return SchemaLoader().parse(text);
  } on FormatException catch (e) {
    throw SchemaPatchException('改完的 schema.yml 無法載入：${e.message}');
  }
}

/// 找到 [path] 指向的區塊式清單，把第 [index] 項（`- entryKey: 值`）的值換成 [yamlValue]。
String _replaceEntryValue(
  String text, {
  required List<String> path,
  required String entryKey,
  required int index,
  required String yamlValue,
}) {
  final nl = text.contains('\r\n') ? '\r\n' : '\n';
  final lines = text
      .split('\n')
      .map((l) => l.endsWith('\r') ? l.substring(0, l.length - 1) : l)
      .toList();

  var parentIndent = -1;
  var from = 0;
  var to = lines.length;
  for (final key in path) {
    final keyPattern = RegExp('^(\\s*)${RegExp.escape(key)}:\\s*(#.*)?\$');
    int? childIndent;
    var found = -1;
    for (var i = from; i < to; i++) {
      if (_blankOrComment(lines[i])) continue;
      childIndent ??= _indentOf(lines[i]);
      if (_indentOf(lines[i]) != childIndent) continue;
      if (keyPattern.hasMatch(lines[i])) {
        found = i;
        break;
      }
    }
    if (found == -1) throw const SchemaPatchException(_manual);
    final indent = _indentOf(lines[found]);
    var end = found + 1;
    while (end < lines.length &&
        (_blankOrComment(lines[end]) || _indentOf(lines[end]) > indent)) {
      end++;
    }
    parentIndent = indent;
    from = found + 1;
    to = end;
  }
  if (parentIndent < 0) throw const SchemaPatchException(_manual);

  final entryPattern = RegExp('^(\\s*-\\s+${RegExp.escape(entryKey)}:)(.*)\$');
  final starts = <int>[];
  int? dashIndent;
  for (var i = from; i < to; i++) {
    if (_blankOrComment(lines[i])) continue;
    final m = entryPattern.firstMatch(lines[i]);
    if (m == null) continue;
    dashIndent ??= _indentOf(lines[i]);
    if (_indentOf(lines[i]) == dashIndent) starts.add(i);
  }
  if (index < 0 || index >= starts.length) {
    throw const SchemaPatchException(_manual);
  }
  final at = starts[index];
  final m = entryPattern.firstMatch(lines[at])!;
  final r = _splitValueComment(m.group(2)!);
  if (r.value.isEmpty || r.value.startsWith('{') || r.value.startsWith('[')) {
    throw const SchemaPatchException(_manual);
  }
  lines[at] = '${m.group(1)} $yamlValue${r.comment}';
  return lines.join(nl);
}

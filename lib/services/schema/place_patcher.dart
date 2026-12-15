import '../../models/vault_schema.dart';
import 'line_patterns.dart';
import 'place_inserter.dart';
import 'place_locator.dart';

/// 要改的景點段落已經不在（內容被改過）
class PlaceNotFoundException implements Exception {
  const PlaceNotFoundException();

  @override
  String toString() => '找不到這個景點';
}

/// 段落切成行；換行字元分開記，沒改到的行原樣接回
class _Lines {
  final List<String> text = [];
  final List<String> eol = [];

  /// 新增行使用的換行字元
  final String nl;

  _Lines(String raw, this.nl) {
    final parts = raw.split('\n');
    for (var i = 0; i < parts.length; i++) {
      final isLast = i == parts.length - 1;
      final cr = !isLast && parts[i].endsWith('\r');
      text.add(cr ? parts[i].substring(0, parts[i].length - 1) : parts[i]);
      eol.add(
        isLast
            ? ''
            : cr
            ? '\r\n'
            : '\n',
      );
    }
  }

  /// 把 [from]（含）到 [to]（不含）換成 [lines]；[from] 至少是 1 或範圍非空
  void splice(int from, int to, List<String> lines) {
    final tail = to > from ? eol[to - 1] : eol[from - 1];
    if (to == from) eol[from - 1] = nl;
    text.replaceRange(from, to, lines);
    eol.replaceRange(from, to, List.filled(lines.length, nl));
    final last = from + lines.length - 1;
    if (last >= 0) eol[last] = tail;
  }

  @override
  String toString() =>
      [for (var i = 0; i < text.length; i++) '${text[i]}${eol[i]}'].join();
}

/// 每個欄位在段落裡的行號（重複時取最後一個，與解析器一致）
Map<FieldSchema, int> _fieldLineIndexes(ItemSchema item, List<String> lines) {
  final patterns = [for (final f in item.fields) (f, fieldLinePattern(f))];
  final indexes = <FieldSchema, int>{};
  for (var i = 1; i < lines.length; i++) {
    final trimmed = lines[i].trim();
    final match = patterns.where((p) => p.$2.hasMatch(trimmed)).firstOrNull;
    if (match != null) indexes[match.$1] = i;
  }
  return indexes;
}

/// 只有標籤、沒有值的 `- 標籤：` 行（第一行標題除外）；沒有時為 null
int? _emptyLabelLine(FieldSchema field, List<String> lines) {
  final blank = RegExp('^-\\s*${RegExp.escape(field.label)}[：:]\\s*\$');
  for (var i = 1; i < lines.length; i++) {
    if (blank.hasMatch(lines[i].trim())) return i;
  }
  return null;
}

bool _isNote(ItemSchema item, FieldSchema field) =>
    item.roles[ItemRole.note]?.firstOrNull == field.keys.first;

/// 欄位佔用的行範圍結尾（不含）。備註包含之後到下一個欄位行前的所有行。
int _fieldEnd(
  ItemSchema item,
  FieldSchema field,
  int start,
  List<String> lines,
) {
  if (!_isNote(item, field)) return start + 1;
  final patterns = [for (final f in item.fields) fieldLinePattern(f)];
  var end = start + 1;
  while (end < lines.length &&
      !patterns.any((p) => p.hasMatch(lines[end].trim()))) {
    end++;
  }
  while (lines[end - 1].trim().isEmpty && end > start + 1) {
    end--;
  }
  return end;
}

/// 表單預填用：schema key → 值。核取方塊是 `x` 或空字串；備註可能多行（`\n` 分隔）。
Map<String, String> editablePlaceValues(ItemSchema item, String raw) {
  final lines = _Lines(raw, '\n').text;
  final values = <String, String>{
    for (final key in item.headerKeys) key: '',
    for (final field in item.fields)
      for (final key in field.keys) key: '',
  };
  final header = itemHeaderPattern(item).firstMatch(lines.first.trim());
  if (header != null) {
    for (var i = 0; i < item.headerKeys.length; i++) {
      values[item.headerKeys[i]] = header.group(i + 1)?.trim() ?? '';
    }
  }
  for (final MapEntry(key: field, value: index) in _fieldLineIndexes(
    item,
    lines,
  ).entries) {
    final match = fieldLinePattern(field).firstMatch(lines[index].trim())!;
    for (var i = 0; i < field.keys.length; i++) {
      values[field.keys[i]] = match.group(i + 1)?.trim() ?? '';
    }
    final key = field.keys.first;
    if (field.type == FieldType.checkbox) {
      values[key] = values[key]!.toLowerCase() == 'x' ? 'x' : '';
    } else if (_isNote(item, field)) {
      final end = _fieldEnd(item, field, index, lines);
      values[key] = [values[key]!, ...lines.sublist(index + 1, end)].join('\n');
    }
  }
  return values;
}

String _patchBlock(
  ItemSchema item,
  String raw,
  Map<String, String> changes,
  String nl,
) {
  final lines = _Lines(raw, nl);
  final values = {...editablePlaceValues(item, raw), ...changes};
  String indentOf(String line) =>
      line.substring(0, line.length - line.trimLeft().length);

  if (item.headerKeys.any(changes.containsKey)) {
    lines.text[0] =
        '${indentOf(lines.text[0])}${placeHeaderLine(item, values)}';
  }
  for (var f = 0; f < item.fields.length; f++) {
    final field = item.fields[f];
    if (!field.keys.any(changes.containsKey)) continue;
    final indexes = _fieldLineIndexes(item, lines.text);
    final written = placeFieldLines(field, values);
    final index = indexes[field];
    if (index != null) {
      if (written.isNotEmpty) {
        written[0] = '${indentOf(lines.text[index])}${written[0]}';
      }
      lines.splice(index, _fieldEnd(item, field, index, lines.text), written);
      continue;
    }
    // 缺欄位行：沒有值就不補
    if (field.keys.every((k) => (values[k] ?? '').trim().isEmpty)) continue;
    // 模板留下的空 `- 經緯度：` 不算欄位行（解析成自由文字）；補座標時直接換成有值的那行
    if (field.type == FieldType.latlng) {
      final blank = _emptyLabelLine(field, lines.text);
      if (blank != null && written.isNotEmpty) {
        written[0] = '${indentOf(lines.text[blank])}${written[0]}';
        lines.splice(blank, blank + 1, written);
        continue;
      }
    }
    var at = 1;
    if (_isNote(item, field)) {
      // 放最後，免得後面的手寫文字變成備註的一部分
      at = lines.text.length;
    } else {
      for (final previous in item.fields.take(f).toList().reversed) {
        final found = indexes[previous];
        if (found == null) continue;
        at = _fieldEnd(item, previous, found, lines.text);
        break;
      }
    }
    lines.splice(at, at, written);
  }
  return lines.toString();
}

/// 修改 [ref] 指的景點，回傳新的全文。[changes] 只放改過的 key
/// （座標的兩個 key 要一起給）；其他字元原樣保留。
/// [targetSection] 與目前區塊不同時，整段原文搬到該區塊最後面。
String updatePlace({
  required String content,
  required VaultSchema schema,
  required PlaceRef ref,
  required Map<String, String> changes,
  String? targetSection,
}) {
  final block = resolvePlace(content, schema, ref);
  if (block == null) throw const PlaceNotFoundException();
  final error = validatePlaceValues(
    schema.placeItem,
    changes,
    only: changes.keys.toSet(),
  );
  if (error != null) throw PlaceInsertException(error);
  final nl = content.contains('\r\n') ? '\r\n' : '\n';
  final raw = changes.isEmpty
      ? block.raw
      : _patchBlock(schema.placeItem, block.raw, changes, nl);
  if (targetSection == null || targetSection == ref.section) {
    return content.replaceRange(block.start, block.end, raw);
  }
  return insertBlock(
    content: _removeBlock(content, block),
    schema: schema,
    sectionHeading: targetSection,
    block: raw,
  );
}

/// 刪掉 [ref] 指的景點，回傳新的全文
String deletePlace({
  required String content,
  required VaultSchema schema,
  required PlaceRef ref,
}) {
  final block = resolvePlace(content, schema, ref);
  if (block == null) throw const PlaceNotFoundException();
  return _removeBlock(content, block);
}

/// 移除段落，前後的空行整理成：與 H2 之間兩行、景點之間一行
String _removeBlock(String content, PlaceBlock block) {
  final nl = content.contains('\r\n') ? '\r\n' : '\n';
  // head：段落前最後一個非空白行為止（不含換行）
  final before = content.substring(0, block.start);
  var headEnd = before.indexOf('\n', before.trimRight().length);
  if (headEnd > 0 && before[headEnd - 1] == '\r') headEnd--;
  final head = before.substring(0, headEnd);

  final after = content.substring(block.end);
  if (after.trim().isEmpty) {
    return content.endsWith('\n') ? '$head$nl' : head;
  }
  // tail：段落後第一個非空白行起
  final first = after.length - after.trimLeft().length;
  final tail = after.substring(after.lastIndexOf('\n', first) + 1);

  bool isH2(String line) => h2Pattern.hasMatch(line.trim());
  final blanks = isH2(head.split('\n').last) || isH2(tail.split('\n').first)
      ? 2
      : 1;
  return '$head${nl * (blanks + 1)}$tail';
}

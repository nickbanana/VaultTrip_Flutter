import '../../models/budget.dart';
import '../../models/vault_schema.dart';

/// 無法把景點插入筆記（區塊不存在、欄位值會破壞結構…）
class PlaceInsertException implements Exception {
  final String message;
  const PlaceInsertException(this.message);

  @override
  String toString() => message;
}

final _h2 = RegExp(r'^##\s+(.*)');
final _newline = RegExp(r'\r\n|\r|\n');

String _value(Map<String, String> values, String key) =>
    (values[key] ?? '').trim();

/// 檢查欄位值能否安全寫入；回傳第一個錯誤訊息，沒問題回傳 null。
/// [values] 以 schema 的 key 為索引。
String? validatePlaceValues(ItemSchema item, Map<String, String> values) {
  final nameKey = item.roles[ItemRole.name]?.firstOrNull;
  if (nameKey != null && _value(values, nameKey).isEmpty) return '名稱必填';
  final noteKey = item.roles[ItemRole.note]?.firstOrNull;

  for (final key in item.headerKeys) {
    if (_value(values, key).contains(_newline)) return '名稱不可換行';
  }
  for (final field in item.fields) {
    if (field.type == FieldType.latlng) {
      final filled = field.keys.where((k) => _value(values, k).isNotEmpty);
      if (filled.isNotEmpty && filled.length != field.keys.length) {
        return '${field.label}要同時有緯度和經度';
      }
    }
    for (final key in field.keys) {
      final value = _value(values, key);
      if (value.isEmpty) continue;
      final lines = value.split(_newline);
      if (lines.length > 1) {
        if (key != noteKey) return '${field.label}不可換行';
        if (lines.skip(1).any((line) => _breaksStructure(item, line.trim()))) {
          return '${field.label}的換行內容不可以 # 開頭或寫成欄位行';
        }
      }
      // 與預算合計用同一套讀法（接受千分位）；NaN、Infinity 會讓金額顯示出錯
      if (field.type == FieldType.number &&
          !(parseAmount(value)?.isFinite ?? false)) {
        return '${field.label}要是數字';
      }
    }
  }
  return null;
}

/// 續行若長得像標題或欄位行，解析時會被當成別的東西
bool _breaksStructure(ItemSchema item, String line) {
  if (line.startsWith('#')) return true;
  return item.fields.any(
    (field) => field.type == FieldType.checkbox
        ? line.startsWith('- [') && line.contains('] ${field.label}')
        : line.startsWith('- ${field.label}：'),
  );
}

List<String> _itemLines(ItemSchema item, Map<String, String> values) {
  final header = item.header.replaceAllMapped(
    RegExp(r'\{([^{}]*)\}'),
    (m) => _value(values, m.group(1)!.trim()),
  );
  final lines = [header];
  for (final field in item.fields) {
    final parts = [for (final key in field.keys) _value(values, key)];
    switch (field.type) {
      case FieldType.checkbox:
        final mark = parts.first.toLowerCase() == 'x' ? 'x' : ' ';
        lines.add('- [$mark] ${field.label}');
      case FieldType.latlng:
        // 空的「- 經緯度：」會被解析成自由文字，所以整行不寫
        if (parts.first.isNotEmpty) {
          lines.add('- ${field.label}：${parts.join(', ')}');
        }
      case FieldType.text || FieldType.link || FieldType.number:
        lines.addAll('- ${field.label}：${parts.first}'.split(_newline));
    }
  }
  return lines;
}

/// 把一個景點插到 [sectionHeading] 區塊最後面，回傳新的全文。
/// 只插入，不改動任何既有字元。
String insertPlaceItem({
  required String content,
  required VaultSchema schema,
  required String sectionHeading,
  required Map<String, String> values,
}) {
  final error = validatePlaceValues(schema.placeItem, values);
  if (error != null) throw PlaceInsertException(error);
  final isPlaceSection = schema.placeList.sections.any(
    (s) => s.heading == sectionHeading && s.hasItems,
  );
  if (!isPlaceSection) {
    throw PlaceInsertException('「$sectionHeading」不是放景點的區塊');
  }

  // 找區塊範圍：lastEnd 是區塊內最後一個非空白行的結尾位置
  var found = false;
  var lastEnd = 0;
  var lastIsHeading = true;
  var blankAfterLast = 0;
  var hasNext = false;
  var offset = 0;
  for (final raw in content.split('\n')) {
    final line = raw.endsWith('\r') ? raw.substring(0, raw.length - 1) : raw;
    final heading = _h2.firstMatch(line.trim())?.group(1)?.trim();
    if (!found) {
      if (heading == sectionHeading) {
        found = true;
        lastEnd = offset + line.length;
      }
    } else if (heading != null) {
      hasNext = true;
      break;
    } else if (line.trim().isEmpty) {
      blankAfterLast++;
    } else {
      lastEnd = offset + line.length;
      lastIsHeading = false;
      blankAfterLast = 0;
    }
    offset += raw.length + 1;
  }
  if (!found) throw PlaceInsertException('找不到區塊「$sectionHeading」');

  final nl = content.contains('\r\n') ? '\r\n' : '\n';
  final blankBefore = lastIsHeading ? 2 : 1;
  final inserted = StringBuffer(nl * (blankBefore + 1))
    ..write(_itemLines(schema.placeItem, values).join(nl));
  if (hasNext && blankAfterLast < 2) inserted.write(nl * (2 - blankAfterLast));
  return content.replaceRange(lastEnd, lastEnd, inserted.toString());
}

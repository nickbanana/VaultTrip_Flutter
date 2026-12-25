import '../../models/parsed_notes.dart';
import '../../models/vault_schema.dart';
import 'line_patterns.dart';
import 'schema_change.dart';
import 'schema_parser.dart';

/// 一份筆記依 [SchemaRename] 要改幾處
typedef SchemaMigrationCount = ({int sections, int fields});

/// 把 [content] 依 [renames] 改成新的寫法；沒有要改的就回傳原字串。
///
/// 筆記是哪一種（行程、景點清單）用**舊的** [oldSchema] 判斷，因為這時筆記
/// 還是舊寫法；獨立的代購清單筆記只改代購區塊的標題。只改標題文字或欄位標籤那一段，其餘字元（縮排、行尾空白、CRLF）不動。
/// 欄位只改景點清單裡「放景點的區塊」之中的行。
({String text, SchemaMigrationCount count}) migrateNoteText(
  String content, {
  required VaultSchema oldSchema,
  required List<SchemaRename> renames,
}) {
  const none = (sections: 0, fields: 0);
  if (renames.isEmpty) return (text: content, count: none);

  final note = SchemaParser(
    oldSchema,
  ).parse(filePath: 'x.md', content: content);
  final kind = note is LocationNote
      ? SchemaNoteKind.placeList
      : SchemaNoteKind.itinerary;

  final sectionRenames = {
    for (final r in renames.whereType<SectionRenamed>())
      if (r.note == kind &&
          // 一般筆記只認代購區塊（獨立的代購清單筆記）
          (note is! GenericNote ||
              r.from == oldSchema.itinerary.shoppingHeading))
        r.from: r.to,
  };
  final fieldRenames = kind == SchemaNoteKind.placeList
      ? renames.whereType<FieldRenamed>().toList()
      : const <FieldRenamed>[];
  if (sectionRenames.isEmpty && fieldRenames.isEmpty) {
    return (text: content, count: none);
  }

  final itemHeadings = {
    for (final s in oldSchema.placeList.sections)
      if (s.hasItems) s.heading,
  };

  var sections = 0, fields = 0;
  var inItems = false;
  final out = <String>[];
  for (final raw in content.split('\n')) {
    final cr = raw.endsWith('\r');
    var line = cr ? raw.substring(0, raw.length - 1) : raw;
    final trimmed = line.trim();
    final h2 = h2Pattern.firstMatch(trimmed);
    if (h2 != null) {
      final heading = h2.group(1)!.trim();
      inItems = itemHeadings.contains(heading);
      final to = sectionRenames[heading];
      if (to != null) {
        final at = line.indexOf(heading);
        line = line.replaceRange(at, at + heading.length, to);
        sections++;
      }
    } else if (inItems) {
      // 和解析時一樣，由第一個符合的欄位決定這一行是什麼（標籤可能開頭相同）
      final label = oldSchema.placeItem.fields
          .where((f) => fieldLinePattern(f).hasMatch(trimmed))
          .firstOrNull
          ?.label;
      final rename = fieldRenames.where((r) => r.from == label).firstOrNull;
      final next = rename == null ? null : _renameFieldLine(line, rename);
      if (next != null) {
        line = next;
        fields++;
      }
    }
    out.add(cr ? '$line\r' : line);
  }
  return (text: out.join('\n'), count: (sections: sections, fields: fields));
}

/// [line] 是 [r] 舊標籤的欄位行就回傳改好的整行，否則 null
String? _renameFieldLine(String line, FieldRenamed r) {
  final indent = line.substring(0, line.length - line.trimLeft().length);
  final body = line.substring(indent.length);
  if (r.type == FieldType.checkbox) {
    final m = RegExp(r'^(- \[[^\]]*\] )(.*)$').firstMatch(body);
    if (m == null || !m.group(2)!.startsWith(r.from)) return null;
    return '$indent${m.group(1)}${r.to}${m.group(2)!.substring(r.from.length)}';
  }
  final prefix = '- ${r.from}：';
  if (!body.startsWith(prefix)) return null;
  return '$indent- ${r.to}：${body.substring(prefix.length)}';
}

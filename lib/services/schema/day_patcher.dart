import 'package:flutter/foundation.dart';

import '../../models/parsed_notes.dart';
import '../../models/vault_schema.dart';
import 'line_patterns.dart';
import 'schema_parser.dart';

/// 要改的單日段落已經不在（內容被改過）
class DayNotFoundException implements Exception {
  const DayNotFoundException();

  @override
  String toString() => '找不到這一天';
}

/// 原文裡的一個單日段落：標題行到下一個單日標題或 H2 之前，不含結尾空行
class DayBlock {
  final String section;

  /// 在原文裡的位移；[end] 是最後一個非空白行的結尾（不含換行字元）
  final int start, end;

  /// `content.substring(start, end)`
  final String raw;

  /// 與 [SchemaParser] 解析出的項目相同
  final Map<String, dynamic> data;

  const DayBlock({
    required this.section,
    required this.start,
    required this.end,
    required this.raw,
    required this.data,
  });
}

/// 指向某個單日段落；檔案其他地方改了仍然對得上
class DayRef {
  final String section;
  final String raw;

  /// 同區塊中 [raw] 相同者的第幾個（從 0 起）
  final int occurrence;

  const DayRef({
    required this.section,
    required this.raw,
    required this.occurrence,
  });
}

/// 所有放單日項目的區塊裡的單日段落（依檔案順序）
List<DayBlock> findDayBlocks(String content, VaultSchema schema) {
  final headings = {
    for (final section in schema.itinerary.sections)
      if (section.hasItems) section.heading,
  };
  final header = itemHeaderPattern(schema.dayItem);
  final parser = SchemaParser(schema);
  final blocks = <DayBlock>[];

  String? section;
  int? start;
  var end = 0;
  void commit() {
    final from = start;
    if (from == null) return;
    start = null;
    final raw = content.substring(from, end);
    final note =
        parser.parse(filePath: '', content: '## $section\n${raw.trimLeft()}')
            as ItineraryNote;
    blocks.add(
      DayBlock(
        section: section!,
        start: from,
        end: end,
        raw: raw,
        data: (note.data[section] as List).first as Map<String, dynamic>,
      ),
    );
  }

  var offset = 0;
  for (final rawLine in content.split('\n')) {
    final line = rawLine.endsWith('\r')
        ? rawLine.substring(0, rawLine.length - 1)
        : rawLine;
    final trimmed = line.trim();
    final h2 = h2Pattern.firstMatch(trimmed);
    if (h2 != null) {
      commit();
      section = h2.group(1)!.trim();
    } else if (headings.contains(section) && header.hasMatch(trimmed)) {
      commit();
      start = offset;
      end = offset + line.length;
    } else if (start != null && trimmed.isNotEmpty) {
      end = offset + line.length;
    }
    offset += rawLine.length + 1;
  }
  commit();
  return blocks;
}

/// 找出解析結果等於 [data] 的單日段落；[occurrence] 是同區塊中 data 相同者的第幾個。
/// 找不到回傳 null。
DayRef? locateDay({
  required String content,
  required VaultSchema schema,
  required String section,
  required Map<String, dynamic> data,
  int occurrence = 0,
}) {
  final inSection = [
    for (final block in findDayBlocks(content, schema))
      if (block.section == section) block,
  ];
  final target = inSection
      .where((b) => mapEquals(b.data, data))
      .skip(occurrence)
      .firstOrNull;
  if (target == null) return null;
  return DayRef(
    section: section,
    raw: target.raw,
    occurrence: inSection
        .takeWhile((b) => b != target)
        .where((b) => b.raw == target.raw)
        .length,
  );
}

/// 找出 [section] 裡第 [index] 個單日段落（同資料出現多次時自動算 [occurrence]）。
/// 找不到回傳 null。
DayRef? locateDayAt({
  required String content,
  required VaultSchema schema,
  required String section,
  required List<Map<String, dynamic>> items,
  required int index,
}) {
  final data = items[index];
  return locateDay(
    content: content,
    schema: schema,
    section: section,
    data: data,
    occurrence: items.take(index).where((d) => mapEquals(d, data)).length,
  );
}

/// 在最新內容裡找 [ref] 指的段落；原文已經不同就回傳 null
DayBlock? resolveDay(String content, VaultSchema schema, DayRef ref) =>
    findDayBlocks(content, schema)
        .where((b) => b.section == ref.section && b.raw == ref.raw)
        .skip(ref.occurrence)
        .firstOrNull;

/// 標題行之後的內容（換行一律當作 `\n`，去掉結尾空行），給編輯框當初始文字
String dayBodyOf(DayBlock block) => bodyAfterHeader(block.raw);

/// 把 [ref] 指的單日段落標題行之後的內容換成 [body]，其餘字元不動。
///
/// 沿用原檔換行字元；[body] 結尾的空行會去掉，空白的 [body] 表示只留標題行。
/// 找不到段落時丟 [DayNotFoundException]。
String updateDayBody({
  required String content,
  required VaultSchema schema,
  required DayRef ref,
  required String body,
}) {
  final block = resolveDay(content, schema, ref);
  if (block == null) throw const DayNotFoundException();
  return replaceBodyAfterHeader(
    content: content,
    start: block.start,
    end: block.end,
    raw: block.raw,
    body: body,
  );
}

/// [raw]（標題行加內容，不含結尾空行）裡標題行之後的內容；
/// 換行一律當作 `\n`，去掉結尾空行
String bodyAfterHeader(String raw) {
  final lines = raw.split('\n');
  return _trimTrailingBlankLines([
    for (final line in lines.skip(1))
      line.endsWith('\r') ? line.substring(0, line.length - 1) : line,
  ]).join('\n');
}

/// 把 `content[start, end)`（原文是 [raw]）裡標題行之後的內容換成 [body]，其餘字元不動。
///
/// 沿用原檔換行字元；[body] 結尾的空行會去掉，空白的 [body] 表示只留標題行；
/// 原本完全沒有內容時，標題行與第一行內容之間補一個空行（與範例檔一致）。
String replaceBodyAfterHeader({
  required String content,
  required int start,
  required int end,
  required String raw,
  required String body,
}) {
  final nl = content.contains('\r\n') ? '\r\n' : '\n';
  final firstBreak = raw.indexOf('\n');
  final headerEnd = firstBreak == -1 ? raw.length : firstBreak;
  final header = raw.substring(
    0,
    headerEnd > 0 && raw[headerEnd - 1] == '\r' ? headerEnd - 1 : headerEnd,
  );
  final lines = _trimTrailingBlankLines(
    body.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n'),
  );
  final hadBody = firstBreak != -1;
  final gap = !hadBody && lines.isNotEmpty && lines.first.trim().isNotEmpty;
  final replaced = [header, if (gap) '', ...lines].join(nl);
  return content.replaceRange(start, end, replaced);
}

List<String> _trimTrailingBlankLines(List<String> lines) {
  var end = lines.length;
  while (end > 0 && lines[end - 1].trim().isEmpty) {
    end--;
  }
  return lines.sublist(0, end);
}

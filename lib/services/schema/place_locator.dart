import 'package:flutter/foundation.dart';

import '../../models/parsed_notes.dart';
import '../../models/vault_schema.dart';
import 'line_patterns.dart';
import 'schema_parser.dart';

/// 原文裡的一個景點段落
class PlaceBlock {
  final String section;

  /// 在原文裡的位移；[end] 是最後一個非空白行的結尾（不含換行字元）
  final int start, end;

  /// `content.substring(start, end)`
  final String raw;

  /// 與 [SchemaParser] 解析出的項目相同
  final Map<String, dynamic> data;

  const PlaceBlock({
    required this.section,
    required this.start,
    required this.end,
    required this.raw,
    required this.data,
  });
}

/// 指向某個景點段落；檔案其他地方改了仍然對得上
class PlaceRef {
  final String section;
  final String raw;

  /// 同區塊中 [raw] 相同者的第幾個（從 0 起）
  final int occurrence;

  const PlaceRef({
    required this.section,
    required this.raw,
    required this.occurrence,
  });
}

/// 所有放景點的區塊裡的景點段落（依檔案順序）
List<PlaceBlock> findPlaceBlocks(String content, VaultSchema schema) {
  final headings = {
    for (final section in schema.placeList.sections)
      if (section.hasItems) section.heading,
  };
  final header = itemHeaderPattern(schema.placeItem);
  final parser = SchemaParser(schema);
  final blocks = <PlaceBlock>[];

  String? section;
  int? start;
  var end = 0;
  void commit() {
    final from = start;
    if (from == null) return;
    start = null;
    final raw = content.substring(from, end);
    final note =
        parser.parse(filePath: '', content: '## $section\n$raw')
            as LocationNote;
    blocks.add(
      PlaceBlock(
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

/// 找出解析結果等於 [data] 的段落；[occurrence] 是同區塊中 data 相同者的第幾個。
/// 找不到（內容變了，或畫面上的是兩段合併的結果）回傳 null。
PlaceRef? locatePlace({
  required String content,
  required VaultSchema schema,
  required String section,
  required Map<String, dynamic> data,
  int occurrence = 0,
}) {
  final inSection = [
    for (final block in findPlaceBlocks(content, schema))
      if (block.section == section) block,
  ];
  final target = inSection
      .where((b) => mapEquals(b.data, data))
      .skip(occurrence)
      .firstOrNull;
  if (target == null) return null;
  return PlaceRef(
    section: section,
    raw: target.raw,
    occurrence: inSection
        .takeWhile((b) => b != target)
        .where((b) => b.raw == target.raw)
        .length,
  );
}

/// 在最新內容裡找 [ref] 指的段落；原文已經不同就回傳 null
PlaceBlock? resolvePlace(String content, VaultSchema schema, PlaceRef ref) =>
    findPlaceBlocks(content, schema)
        .where((b) => b.section == ref.section && b.raw == ref.raw)
        .skip(ref.occurrence)
        .firstOrNull;

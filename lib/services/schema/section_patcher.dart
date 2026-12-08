import '../../models/vault_schema.dart';
import 'day_patcher.dart';
import 'line_patterns.dart';

/// 要改的文字區塊已經不在（標題或內容被改過）
class SectionNotFoundException implements Exception {
  const SectionNotFoundException();

  @override
  String toString() => '找不到這個區塊';
}

/// 原文裡的一個文字區塊：H2 標題行到下一個 H2 之前，不含結尾空行。
/// 放單日項目的區塊（如「📋 行程概要」）不算。
class TextSection {
  final String heading;

  /// 在原文裡的位移；[end] 是最後一個非空白行的結尾（不含換行字元）
  final int start, end;

  /// `content.substring(start, end)`
  final String raw;

  const TextSection({
    required this.heading,
    required this.start,
    required this.end,
    required this.raw,
  });
}

/// 區塊所屬的筆記種類；決定哪些 H2 放項目（不算文字區塊）
enum SectionNote { itinerary, placeList }

NoteSchema _noteSchema(VaultSchema schema, SectionNote note) => switch (note) {
  SectionNote.itinerary => schema.itinerary,
  SectionNote.placeList => schema.placeList,
};

/// 指向某個文字區塊；檔案其他地方改了仍然對得上
class SectionRef {
  final String heading;
  final String raw;

  /// 同標題中 [raw] 相同者的第幾個（從 0 起）
  final int occurrence;

  final SectionNote note;

  const SectionRef({
    required this.heading,
    required this.raw,
    required this.occurrence,
    this.note = SectionNote.itinerary,
  });
}

/// 所有文字區塊（依檔案順序）。第一個 H2 之前的文字不算區塊；
/// [note] 那種筆記放項目的區塊（行程的單日、景點清單的景點）也不算。
List<TextSection> findTextSections(
  String content,
  VaultSchema schema, {
  SectionNote note = SectionNote.itinerary,
}) {
  final itemHeadings = {
    for (final section in _noteSchema(schema, note).sections)
      if (section.hasItems) section.heading,
  };
  final sections = <TextSection>[];

  String? heading;
  int? start;
  var end = 0;
  void commit() {
    final from = start;
    final name = heading;
    start = null;
    if (from == null || name == null || itemHeadings.contains(name)) return;
    sections.add(
      TextSection(
        heading: name,
        start: from,
        end: end,
        raw: content.substring(from, end),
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
      heading = h2.group(1)!.trim();
      start = offset;
      end = offset + line.length;
    } else if (start != null && trimmed.isNotEmpty) {
      end = offset + line.length;
    }
    offset += rawLine.length + 1;
  }
  commit();
  return sections;
}

/// [heading] 在檔案裡出現幾次（同名區塊解析時會被合併，無法單獨編輯）
int countSections(
  String content,
  VaultSchema schema,
  String heading, {
  SectionNote note = SectionNote.itinerary,
}) => findTextSections(
  content,
  schema,
  note: note,
).where((s) => s.heading == heading).length;

/// 找出標題為 [heading] 的文字區塊；沒有回傳 null。
/// 同名出現多次時回傳第一個，由呼叫端用 [countSections] 決定能不能編輯。
SectionRef? locateSection({
  required String content,
  required VaultSchema schema,
  required String heading,
  SectionNote note = SectionNote.itinerary,
}) {
  final section = findTextSections(
    content,
    schema,
    note: note,
  ).where((s) => s.heading == heading).firstOrNull;
  if (section == null) return null;
  return SectionRef(
    heading: heading,
    raw: section.raw,
    occurrence: 0,
    note: note,
  );
}

/// 在最新內容裡找 [ref] 指的區塊；原文已經不同就回傳 null
TextSection? resolveSection(
  String content,
  VaultSchema schema,
  SectionRef ref,
) => findTextSections(content, schema, note: ref.note)
    .where((s) => s.heading == ref.heading && s.raw == ref.raw)
    .skip(ref.occurrence)
    .firstOrNull;

/// 標題行之後的內容，給編輯框當初始文字
String sectionBodyOf(TextSection section) => bodyAfterHeader(section.raw);

/// 把 [ref] 指的區塊標題行之後的內容換成 [body]，其餘字元不動，見 [replaceBodyAfterHeader]。
/// 找不到區塊時丟 [SectionNotFoundException]。
String updateSectionBody({
  required String content,
  required VaultSchema schema,
  required SectionRef ref,
  required String body,
}) {
  final section = resolveSection(content, schema, ref);
  if (section == null) throw const SectionNotFoundException();
  return replaceBodyAfterHeader(
    content: content,
    start: section.start,
    end: section.end,
    raw: section.raw,
    body: body,
  );
}

import '../../models/vault_schema.dart';
import 'day_body.dart';
import 'day_patcher.dart';
import 'day_time.dart';

/// 整理時發現原位置的那一行已經不是預覽時看到的（檔案被改過）
class TimeTidyChangedException implements Exception {
  const TimeTidyChangedException();

  @override
  String toString() => '行程內容已變更（可能被其他程式改過），請重新開啟整理';
}

/// 一行要整理的行首時間：寫法和標準格式（`HH:mm`，24 小時制、補零、半形冒號、
/// schema 的範圍分隔符號）不同
class TimeTidyChange {
  /// 所在的單日段落
  final DayRef day;

  /// 單日段落在原文裡的位置（套用時由後往前處理）
  final int dayStart;

  /// 單日標題行，給預覽顯示
  final String dayTitle;

  /// 最上層項目在該日內容裡的 block 編號
  final int blockIndex;

  /// 原文整行（不含換行字元），套用前用來確認沒被改過
  final String line;

  /// 行首時間原本的寫法與整理後的寫法
  final String before, after;

  /// 時間之後的內容，給預覽顯示
  final String rest;

  const TimeTidyChange({
    required this.day,
    required this.dayStart,
    required this.dayTitle,
    required this.blockIndex,
    required this.line,
    required this.before,
    required this.after,
    required this.rest,
  });
}

/// 標準寫法：`HH:mm`（24 小時制、補零、半形冒號），範圍的分隔用 [entryTime] 的
String canonicalTimeText(TimeRange range, EntryTimeSchema entryTime) =>
    formatTimeRange(range, separator: entryTime.separator);

/// 找出 [content] 裡行首時間寫法不是標準格式的項目。
///
/// 只看單日項目裡最上層的項目（時間軸也只認這些）；句子中間的時間、子項目、
/// 解析不出來的（例如 `9:00am`、`25:00`）不動。已經是標準格式的不列出，
/// 所以整理完再找一次就是空的（冪等）。
List<TimeTidyChange> findTimeTidies(String content, VaultSchema schema) {
  final found = <TimeTidyChange>[];
  final blocks = findDayBlocks(content, schema);
  for (final block in blocks) {
    final occurrence = blocks
        .takeWhile((b) => b != block)
        .where((b) => b.section == block.section && b.raw == block.raw)
        .length;
    final ref = DayRef(
      section: block.section,
      raw: block.raw,
      occurrence: occurrence,
    );
    final title = block.raw.split('\n').first.trim();
    final body = DayBody.parse(dayBodyOf(block));
    for (var i = 0; i < body.blocks.length; i++) {
      final item = body.blocks[i];
      if (!item.isItem || body.depthOf(i) != 0) continue;
      final entry = parseEntryTime(item.text);
      if (entry == null) continue;
      final before = item.text.substring(0, entry.timeEnd);
      final after = canonicalTimeText(entry.range, schema.dayItem.entryTime);
      if (before == after) continue;
      found.add(
        TimeTidyChange(
          day: ref,
          dayStart: block.start,
          dayTitle: title,
          blockIndex: i,
          line: item.lines.first,
          before: before,
          after: after,
          rest: item.body,
        ),
      );
    }
  }
  return found;
}

/// 把 [changes] 指的行首時間改成標準寫法，其餘字元不動。
///
/// 每一行都要確認原位置還是預覽時看到的那一行，否則丟 [TimeTidyChangedException]，
/// 什麼都不改。沒有要改的、或都已經是標準寫法，回傳原字串。
String applyTimeTidies({
  required String content,
  required VaultSchema schema,
  required List<TimeTidyChange> changes,
}) {
  if (changes.isEmpty) return content;

  final groups = <DayRef, List<TimeTidyChange>>{};
  for (final change in changes) {
    groups.putIfAbsent(change.day, () => []).add(change);
  }
  // 由後往前處理：前面的段落還沒動，「同樣內容的第幾個」才算得準
  final ordered = groups.values.toList()
    ..sort((a, b) => b.first.dayStart.compareTo(a.first.dayStart));

  var result = content;
  for (final group in ordered) {
    final ref = group.first.day;
    final block = resolveDay(result, schema, ref);
    if (block == null) throw const TimeTidyChangedException();
    var body = DayBody.parse(dayBodyOf(block));
    for (final change in group) {
      if (change.blockIndex >= body.blocks.length) {
        throw const TimeTidyChangedException();
      }
      final item = body.blocks[change.blockIndex];
      if (!item.isItem ||
          body.depthOf(change.blockIndex) != 0 ||
          item.lines.first != change.line ||
          !item.text.startsWith(change.before)) {
        throw const TimeTidyChangedException();
      }
      body = body.setItemText(
        change.blockIndex,
        '${change.after}${item.text.substring(change.before.length)}',
      );
    }
    result = updateDayBody(
      content: result,
      schema: schema,
      ref: ref,
      body: body.toText(),
    );
  }
  return result;
}

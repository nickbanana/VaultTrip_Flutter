import '../../models/vault_schema.dart';
import '../schema/day_body.dart';
import '../schema/day_patcher.dart';
import '../schema/section_patcher.dart';
import '../schema/shopping_list.dart';
import 'note_shopping.dart';

/// 行程筆記裡、可以搬進獨立代購清單筆記的一筆項目
class ShoppingMoveCandidate {
  /// 項目所在的行程筆記路徑與標題
  final String path;
  final String noteTitle;
  final ShoppingItem item;

  const ShoppingMoveCandidate(this.path, this.noteTitle, this.item);
}

/// 行程筆記裡代購區塊的最上層項目（含沒有核取方塊的舊寫法）；獨立的代購清單筆記裡的不算
List<ShoppingMoveCandidate> findMovableShopping(Iterable<NoteShopping> all) => [
  for (final s in all)
    if (!s.standalone)
      ShoppingMoveCandidate(s.note.filePath, s.note.title, s.item),
];

/// 獨立代購清單筆記的初始內容（只有標題與代購區塊標題）
String newShoppingNoteContent(VaultSchema schema, {String stem = '代購清單'}) {
  final heading = schema.itinerary.shoppingHeading;
  if (heading == null) throw const ShoppingSectionMissingException(null);
  return '# $stem\n\n## $heading\n';
}

/// 把 [items]（畫面上看到的項目）連同子行從 [content] 的代購區塊取出，其餘字元不動。
/// 每一筆都要確認原位置還是畫面上看到的那一行，否則丟 [ShoppingChangedException]。
/// 回傳新內容與取出的原文行（依原文順序，已去掉行尾的 `\r`）。
({String content, List<String> lines}) takeShoppingItems({
  required String content,
  required VaultSchema schema,
  required List<ShoppingItem> items,
}) {
  final heading = schema.itinerary.shoppingHeading;
  if (heading == null) throw const ShoppingSectionMissingException(null);
  final sections = findTextSections(
    content,
    schema,
  ).where((s) => s.heading == heading).toList();
  if (sections.length != 1) throw const ShoppingChangedException();
  final section = sections.single;
  var body = DayBody.parse(sectionBodyOf(section));
  final now = {for (final i in shoppingItemsOf(body)) i.index: i};
  final picked = [...items]..sort((a, b) => a.index.compareTo(b.index));
  final lines = <String>[];
  for (final item in picked) {
    final current = now[item.index];
    if (current == null || current.line.trim() != item.line.trim()) {
      throw const ShoppingChangedException();
    }
    final end = body.unitEnd(item.index);
    for (var i = item.index; i < end; i++) {
      for (final l in body.blocks[i].lines) {
        lines.add(l.endsWith('\r') ? l.substring(0, l.length - 1) : l);
      }
    }
  }
  // 由後往前刪，前面的編號不受影響
  for (final item in picked.reversed) {
    body = body.deleteUnit(item.index);
  }
  return (
    content: replaceBodyAfterHeader(
      content: content,
      start: section.start,
      end: section.end,
      raw: section.raw,
      body: body.toText(),
    ),
    lines: lines,
  );
}

/// 把 [lines] 加到 [content] 的代購區塊最後
String appendShoppingLines({
  required String content,
  required VaultSchema schema,
  required List<String> lines,
}) {
  if (lines.isEmpty) return content;
  final added = lines.join('\n');
  return updateShoppingSection(
    content: content,
    schema: schema,
    change: (body) {
      final existing = body.toText().trimRight();
      return DayBody.parse(existing.isEmpty ? added : '$existing\n$added');
    },
  );
}

/// 搬移的試算結果：各來源檔搬完後的內容，與目標檔搬完後的內容
class ShoppingMigrationPlan {
  final Map<String, String> sources;
  final String target;
  final int count;

  const ShoppingMigrationPlan(this.sources, this.target, this.count);
}

/// 在記憶體裡算一遍搬移：[moves] 搬進 [targetContent]（目標檔的目前內容；
/// 還沒有就傳 [newShoppingNoteContent]），[sourceContents] 是各來源檔（路徑 → 內容）。
/// 任何一筆對不上就丟 [ShoppingChangedException]，什麼都沒改。
ShoppingMigrationPlan planShoppingMigration({
  required VaultSchema schema,
  required List<ShoppingMoveCandidate> moves,
  required Map<String, String> sourceContents,
  required String targetContent,
}) {
  final byPath = <String, List<ShoppingItem>>{};
  for (final m in moves) {
    byPath.putIfAbsent(m.path, () => []).add(m.item);
  }
  final sources = <String, String>{};
  final lines = <String>[];
  for (final entry in byPath.entries) {
    final content = sourceContents[entry.key];
    if (content == null) throw const ShoppingChangedException();
    final taken = takeShoppingItems(
      content: content,
      schema: schema,
      items: entry.value,
    );
    sources[entry.key] = taken.content;
    lines.addAll(taken.lines);
  }
  return ShoppingMigrationPlan(
    sources,
    appendShoppingLines(content: targetContent, schema: schema, lines: lines),
    moves.length,
  );
}

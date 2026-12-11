import 'package:flutter/foundation.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/day_time.dart';

final RegExp _trailingPlace = RegExp(r'^([^\[\]]*?)\s*\[\[([^\[\]]+)\]\]$');
final RegExp _bulletPrefix = RegExp(r'^[-*+]\s+');

/// 項目內容（行首時間之後的文字）拆成標題與景點。
///
/// - 整行只有一個 wikilink：沒有標題，景點是它。
/// - 結尾是一個 wikilink、前面是不含括號的文字（`晚餐 [[某間拉麵店]]`）：標題 + 景點。
/// - 其他（連結在句子中間、有 Markdown 連結…）：整句是標題，沒有景點，不拆。
///
/// [place] 是 `[[` 與 `]]` 之間的文字。
({String title, String? place}) splitTitleAndPlace(String body) {
  final text = body.trim();
  final match = _trailingPlace.firstMatch(text);
  if (match == null) return (title: text, place: null);
  return (title: match.group(1)!.trim(), place: match.group(2)!.trim());
}

/// 單項目編輯頁的內容：景點、標題、時間、說明（子項目）
@immutable
class ItemDraft {
  /// `[[` 與 `]]` 之間的文字；沒有景點為 null
  final String? place;
  final String title;

  /// null 是全日（沒有時間）
  final TimeRange? time;

  /// 說明：一行一點，行首空白代表更深一層
  final String details;

  const ItemDraft({this.place, this.title = '', this.time, this.details = ''});

  /// 標題與景點至少要有一個才能儲存
  bool get isEmpty => place == null && title.trim().isEmpty;

  /// 寫進檔案的項目內容（行首時間之後）：`[[景點]]`、`標題 [[景點]]` 或 `標題`
  String get bodyText {
    final t = title.trim().replaceAll(RegExp(r'[\r\n]+'), ' ');
    final p = place;
    if (p == null) return t;
    return t.isEmpty ? '[[$p]]' : '$t [[$p]]';
  }

  ItemDraft copyWith({
    Object? place = _keep,
    String? title,
    Object? time = _keep,
    String? details,
  }) => ItemDraft(
    place: identical(place, _keep) ? this.place : place as String?,
    title: title ?? this.title,
    time: identical(time, _keep) ? this.time : time as TimeRange?,
    details: details ?? this.details,
  );

  @override
  bool operator ==(Object other) =>
      other is ItemDraft &&
      other.place == place &&
      other.title == title &&
      other.time == time &&
      other.details == details;

  @override
  int get hashCode => Object.hash(place, title, time, details);
}

const Object _keep = Object();

int _width(String indent) =>
    indent.split('').fold(0, (sum, c) => sum + (c == '\t' ? 4 : 1));

/// 從 [index] 的項目讀出編輯頁的內容。子項目依相對縮排排成說明，每深一層多兩個空白。
ItemDraft draftFromItem(DayBody body, int index) {
  final head = body.blocks[index];
  final split = splitTitleAndPlace(head.body);
  final end = body.unitEnd(index);
  final lines = <String>[];
  final stack = <int>[];
  for (var i = index + 1; i < end; i++) {
    final child = body.blocks[i];
    final w = _width(child.indent);
    while (stack.isNotEmpty && stack.last > w) {
      stack.removeLast();
    }
    if (stack.isEmpty || stack.last < w) stack.add(w);
    lines.add('${'  ' * (stack.length - 1)}${child.text}');
  }
  return ItemDraft(
    place: split.place,
    title: split.title,
    time: head.time,
    details: lines.join('\n'),
  );
}

/// 把說明正規化：每行去掉前導的 bullet 符號，行首空白換算成層級（Tab 算 4 格）。
/// 層級只看「比上一行多或少」，一次最多深一層，所以多打一個空白也是下一層；空行略過。
List<({int level, String text})> normalizeDetails(String details) {
  final result = <({int level, String text})>[];
  final stack = <int>[];
  for (final raw in details.split(RegExp(r'\r?\n'))) {
    if (raw.trim().isEmpty) continue;
    final lead = raw.substring(0, raw.length - raw.trimLeft().length);
    final text = raw.trim().replaceFirst(_bulletPrefix, '').trim();
    if (text.isEmpty) continue;
    final w = _width(lead);
    while (stack.isNotEmpty && stack.last > w) {
      stack.removeLast();
    }
    if (stack.isEmpty || stack.last < w) stack.add(w);
    result.add((level: stack.length - 1, text: text));
  }
  return result;
}

/// 把 [draft] 寫回 [index] 的項目（時間、內容、子項目），其他項目與沒有改的部分逐字不變。
/// [original] 是開啟時的內容：沒改的欄位不動（連子項目原本的寫法都保留）。
DayBody applyItemDraft(
  DayBody body,
  int index,
  ItemDraft draft, {
  ItemDraft? original,
  EntryTimeSchema entryTime = EntryTimeSchema.defaults,
}) {
  var result = body;
  final head = body.blocks[index];
  if (original == null ||
      draft.bodyText != original.bodyText ||
      draft.place != original.place ||
      draft.title != original.title) {
    result = result.setItemBody(index, draft.bodyText);
  }
  result = result.setTime(index, draft.time, entryTime: entryTime);
  if (original == null || draft.details != original.details) {
    final unit = result.indentUnit;
    final marker = head.marker;
    result = result.replaceChildren(index, [
      for (final line in normalizeDetails(draft.details))
        '${head.indent}${unit * (line.level + 1)}$marker${line.text}',
    ]);
  }
  return result;
}

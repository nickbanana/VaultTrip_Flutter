import '../../models/vault_schema.dart';
import '../wikilink/wikilink_resolver.dart';
import 'day_body.dart';
import 'day_patcher.dart';
import 'section_patcher.dart';
import 'stay_list.dart';

final RegExp _checkbox = RegExp(r'^\[[ xX]\][ \t]+');

/// 把住宿那一行的文字 [text] 連到 [wikilink]（`[[景點-東京#示範飯店|示範飯店]]`）指的景點。
/// 原本的文字留著當顯示名稱；已經有 wikilink（指不到景點）就只換掉它的目標；
/// 有網址時文字不能放進連結裡，連結加在前面。
String linkStayText(String text, String wikilink) {
  final target = _targetOf(wikilink);
  final old = wikilinkPattern.firstMatch(text);
  if (old != null) {
    final inner = old.group(1)!;
    final bar = inner.indexOf('|');
    final label = bar >= 0 ? inner.substring(bar + 1) : inner.split('#').last;
    return text.replaceRange(old.start, old.end, '[[$target|$label]]');
  }
  final prefix = _checkbox.stringMatch(text) ?? '';
  final name = text.substring(prefix.length).trim();
  if (hasLink(name)) return '$prefix$wikilink $name';
  // `|`、`[`、`]` 在連結裡有特殊意義
  final label = name.replaceAll(RegExp(r'[|\[\]]'), ' ').trim();
  return '$prefix[[$target|$label]]';
}

/// `[[檔名#景點|名稱]]` 裡的 `檔名#景點`
String _targetOf(String wikilink) =>
    wikilinkPattern.firstMatch(wikilink)!.group(1)!.split('|').first;

/// 把住宿區塊裡文字是 [text] 的住宿改成 [replacement]，其餘字元不動。
/// 寫法完全相同的（同一間分兩段住）一起改；一行都沒有就丟 [SectionNotFoundException]。
String replaceStayText({
  required String content,
  required VaultSchema schema,
  required String text,
  required String replacement,
}) {
  final heading = schema.itinerary.stayHeading;
  var result = content;
  var changed = false;
  // 從後面改起，前面區塊的位移才不會變
  for (final section in findTextSections(content, schema).reversed) {
    if (section.heading != heading) continue;
    final body = DayBody.parse(sectionBodyOf(section));
    var found = false;
    final lines = <String>[...body.preamble];
    for (final (i, block) in body.blocks.indexed) {
      final match =
          block.isItem && body.depthOf(i) == 0 && block.text.trim() == text;
      found |= match;
      lines
        ..addAll(
          match ? ['${block.indent}${block.marker}$replacement'] : block.lines,
        )
        ..addAll(block.gap);
    }
    if (!found) continue;
    changed = true;
    result = replaceBodyAfterHeader(
      content: result,
      start: section.start,
      end: section.end,
      raw: section.raw,
      body: lines.join('\n'),
    );
  }
  if (!changed) throw const SectionNotFoundException();
  return result;
}

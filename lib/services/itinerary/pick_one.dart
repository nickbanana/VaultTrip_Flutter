import 'package:flutter/foundation.dart';

import '../../models/parsed_notes.dart';
import '../../models/vault_schema.dart';
import '../../providers/wikilink_index_provider.dart';
import '../../widgets/itinerary/itinerary_calendar.dart'
    show CalendarDay, collectCalendarDays;
import '../schema/day_body.dart';
import '../schema/day_timeline.dart';
import '../wikilink/wikilink_resolver.dart';
import 'day_places.dart';
import 'reschedule.dart';

/// 標記同一件事寫在好幾天、只會去其中一天的說明字樣（不放進 schema）
const String pickOneMark = '擇一';

/// 這一項的第一層說明有沒有寫「擇一」
bool isPickOne(DayBody body, int index) =>
    detailsMention(body, index, pickOneMark);

/// 別天的同一項
@immutable
class PickOneMatch {
  final CalendarDay day;

  /// 在那天 [DayBody.blocks] 的 index
  final int index;

  /// 那一行的原文，寫入前用來確認內容沒變
  final List<String> lines;

  const PickOneMatch(this.day, this.index, this.lines);
}

/// 找出別天和 [body] 第 [index] 項同一件事、也寫了「擇一」的項目，依日期排序。
///
/// 同一件事是指連到同樣的景點；沒有連到景點的比標題。只看景點會誤判（住宿每天都寫、
/// 同一個景點去兩次都很常見），所以兩邊都一定要寫「擇一」。
List<PickOneMatch> findPickOne({
  required List<ParsedNote> notes,
  required VaultSchema schema,
  required VaultLinkIndex linkIndex,
  required DayBody body,
  required int index,
  required String sourcePath,
  required bool Function(CalendarDay day) isCurrent,
}) {
  if (!isPickOne(body, index)) return const [];
  final lookup = buildPlaceLookup(
    notes: notes,
    schema: schema,
    index: linkIndex,
  );

  String? subjectOf(DayBody body, int index, String path) {
    final text = body.blocks[index].body;
    final places = {
      for (final m in wikilinkPattern.allMatches(text))
        ?lookup(parseLinktext(m.group(1)!), sourcePath: path)?.identity,
    };
    if (places.isNotEmpty) return (places.toList()..sort()).join('\n');
    final title = plainEventTitle(text);
    return title.isEmpty ? null : '標題：$title';
  }

  final subject = subjectOf(body, index, sourcePath);
  if (subject == null) return const [];
  return [
    for (final day in collectCalendarDays(
      notes.whereType<ItineraryNote>(),
      schema,
    ))
      if (day.editable && !isCurrent(day))
        if (DayBody.parse(day.view.content ?? '') case final other)
          for (final i in _itemsOf(other))
            if (isPickOne(other, i) &&
                subjectOf(other, i, day.note.filePath) == subject)
              PickOneMatch(day, i, other.blocks[i].lines),
  ];
}

/// 行程項目：最上層的，加上方案底下那一層的（說明與備案不算）
Iterable<int> _itemsOf(DayBody body) {
  Iterable<int> within(int from, int to) sync* {
    for (var i = from; i < to; i = body.unitEnd(i)) {
      if (!body.blocks[i].isItem) continue;
      if (body.isPlanLine(i)) {
        yield* within(i + 1, body.unitEnd(i));
      } else {
        yield i;
      }
    }
  }

  return within(0, body.blocks.length);
}

import 'package:flutter/foundation.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/services/itinerary/departure_todo.dart';
import 'package:vault_trip/services/itinerary/expenses.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/day_patcher.dart';
import 'package:vault_trip/services/schema/day_time.dart';
import 'package:vault_trip/services/schema/day_timeline.dart';
import 'package:vault_trip/services/schema/item_draft.dart';
import 'package:vault_trip/services/schema/section_patcher.dart';
import 'package:vault_trip/services/schema/todo_list.dart';

/// 指向某個行程筆記裡某一天的一個項目（單位）
@immutable
class UnitRef {
  final DayRef day;
  final int index;
  final DateTime? date;

  const UnitRef({required this.day, required this.index, required this.date});
}

/// 面板要顯示的摘要
@immutable
class UnitSummary {
  /// 項目名稱（[plainEventTitle] 的結果）
  final String title;
  final TimeRange? time;

  /// 底下的非空白行數，不含 [expenseCount]
  final int detailCount;

  /// [expensesOfBody] 計入合計的花費筆數
  final int expenseCount;
  final Todo? departure;
  final bool unmatchedDeparture;

  const UnitSummary({
    required this.title,
    required this.time,
    required this.detailCount,
    required this.expenseCount,
    required this.departure,
    required this.unmatchedDeparture,
  });
}

/// 從來源取出的單位；[departure] 是已改好日期的待辦原文行，沒有為 null
@immutable
class TakenUnit {
  final List<String> lines;
  final List<String>? departure;

  const TakenUnit({required this.lines, this.departure});
}

/// 筆記裡唯一的待辦區塊；沒有、或有兩個以上（分不出是哪個）為 null
TextSection? uniqueTodoSection(String content, VaultSchema schema) {
  final heading = schema.itinerary.todoHeading;
  if (heading == null) return null;
  final sections = findTextSections(
    content,
    schema,
  ).where((s) => s.heading == heading).toList();
  return sections.length == 1 ? sections.single : null;
}

/// 第一層說明有沒有寫 [mark]；備案那行說的是備案，不算
bool detailsMention(DayBody body, int index, String mark) {
  final alternatives = {for (final a in body.alternativesOf(index)) a.index};
  final end = body.unitEnd(index);
  for (var i = index + 1; i < end; i = body.unitEnd(i)) {
    if (!alternatives.contains(i) && body.blocks[i].text.contains(mark)) {
      return true;
    }
  }
  return false;
}

(DayBlock, DayBody) _resolveUnit(
  String content,
  VaultSchema schema,
  UnitRef source,
) {
  final block = resolveDay(content, schema, source.day);
  if (block == null) throw const DayNotFoundException();
  final body = DayBody.parse(dayBodyOf(block));
  if (source.index < 0 ||
      source.index >= body.blocks.length ||
      !body.blocks[source.index].isItem) {
    throw const DayNotFoundException();
  }
  return (block, body);
}

/// 讀取項目摘要給面板顯示；找不到段落或項目時丟 [DayNotFoundException]。
UnitSummary summarizeUnit({
  required String content,
  required VaultSchema schema,
  required UnitRef source,
}) {
  final (_, body) = _resolveUnit(content, schema, source);
  final head = body.blocks[source.index];
  final end = body.attachedEnd(source.index);
  final countedExpenses = {
    for (final group in expensesOfBody(body, schema.dayItem.expenses).groups)
      for (final entry in group.entries)
        if (entry.blockIndex >= source.index && entry.blockIndex < end)
          entry.blockIndex,
  };
  final detailCount =
      body.unitLines(source.index).where((l) => l.trim().isNotEmpty).length -
      1 -
      countedExpenses.length;
  final todoSection = uniqueTodoSection(content, schema);
  final dep = todoSection == null
      ? (match: null, unmatched: false)
      : findDeparture(
          DayBody.parse(sectionBodyOf(todoSection)),
          title: draftFromItem(body, source.index).bodyText,
          date: source.date,
        );
  return UnitSummary(
    title: plainEventTitle(head.body),
    time: head.time,
    detailCount: detailCount,
    expenseCount: countedExpenses.length,
    departure: dep.match,
    unmatchedDeparture: dep.unmatched,
  );
}

/// 從來源拿掉一個單位。
///
/// [departureTo] 為 null 時，對得上的出門提醒直接刪除（[TakenUnit.departure] 為 null）；
/// [keepTime] 為 false 時 [TakenUnit.lines] 的行首時間拿掉，提醒一律刪除。
({String content, TakenUnit unit}) takeUnit({
  required String content,
  required VaultSchema schema,
  required UnitRef source,
  bool keepTime = true,
  DateTime? departureTo,
}) {
  final (block, body) = _resolveUnit(content, schema, source);
  final title = draftFromItem(body, source.index).bodyText;
  final forTake = keepTime
      ? body
      : body.setTime(source.index, null, entryTime: schema.dayItem.entryTime);
  final lines = forTake.unitLines(source.index);
  var updated = replaceBodyAfterHeader(
    content: content,
    start: block.start,
    end: block.end,
    raw: block.raw,
    body: body.removeUnit(source.index).toText(),
  );

  List<String>? departure;
  final todoSection = uniqueTodoSection(updated, schema);
  if (todoSection != null) {
    final todos = DayBody.parse(sectionBodyOf(todoSection));
    final dep = findDeparture(todos, title: title, date: source.date);
    if (dep.match != null) {
      if (keepTime && departureTo != null && source.date != null) {
        final shifted = moveDeparture(
          todos,
          dep.match!.index,
          from: source.date!,
          to: departureTo,
        );
        departure = shifted.unitLines(dep.match!.index);
      }
      updated = replaceBodyAfterHeader(
        content: updated,
        start: todoSection.start,
        end: todoSection.end,
        raw: todoSection.raw,
        body: todos.removeUnit(dep.match!.index).toText(),
      );
    }
  }
  return (
    content: updated,
    unit: TakenUnit(lines: lines, departure: departure),
  );
}

/// 從一個檔案一次拿掉好幾項（可以在同一天），對得上的出門提醒也刪掉。
/// 任何一項所在的那天已經不同就丟 [DayNotFoundException]。
String dropUnitsInFile({
  required String content,
  required VaultSchema schema,
  required List<UnitRef> units,
}) {
  final found = [
    for (final unit in units)
      if (_resolveUnit(content, schema, unit) case (final block, final body))
        (unit: unit, block: block, body: body),
  ];
  // 從檔案後面往前改，前面的位置才不會跑掉；同一天的幾項一次改完
  final starts = {for (final f in found) f.block.start}.toList()
    ..sort((a, b) => b.compareTo(a));
  var updated = content;
  for (final start in starts) {
    final sameDay = found.where((f) => f.block.start == start).toList()
      ..sort((a, b) => b.unit.index.compareTo(a.unit.index));
    final block = sameDay.first.block;
    updated = replaceBodyAfterHeader(
      content: updated,
      start: block.start,
      end: block.end,
      raw: block.raw,
      body: sameDay
          .fold(sameDay.first.body, (b, f) => b.removeUnit(f.unit.index))
          .toText(),
    );
  }

  final section = uniqueTodoSection(updated, schema);
  if (section == null) return updated;
  final before = DayBody.parse(sectionBodyOf(section));
  var todos = before;
  for (final f in found) {
    final match = findDeparture(
      todos,
      title: draftFromItem(f.body, f.unit.index).bodyText,
      date: f.unit.date,
    ).match;
    if (match != null) todos = todos.removeUnit(match.index);
  }
  if (identical(todos, before)) return updated;
  return replaceBodyAfterHeader(
    content: updated,
    start: section.start,
    end: section.end,
    raw: section.raw,
    body: todos.toText(),
  );
}

/// 把取出的單位放進目標那天（位置用 [DayBody.insertionIndex]），
/// 並把出門提醒加進待辦區塊（沒有待辦區塊就建立）。
String putUnit({
  required String content,
  required VaultSchema schema,
  required DayRef day,
  required TakenUnit unit,
}) {
  final block = resolveDay(content, schema, day);
  if (block == null) throw const DayNotFoundException();
  final body = DayBody.parse(dayBodyOf(block));
  final unitBlocks = DayBody.parse(unit.lines.join('\n')).blocks;
  final time = unitBlocks.isEmpty ? null : unitBlocks.first.time;
  final inserted = body.placeUnit(time, unit.lines);
  var updated = replaceBodyAfterHeader(
    content: content,
    start: block.start,
    end: block.end,
    raw: block.raw,
    body: inserted.toText(),
  );
  final dep = unit.departure;
  if (dep != null && dep.isNotEmpty && schema.itinerary.todoHeading != null) {
    updated = updateTodoSection(
      content: updated,
      schema: schema,
      create: true,
      change: (todos) => todos.insertUnit(todos.blocks.length, dep),
    );
  }
  return updated;
}

/// 同一個檔案內移到別天：一次算完兩天的變更，出門提醒在原位置改日期（或拿掉時間時刪除），不搬動。
String moveUnitInFile({
  required String content,
  required VaultSchema schema,
  required UnitRef source,
  required DayRef target,
  required DateTime targetDate,
  bool keepTime = true,
}) {
  final (sourceBlock, sourceBody) = _resolveUnit(content, schema, source);
  final targetBlock = resolveDay(content, schema, target);
  if (targetBlock == null) throw const DayNotFoundException();
  final title = draftFromItem(sourceBody, source.index).bodyText;
  final forTake = keepTime
      ? sourceBody
      : sourceBody.setTime(
          source.index,
          null,
          entryTime: schema.dayItem.entryTime,
        );
  final lines = forTake.unitLines(source.index);
  final unitTime = keepTime ? sourceBody.blocks[source.index].time : null;

  var updated = content;
  if (sourceBlock.start == targetBlock.start) {
    final removed = sourceBody.removeUnit(source.index);
    final inserted = removed.placeUnit(unitTime, lines);
    updated = replaceBodyAfterHeader(
      content: updated,
      start: sourceBlock.start,
      end: sourceBlock.end,
      raw: sourceBlock.raw,
      body: inserted.toText(),
    );
  } else {
    final targetBody = DayBody.parse(dayBodyOf(targetBlock));
    final edits = [
      (block: sourceBlock, body: sourceBody.removeUnit(source.index).toText()),
      (
        block: targetBlock,
        body: targetBody.placeUnit(unitTime, lines).toText(),
      ),
    ]..sort((a, b) => b.block.start.compareTo(a.block.start));
    for (final edit in edits) {
      updated = replaceBodyAfterHeader(
        content: updated,
        start: edit.block.start,
        end: edit.block.end,
        raw: edit.block.raw,
        body: edit.body,
      );
    }
  }

  final todoSection = uniqueTodoSection(updated, schema);
  if (todoSection != null) {
    final todos = DayBody.parse(sectionBodyOf(todoSection));
    final dep = findDeparture(todos, title: title, date: source.date);
    if (dep.match != null) {
      final DayBody nextTodos;
      if (keepTime && source.date != null) {
        nextTodos = moveDeparture(
          todos,
          dep.match!.index,
          from: source.date!,
          to: targetDate,
        );
      } else {
        nextTodos = todos.removeUnit(dep.match!.index);
      }
      updated = replaceBodyAfterHeader(
        content: updated,
        start: todoSection.start,
        end: todoSection.end,
        raw: todoSection.raw,
        body: nextTodos.toText(),
      );
    }
  }
  return updated;
}

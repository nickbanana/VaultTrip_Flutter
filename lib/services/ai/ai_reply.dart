import 'package:flutter/foundation.dart';

import 'ai_export.dart' show aiDayTitle;
import 'ai_link.dart';
import 'ai_mask.dart';
import 'ai_segment.dart';

/// 段落指的是哪一份資料
@immutable
sealed class AiTarget {
  const AiTarget();
}

class AiDayTarget extends AiTarget {
  final DateTime date;
  const AiDayTarget(this.date);
}

/// 行程筆記（或代購清單、景點清單）的一個文字區塊
class AiSectionTarget extends AiTarget {
  /// 去掉 `.md` 的路徑
  final String note;
  final String heading;
  const AiSectionTarget(this.note, this.heading);
}

class AiPlaceTarget extends AiTarget {
  final String list, name;
  const AiPlaceTarget(this.list, this.name);
}

class AiWishTarget extends AiTarget {
  final String name;
  const AiWishTarget(this.name);
}

/// AI 回傳的一段
@immutable
class AiReplySegment {
  /// 段落名稱原文，例如 `day/2027-02-20`
  final String name;

  /// 看不懂段落名稱為 null
  final AiTarget? target;

  /// AI 照抄的版本碼；沒寫、寫壞或是新增的為 null
  final String? version;

  /// 標了 `new`：新增的內容
  final bool isNew;

  /// 內容（換行是 `\n`，去掉頭尾空行與程式碼區塊的框線）
  final String body;

  /// 這一段本身就不能用的原因
  final String? problem;

  const AiReplySegment({
    required this.name,
    required this.target,
    required this.version,
    required this.isNew,
    required this.body,
    this.problem,
  });
}

/// `day/2027-02-20 v=3f9a1c07`、`wish/名稱 new`
final RegExp _header = RegExp(r'^(.*?)(?:\s+(new|v=\S*))?$');
final RegExp _version = RegExp(r'^v=([0-9a-f]{8})$');
final RegExp _fence = RegExp(r'^\s*```');

/// 標記行 `@@蕉遊 …` 後面的文字；不是標記行為 null
String? _markOf(String line) {
  final text = line.trim();
  return text.startsWith('$aiSegmentMark ')
      ? text.substring(aiSegmentMark.length + 1).trim()
      : null;
}

AiTarget? _parseTarget(String name) {
  final at = name.indexOf('/');
  if (at == -1) return null;
  final rest = name.substring(at + 1);
  (String, String)? pair() {
    final hash = rest.indexOf('#');
    return hash <= 0 || hash == rest.length - 1
        ? null
        : (rest.substring(0, hash), rest.substring(hash + 1));
  }

  switch (name.substring(0, at)) {
    case 'day':
      final date = parseAiDate(rest);
      return date == null ? null : AiDayTarget(date);
    case 'section':
      final p = pair();
      return p == null ? null : AiSectionTarget(p.$1, p.$2);
    case 'place':
      final p = pair();
      return p == null ? null : AiPlaceTarget(p.$1, p.$2);
    case 'wish':
      return rest.isEmpty ? null : AiWishTarget(rest);
  }
  return null;
}

/// 去掉頭尾空行；[unwrap] 時，整段被程式碼區塊包住就去掉框線
String _cleanBody(List<String> lines, {required bool unwrap}) {
  List<String> trim(List<String> list) {
    var from = 0, to = list.length;
    while (from < to && list[from].trim().isEmpty) {
      from++;
    }
    while (to > from && list[to - 1].trim().isEmpty) {
      to--;
    }
    return list.sublist(from, to);
  }

  var body = trim(lines);
  if (unwrap &&
      body.length >= 2 &&
      _fence.hasMatch(body.first) &&
      _fence.hasMatch(body.last)) {
    body = trim(body.sublist(1, body.length - 1));
  }
  return body.join('\n');
}

/// [text] 裡有沒有 AI 回傳的段落
bool hasAiReply(String text) => text.split('\n').any((line) {
  final mark = _markOf(line);
  return mark != null && mark != 'end';
});

/// 取出 AI 回覆裡的所有段落；段落以外的聊天文字、參考內容都略過
List<AiReplySegment> parseAiReply(String text) =>
    markDuplicates(parseAiReplyParts(text));

/// 同 [parseAiReply]，但還沒標出重複的段落
List<AiReplySegment> parseAiReplyParts(String text) {
  final found = <({String mark, List<String> lines, bool complete})>[];
  String? open;
  var lines = <String>[];
  void close({required bool complete}) {
    if (open != null) {
      found.add((mark: open!, lines: lines, complete: complete));
    }
    open = null;
    lines = [];
  }

  // 單獨的 CR 也算換行，否則可以夾帶檢查不到的標題
  for (final line in text.replaceAll(RegExp(r'\r\n?'), '\n').split('\n')) {
    final mark = _markOf(line);
    if (mark == 'end') {
      close(complete: true);
    } else if (mark != null) {
      close(complete: false);
      open = mark;
    } else if (open != null) {
      lines.add(line);
    }
  }
  close(complete: false);

  final parsed = [
    for (final f in found) (f: f, m: _header.firstMatch(f.mark)!),
  ];
  return [
    for (final (:f, :m) in parsed)
      AiReplySegment(
        name: m.group(1)!,
        target: _parseTarget(m.group(1)!),
        version: _version.firstMatch(m.group(2) ?? '')?.group(1),
        isNew: m.group(2) == 'new' || m.group(2) == 'v=new',
        // 待選行程是自由文字，頭尾的程式碼區塊可能是它自己的
        body: _cleanBody(
          f.lines,
          unwrap: _parseTarget(m.group(1)!) is! AiWishTarget,
        ),
        problem: !f.complete
            ? '內容不完整：少了「$aiSegmentMark end」，請 AI 重新輸出這一段'
            : _parseTarget(m.group(1)!) == null
            ? '看不懂的段落名稱'
            : null,
      ),
  ];
}

/// 每一段的代號，用來記住移除過哪些。名稱、版本、內容都相同才算同一段；
/// 一模一樣的段落再用第幾個分辨。
List<String> aiSegmentKeys(List<AiReplySegment> segments) {
  final seen = <String, int>{};
  return [
    for (final s in segments)
      if ('${s.name}\n${s.isNew ? 'new' : s.version}\n${s.body}'
          case final text)
        if ('${aiVersion(text)}-${text.length}' case final hash)
          '$hash-${seen.update(hash, (n) => n + 1, ifAbsent: () => 0)}',
  ];
}

/// 把同名的段落標成不能用。使用者移除其中一個之後要重新判斷，所以和解析分開。
List<AiReplySegment> markDuplicates(List<AiReplySegment> segments) => [
  for (final s in segments)
    s.problem == null && segments.where((o) => o.name == s.name).length > 1
        ? AiReplySegment(
            name: s.name,
            target: s.target,
            version: s.version,
            isNew: s.isNew,
            body: s.body,
            problem: '同一段重複出現，分不出要用哪一個；移除不要的就可以套用',
          )
        : s,
];

/// 已移除清單上每一段的名稱。[detail] 只在同名的有兩段以上時才有，用來分辨：
/// 不同筆記就寫筆記名稱，否則是內容第一個不同的地方，一模一樣就寫第幾個。
/// 訂房代碼與委託人都不顯示。
List<({String title, String? detail})> aiSegmentLabels(
  List<AiReplySegment> segments,
) {
  String shown(String text) =>
      maskFields(text, hideBookingCodes: true, hideClients: true).text;
  String titleOf(AiReplySegment s) => shown(switch (s.target) {
    AiDayTarget(:final date) => aiDayTitle(date),
    AiSectionTarget(:final heading) => heading,
    AiPlaceTarget(:final name) => name,
    AiWishTarget(:final name) => name,
    null => s.name,
  });
  String? noteOf(AiReplySegment s) => switch (s.target) {
    AiSectionTarget(:final note) => note,
    AiPlaceTarget(:final list) => list,
    _ => null,
  };
  List<String> linesOf(AiReplySegment s) => [
    for (final line in s.body.split('\n'))
      if (line.trim().isNotEmpty) line.trim(),
  ];

  final titles = [for (final s in segments) titleOf(s)];
  return [
    for (final (i, s) in segments.indexed)
      (
        title: titles[i],
        detail: () {
          final others = [
            for (final (j, o) in segments.indexed)
              if (j != i && titles[j] == titles[i]) o,
          ];
          if (others.isEmpty) return null;
          final note = noteOf(s);
          if (note != null && others.every((o) => noteOf(o) != note)) {
            return shown(note);
          }
          final same = others.where((o) => noteOf(o) == note);
          final unique = linesOf(s)
              .where((line) => same.any((o) => !linesOf(o).contains(line)))
              .firstOrNull;
          if (unique != null) return shown(unique);
          return '第 ${titles.take(i + 1).where((t) => t == titles[i]).length} 個';
        }(),
      ),
  ];
}

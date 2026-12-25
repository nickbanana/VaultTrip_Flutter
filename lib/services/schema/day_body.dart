import 'package:flutter/foundation.dart';

import '../../models/vault_schema.dart';
import 'day_time.dart';

/// block 的種類：一行 bullet 項目，或看不懂、原樣保留的原文
enum DayBlockKind { item, raw }

final RegExp _bullet = RegExp(r'^([ \t]*)([-*+][ \t]+)(.*)$');
final RegExp _wholeWikilink = RegExp(r'^\[\[([^\[\]]+)\]\]$');

/// 備案子項目的開頭：`備案 `、`備案：`。「備案班次」這種詞不算。
final RegExp _alternativePrefix = RegExp(r'^備案(?:[:：]\s*|\s+|$)');

/// 方案標頭（接在 bullet 之後的文字）：`[x] Plan A（條件）：標題`。
/// 代號是一個字母加最多兩位數字；後面要接冒號、空白或行尾，所以 `Planning` 不算。
final RegExp _planHead = RegExp(
  r'^(?:\[([ xX])\][ \t]+)?'
  r'plan[ \t]*'
  r'([A-Za-z][0-9]{0,2})'
  r'(?:[（(]([^）)]*)[）)])?'
  r'(?:[:：][ \t]*|[ \t]+|$)',
  caseSensitive: false,
);

/// 縮排寬度；tab 算 4（與 Obsidian 預設相同）
int _width(String indent) =>
    indent.split('').fold(0, (sum, c) => sum + (c == '\t' ? 4 : 1));

/// 項目的一個備案（直接子項目 `備案 13:24-15:49 名稱`），例如同一段路的另一班車
@immutable
class DayAlternative {
  /// 在 [DayBody.blocks] 的 index
  final int index;

  /// 沒有寫時間為 null
  final TimeRange? time;

  /// 拿掉「備案」與時間之後的文字
  final String title;

  const DayAlternative(this.index, this.time, this.title);
}

/// 方案是否已採用
enum PlanStatus { open, adopted }

/// 單日內容裡的一個方案（最上層的 `Plan A（條件）：標題`，或它底下的子方案 `Plan B1：`）
@immutable
class DayPlan {
  /// 方案那一行在 [DayBody.blocks] 的 index
  final int index;

  /// 代號，轉成大寫：`A`、`B1`
  final String id;

  /// 括號裡的條件文字；沒有寫為 null
  final String? condition;

  /// 拿掉核取方塊、Plan、代號與條件之後的文字
  final String title;
  final PlanStatus status;

  /// 子方案（只有最上層方案有，只認一層）
  final List<DayPlan> subPlans;

  const DayPlan({
    required this.index,
    required this.id,
    required this.condition,
    required this.title,
    required this.status,
    this.subPlans = const [],
  });

  bool get adopted => status == PlanStatus.adopted;
}

/// 一天的方案結構：最上層方案與共用項目
@immutable
class DayPlans {
  final List<DayPlan> plans;

  /// 共用項目（最上層、不是方案的單位）第一個 block 的 index
  final List<int> sharedIndexes;

  const DayPlans(this.plans, this.sharedIndexes);
}

/// 選定方案後的單日檢視：共用項目加上選到的方案內容（拿掉方案那一層縮排），
/// 排成一份新的 [DayBody] 給時間軸畫；[origin] 把檢視裡的 block index 對回原本的 index。
@immutable
class PlanView {
  final DayBody body;

  /// 檢視的第 i 個 block 在原本 [DayBody.blocks] 的 index
  final List<int> origin;

  const PlanView(this.body, this.origin);
}

/// 單日內容裡的一個 block
@immutable
class DayBodyBlock {
  /// 在 [DayBody] 內不變的編號；UI 用來保留輸入框狀態
  final int id;
  final DayBlockKind kind;

  /// 原文的行（沒有換行字元）。項目只有一行。
  final List<String> lines;

  /// 緊接在後面的空行（原文），整份內容接回時原樣輸出
  final List<String> gap;

  const DayBodyBlock._({
    required this.id,
    required this.kind,
    required this.lines,
    required this.gap,
  });

  bool get isItem => kind == DayBlockKind.item;

  RegExpMatch get _parts => _bullet.firstMatch(lines.first)!;

  /// 項目的行首縮排
  String get indent => isItem ? _parts.group(1)! : '';

  /// 項目的 bullet 符號與其後的空白，例如 `- `
  String get marker => isItem ? _parts.group(2)! : '';

  /// 項目 bullet 之後的文字；原文 block 為空字串
  String get text => isItem ? _parts.group(3)! : '';

  EntryTime? get _entryTime => isItem ? parseEntryTime(text) : null;

  /// 項目行首的時間（`- 09:00-10:30 內容`）；沒有時間、或不是項目時為 null。
  /// 只認行首：句子中間的時間不算。
  TimeRange? get time => _entryTime?.range;

  /// 去掉行首時間與其後空白之後的文字；沒有時間時等於 [text]（原文 block 為空字串）
  String get body {
    final entry = _entryTime;
    return entry == null ? text : text.substring(entry.bodyStart);
  }

  /// 項目整行（不含行首時間）就是一個 wikilink 時，`[[` 與 `]]` 之間的文字；否則 null
  String? get wholeWikilink =>
      isItem ? _wholeWikilink.firstMatch(body.trim())?.group(1) : null;

  DayBodyBlock _copy({List<String>? lines, List<String>? gap}) =>
      DayBodyBlock._(
        id: id,
        kind: kind,
        lines: lines ?? this.lines,
        gap: gap ?? this.gap,
      );
}

/// 單日標題之後的內容，切成 block。
///
/// `DayBody.parse(text).toText() == text` 對任何文字都成立；
/// 沒動過的 block 用原文逐字接回，所以不修改就不會有任何差異。
/// 內容的換行一律當作 `\n`（換回原檔換行字元由寫入層處理）。
@immutable
class DayBody {
  /// 第一個 block 之前的空行
  final List<String> preamble;
  final List<DayBodyBlock> blocks;
  final int _nextId;

  const DayBody._(this.preamble, this.blocks, this._nextId);

  factory DayBody.parse(String text) {
    if (text.isEmpty) return const DayBody._([], [], 0);
    final preamble = <String>[];
    final blocks = <DayBodyBlock>[];
    var nextId = 0;

    for (final line in text.split('\n')) {
      if (line.trim().isEmpty) {
        if (blocks.isEmpty) {
          preamble.add(line);
        } else {
          blocks.last.gap.add(line);
        }
        continue;
      }
      final isItem = _bullet.hasMatch(line);
      final last = blocks.lastOrNull;
      if (!isItem && last != null && !last.isItem && last.gap.isEmpty) {
        // 連續的非 bullet 行是同一個原文 block
        last.lines.add(line);
      } else {
        blocks.add(
          DayBodyBlock._(
            id: nextId++,
            kind: isItem ? DayBlockKind.item : DayBlockKind.raw,
            lines: [line],
            gap: [],
          ),
        );
      }
    }
    return DayBody._(preamble, blocks, nextId);
  }

  String toText() => [
    ...preamble,
    for (final block in blocks) ...[...block.lines, ...block.gap],
  ].join('\n');

  /// 項目的縮排層數（縮排寬度除以一層的寬度）；原文 block 為 0
  int depthOf(int index) {
    final block = blocks[index];
    if (!block.isItem) return 0;
    final unit = _width(indentUnit);
    return unit == 0 ? 0 : _width(block.indent) ~/ unit;
  }

  /// [index] 的 block 連同它的子項目佔到哪裡（不含）。
  /// 子項目是接在後面、縮排更深的項目；原文 block 沒有子項目。
  int unitEnd(int index) {
    final block = blocks[index];
    if (!block.isItem) return index + 1;
    var end = index + 1;
    while (end < blocks.length &&
        blocks[end].isItem &&
        _width(blocks[end].indent) > _width(block.indent)) {
      end++;
    }
    return end;
  }

  /// [index] 項目的備案：直接子項目裡以「備案」開頭的
  List<DayAlternative> alternativesOf(int index) {
    final result = <DayAlternative>[];
    final end = unitEnd(index);
    for (var i = index + 1; i < end; i = unitEnd(i)) {
      final prefix = _alternativePrefix.firstMatch(blocks[i].text);
      if (prefix == null) continue;
      final rest = blocks[i].text.substring(prefix.end);
      final entry = parseEntryTime(rest);
      result.add(
        DayAlternative(
          i,
          entry?.range,
          entry == null ? rest : rest.substring(entry.bodyStart),
        ),
      );
    }
    return result;
  }

  /// 改用備案：[alternative]（[alternativesOf] 裡的 block index）和 [index] 的主項目對調。
  /// 各自的說明（子項目）跟著走，原本的主項目變成備案、留在原備案的位置；
  /// 其他備案與單位後面的空行不動。
  DayBody useAlternative(int index, int alternative) {
    final head = blocks[index];
    final chosen = blocks[alternative];
    final end = unitEnd(index);
    final tailGap = blocks[end - 1].gap;
    final alternatives = {for (final a in alternativesOf(index)) a.index};
    if (!alternatives.contains(alternative)) return this;
    // 主項目到備案之間多出的那一層縮排
    final step = chosen.indent.startsWith(head.indent)
        ? chosen.indent.substring(head.indent.length)
        : indentUnit;

    DayBodyBlock reindent(DayBodyBlock b, {required bool deeper}) {
      if (!b.indent.startsWith(head.indent)) return b;
      var rest = b.indent.substring(head.indent.length);
      if (deeper) {
        rest = '$step$rest';
      } else if (rest.startsWith(step)) {
        rest = rest.substring(step.length);
      }
      return b._copy(lines: ['${head.indent}$rest${b.marker}${b.text}']);
    }

    // 尾端的空行先拿掉，重排之後放回整個單位的最後
    final source = [
      ...blocks.sublist(0, end - 1),
      blocks[end - 1]._copy(gap: []),
    ];
    final details = <DayBodyBlock>[];
    final others = <DayBodyBlock>[];
    for (var i = index + 1; i < end; i = unitEnd(i)) {
      if (i == alternative) {
        others
          ..add(
            chosen._copy(
              lines: ['${chosen.indent}${chosen.marker}備案 ${head.text}'],
              gap: source[i].gap,
            ),
          )
          // 佔位：主項目的說明等收集完再插進來
          ..add(source[i]);
        continue;
      }
      final group = source.sublist(i, unitEnd(i));
      (alternatives.contains(i) ? others : details).addAll(group);
    }
    final at = others.indexOf(source[alternative]);
    others.replaceRange(at, at + 1, [
      for (final b in details) reindent(b, deeper: true),
    ]);

    final rest = chosen.text.substring(
      _alternativePrefix.firstMatch(chosen.text)!.end,
    );
    final unit = [
      head._copy(lines: ['${head.indent}${head.marker}$rest'], gap: []),
      for (var i = alternative + 1; i < unitEnd(alternative); i++)
        reindent(source[i], deeper: false),
      ...others,
    ];
    unit[unit.length - 1] = unit.last._copy(gap: tailGap);
    return _with([
      ...blocks.sublist(0, index),
      ...unit,
      ...blocks.sublist(end),
    ]);
  }

  /// [index] 的 block 若是方案標頭就回傳（不含子方案）；否則 null
  DayPlan? _planAt(int index) {
    final block = blocks[index];
    if (!block.isItem) return null;
    final m = _planHead.firstMatch(block.text);
    if (m == null) return null;
    final mark = m.group(1);
    return DayPlan(
      index: index,
      id: m.group(2)!.toUpperCase(),
      condition: m.group(3),
      title: block.text.substring(m.end),
      status: mark != null && mark.toLowerCase() == 'x'
          ? PlanStatus.adopted
          : PlanStatus.open,
    );
  }

  /// [from, to) 範圍內、同一層（從 [from] 起一個單位接一個單位）的子方案；
  /// 同一層重複的代號只認第一個
  List<DayPlan> _subPlans(int from, int to) {
    final plans = <DayPlan>[];
    final seen = <String>{};
    for (var i = from; i < to; i = unitEnd(i)) {
      final plan = _planAt(i);
      if (plan != null && seen.add(plan.id)) plans.add(plan);
    }
    return plans;
  }

  /// 這一天的方案；最上層少於兩個方案時回傳 null（當一般項目）。
  /// 只看縮排為 0 的最上層 bullet；子方案只認方案底下第一層。
  DayPlans? plansOf() {
    final plans = <DayPlan>[];
    final shared = <int>[];
    final seen = <String>{};
    var i = 0;
    while (i < blocks.length) {
      final top = blocks[i].isItem && _width(blocks[i].indent) == 0;
      final plan = top ? _planAt(i) : null;
      if (plan != null && seen.add(plan.id)) {
        plans.add(
          DayPlan(
            index: plan.index,
            id: plan.id,
            condition: plan.condition,
            title: plan.title,
            status: plan.status,
            subPlans: _subPlans(i + 1, unitEnd(i)),
          ),
        );
      } else {
        shared.add(i);
      }
      i = unitEnd(i);
    }
    return plans.length < 2 ? null : DayPlans(plans, shared);
  }

  /// 方案範圍的結尾（不含）：方案那一行連同底下縮排更深的行
  int planEnd(DayPlan plan) => unitEnd(plan.index);

  /// 方案底下的內容（不含標頭那一行），拿掉共同的行首縮排，當 Markdown 顯示
  String planContent(DayPlan plan) {
    final lines = [
      for (var i = plan.index + 1; i < planEnd(plan); i++) ...blocks[i].lines,
    ];
    return _dedent(lines);
  }

  /// 共用項目（[plansOf] 的 sharedIndexes 之一）連同子項目的原文
  String unitContent(int index) => _dedent([
    for (var i = index; i < unitEnd(index); i++) ...blocks[i].lines,
  ]);

  static String _dedent(List<String> lines) {
    final indents = [
      for (final l in lines)
        if (l.trim().isNotEmpty) l.length - l.trimLeft().length,
    ];
    if (indents.isEmpty) return lines.join('\n');
    final cut = indents.reduce((a, b) => a < b ? a : b);
    return lines.map((l) => l.length >= cut ? l.substring(cut) : l).join('\n');
  }

  /// [plan]（選了子方案 [sub] 就再加上它的內容）的檢視：共用項目，接著方案底下的內容。
  /// 選了子方案時，方案底下的其他子方案不列出。檢視裡的行拿掉方案那一層縮排。
  PlanView planView(DayPlan plan, {DayPlan? sub}) {
    final shared = plansOf()?.sharedIndexes ?? const <int>[];
    final picked = <int>[]; // 原本的 block index，依顯示順序
    final cuts = <int, int>{}; // block index → 要拿掉的縮排字元數
    for (final i in shared) {
      for (var k = i; k < unitEnd(i); k++) {
        picked.add(k);
        cuts[k] = 0;
      }
    }
    void addChildren(DayPlan p, {Set<int> skip = const {}}) {
      final end = planEnd(p);
      var cut = -1;
      for (var k = p.index + 1; k < end; k++) {
        final indent = blocks[k].isItem ? blocks[k].indent.length : 0;
        if (blocks[k].isItem && (cut < 0 || indent < cut)) cut = indent;
      }
      for (var k = p.index + 1; k < end; k = unitEnd(k)) {
        if (skip.contains(k)) continue;
        for (var j = k; j < unitEnd(k); j++) {
          picked.add(j);
          cuts[j] = cut < 0 ? 0 : cut;
        }
      }
    }

    if (sub == null) {
      addChildren(plan);
    } else {
      addChildren(plan, skip: {for (final s in plan.subPlans) s.index});
      addChildren(sub);
    }
    final view = [
      for (final k in picked)
        blocks[k].isItem && cuts[k]! > 0
            ? blocks[k]._copy(
                lines: [
                  '${blocks[k].indent.substring(cuts[k]!)}'
                      '${blocks[k].marker}${blocks[k].text}',
                ],
              )
            : blocks[k],
    ];
    return PlanView(DayBody._(const [], view, _nextId), picked);
  }

  /// 採用 [index] 的方案：只在那一行的 bullet 後面加上 `[x] `（原本有 `[ ]` 就改成 `[x]`）；
  /// 同一層其他方案若已採用就還原。其他行逐字不變。[index] 不是方案時回傳同一個 [DayBody]。
  DayBody adoptPlan(int index) {
    final siblings = _siblingsOf(index);
    if (siblings == null) return this;
    var result = this;
    for (final s in siblings) {
      if (s.index == index) {
        result = result._markPlan(index, adopted: true);
      } else if (s.adopted) {
        result = result._markPlan(s.index, adopted: false);
      }
    }
    return result;
  }

  /// 取消採用 [index] 的方案：把 `[x] ` 整段拿掉。沒有採用就回傳同一個 [DayBody]。
  DayBody clearAdoption(int index) {
    if (blocks[index].isItem && _planAt(index)?.adopted == true) {
      return _markPlan(index, adopted: false);
    }
    return this;
  }

  /// 同一層的方案（含自己）；[index] 不是方案時 null
  List<DayPlan>? _siblingsOf(int index) {
    final plans = plansOf()?.plans;
    if (plans == null) return null;
    if (plans.any((p) => p.index == index)) return plans;
    for (final p in plans) {
      if (p.subPlans.any((s) => s.index == index)) return p.subPlans;
    }
    return null;
  }

  DayBody _markPlan(int index, {required bool adopted}) {
    final block = blocks[index];
    final text = block.text;
    final box = RegExp(r'^\[[ xX]\]([ \t]+)').firstMatch(text);
    final String next;
    if (adopted) {
      next = box == null
          ? '[x] $text'
          : '[x]${box.group(1)}${text.substring(box.end)}';
    } else {
      next = box == null ? text : text.substring(box.end);
    }
    return _with([
      for (final (i, b) in blocks.indexed)
        i == index ? b._copy(lines: ['${b.indent}${b.marker}$next']) : b,
    ]);
  }

  /// 刪除 [index] 時一併刪掉的子項目數
  int childCount(int index) => unitEnd(index) - index - 1;

  /// 縮排一層用的字串：有 tab 就用 tab，否則用現有最小的縮排，都沒有就兩個空白
  String get indentUnit {
    final indents = [
      for (final b in blocks)
        if (b.isItem && b.indent.isNotEmpty) b.indent,
    ];
    if (indents.isEmpty) return '  ';
    if (indents.any((i) => i.contains('\t'))) return '\t';
    return indents.reduce((a, b) => a.length <= b.length ? a : b);
  }

  DayBody _with(List<DayBodyBlock> blocks, {List<String>? preamble}) =>
      DayBody._(preamble ?? this.preamble, blocks, _nextId);

  /// 改項目文字，保留行首縮排與 bullet 符號；換行字元會被去掉
  DayBody setItemText(int index, String text) {
    final block = blocks[index];
    assert(block.isItem);
    final clean = text.replaceAll(RegExp(r'[\r\n]+'), ' ');
    return _with([
      for (final (i, b) in blocks.indexed)
        i == index ? b._copy(lines: ['${b.indent}${b.marker}$clean']) : b,
    ]);
  }

  /// 改項目的內容（[DayBodyBlock.body]），保留行首時間與它後面的空白；
  /// 沒有行首時間時等同 [setItemText]。換行字元會被去掉。
  DayBody setItemBody(int index, String body) {
    final block = blocks[index];
    assert(block.isItem);
    final entry = parseEntryTime(block.text);
    final clean = body.replaceAll(RegExp(r'[\r\n]+'), ' ');
    if (entry == null) return setItemText(index, clean);
    var prefix = block.text.substring(0, entry.bodyStart);
    // 時間與內容之間至少要有一個空白，否則內容會黏進時間
    if (clean.isNotEmpty && entry.bodyStart == entry.timeEnd) prefix += ' ';
    return setItemText(index, '$prefix$clean');
  }

  /// 設定或清除項目行首的時間（[time] 為 null 就清除）。
  ///
  /// 只動行首那一段，縮排、bullet、內容、行尾空白逐字不變：
  /// - 原本有時間：沿用該行的冒號、補零、分隔寫法（原本沒有結束時間、現在加上時，
  ///   分隔用 [entryTime] 的）。
  /// - 原本沒有時間：用 [entryTime] 的格式，補零、半形冒號。
  /// 值與現有相同（寫法不同也算相同）時回傳同一個 [DayBody]。
  DayBody setTime(
    int index,
    TimeRange? time, {
    EntryTimeSchema entryTime = EntryTimeSchema.defaults,
  }) {
    final block = blocks[index];
    assert(block.isItem);
    final current = parseEntryTime(block.text);
    if (current?.range == time) return this;

    final String text;
    if (time == null) {
      text = block.body;
    } else if (current != null) {
      final written = formatTimeRange(
        time,
        pad: current.pad ?? true,
        colon: current.colon,
        separator: current.separator ?? entryTime.separator,
      );
      text = '$written${block.text.substring(current.timeEnd)}';
    } else {
      final written = formatTimeRange(time, separator: entryTime.separator);
      text = block.text.isEmpty ? written : '$written ${block.text}';
    }
    return _with([
      for (final (i, b) in blocks.indexed)
        i == index ? b._copy(lines: ['${b.indent}${b.marker}$text']) : b,
    ]);
  }

  /// 在 [after] 的 block（連同子項目）之後新增一個項目；[after] 為 null 就接在最後。
  /// 縮排與 bullet 符號跟著相鄰的項目；新項目放在哪個 block 之後，由 [newBlockIndex] 取得。
  DayBody insertItemAfter(int? after, String text) {
    final at = after == null ? blocks.length : unitEnd(after);
    final style = _styleFor(after);
    final clean = text.replaceAll(RegExp(r'[\r\n]+'), ' ');
    final created = DayBodyBlock._(
      id: _nextId,
      kind: DayBlockKind.item,
      lines: ['${style.indent}${style.marker}$clean'],
      // 原本接在前一個 block 後面的空行，改接在新項目後面，版面不變
      gap: at > 0 ? blocks[at - 1].gap : [],
    );
    final result = [...blocks];
    if (at > 0) result[at - 1] = result[at - 1]._copy(gap: []);
    result.insert(at, created);
    return DayBody._(preamble, result, _nextId + 1);
  }

  /// [insertItemAfter] 新增的項目所在位置
  int insertedIndex(int? after) =>
      after == null ? blocks.length : unitEnd(after);

  ({String indent, String marker}) _styleFor(int? after) {
    DayBodyBlock? source;
    if (after != null && blocks[after].isItem) {
      source = blocks[after];
    } else {
      for (var i = (after ?? blocks.length) - 1; i >= 0; i--) {
        if (blocks[i].isItem) {
          source = blocks[i];
          break;
        }
      }
      source ??= blocks.where((b) => b.isItem).firstOrNull;
    }
    if (source == null) return (indent: '', marker: '- ');
    // 接在原文之後：縮排從頭開始，只沿用 bullet 符號
    final afterRaw = after != null && !blocks[after].isItem;
    return (indent: afterRaw ? '' : source.indent, marker: source.marker);
  }

  /// 把 [index] 項目的子項目整個換成 [childLines]（每個元素是一行完整的原文，含縮排與 bullet）。
  /// 單位後面的空行留在原位置，版面不變。
  DayBody replaceChildren(int index, List<String> childLines) {
    assert(blocks[index].isItem);
    final end = unitEnd(index);
    final tailGap = blocks[end - 1].gap;
    var nextId = _nextId;
    final created = [
      for (final line in childLines)
        DayBodyBlock._(
          id: nextId++,
          kind: DayBlockKind.item,
          lines: [line],
          gap: [],
        ),
    ];
    final result = [...blocks]
      ..removeRange(index + 1, end)
      ..insertAll(index + 1, created);
    result[index] = result[index]._copy(gap: []);
    final last = index + created.length;
    result[last] = result[last]._copy(gap: tailGap);
    return DayBody._(preamble, result, nextId);
  }

  /// 刪除 [index] 的 block 連同子項目；前面 block 沒有空行時，承接被刪除範圍後面的空行
  DayBody deleteUnit(int index) => _removeRange(index, unitEnd(index));

  DayBody _removeRange(int index, int end) {
    final result = [...blocks]..removeRange(index, end);
    if (index > 0 && result[index - 1].gap.isEmpty) {
      result[index - 1] = result[index - 1]._copy(gap: blocks[end - 1].gap);
    }
    return _with(result);
  }

  // 搬到別的地方：取出、移除、插入一整個單位

  /// [index] 的項目連同子項目與續行文字佔到哪裡（不含）。
  /// 續行文字是緊接著（中間沒有空行）、每一行都縮排得比項目深的原文 block；
  /// [unitEnd] 不含它，搬移時留下來就會變成別的項目的文字。
  int attachedEnd(int index) {
    final head = blocks[index];
    if (!head.isItem) return index + 1;
    final base = _width(head.indent);
    bool deeper(String line) =>
        _width(line.substring(0, line.length - line.trimLeft().length)) > base;
    var end = index + 1;
    while (end < blocks.length) {
      final block = blocks[end];
      final belongs = block.isItem
          ? _width(block.indent) > base
          : blocks[end - 1].gap.isEmpty && block.lines.every(deeper);
      if (!belongs) break;
      end++;
    }
    return end;
  }

  /// [index] 整個單位（到 [attachedEnd]）的原文行，拿掉項目本身的那一段縮排，其餘逐字；
  /// 單位中間的空行留著，結尾的空行不算。
  List<String> unitLines(int index) =>
      _splitContinuation(index)._unitLines(index);

  List<String> _unitLines(int index) {
    final end = attachedEnd(index);
    final indent = blocks[index].indent;
    return [
      for (var i = index; i < end; i++) ...[
        for (final line in blocks[i].lines)
          line.startsWith(indent) ? line.substring(indent.length) : line,
        if (i < end - 1) ...blocks[i].gap,
      ],
    ];
  }

  /// 移除整個單位（到 [attachedEnd]）；空行的處理同 [deleteUnit]
  DayBody removeUnit(int index) {
    final body = _splitContinuation(index);
    return body._removeRange(index, body.attachedEnd(index));
  }

  /// 連續的非 bullet 行是同一個原文 block，所以縮排的續行後面緊接沒縮排的文字時，
  /// 兩者會黏在一起、[attachedEnd] 整塊都不算。這裡把它切成兩塊（文字不變），
  /// 前半才會跟著 [index] 的項目走。[index] 之前的位置不受影響。
  DayBody _splitContinuation(int index) {
    if (!blocks[index].isItem) return this;
    final at = attachedEnd(index);
    if (at >= blocks.length ||
        blocks[at].isItem ||
        blocks[at - 1].gap.isNotEmpty) {
      return this;
    }
    final base = _width(blocks[index].indent);
    final lines = blocks[at].lines;
    final split = lines.indexWhere(
      (l) => _width(l.substring(0, l.length - l.trimLeft().length)) <= base,
    );
    if (split <= 0) return this;
    return DayBody._(preamble, [
      ...blocks.sublist(0, at),
      blocks[at]._copy(lines: lines.sublist(0, split), gap: []),
      DayBodyBlock._(
        id: _nextId,
        kind: DayBlockKind.raw,
        lines: lines.sublist(split),
        gap: blocks[at].gap,
      ),
      ...blocks.sublist(at + 1),
    ], _nextId + 1);
  }

  /// 在 block 位置 [at]（0 到 `blocks.length`）插入 [lines]（[unitLines] 的結果）。
  /// 原本接在前一個 block 後面的空行，改接在新單位後面，版面不變。
  DayBody insertUnit(int at, List<String> lines) {
    var nextId = _nextId;
    final created = [
      for (final b in DayBody.parse(lines.join('\n')).blocks)
        DayBodyBlock._(id: nextId++, kind: b.kind, lines: b.lines, gap: b.gap),
    ];
    if (created.isEmpty) return this;
    final result = [...blocks];
    if (at > 0) {
      created.last = created.last._copy(gap: result[at - 1].gap);
      result[at - 1] = result[at - 1]._copy(gap: []);
    }
    result.insertAll(at, created);
    return DayBody._(preamble, result, nextId);
  }

  /// 時間是 [time] 的單位該插在哪個 block 位置：第一個開始得比它晚的最上層項目之前；
  /// 沒有更晚的就在最後一個有時間的項目之後。沒有時間、或這一天都沒有時間時放最後。
  int insertionIndex(TimeRange? time) {
    if (time == null) return blocks.length;
    var after = blocks.length;
    for (var i = 0; i < blocks.length; i = attachedEnd(i)) {
      final other = depthOf(i) == 0 ? blocks[i].time : null;
      if (other == null) continue;
      if (other.start.compareTo(time.start) > 0) return i;
      after = attachedEnd(i);
    }
    return after;
  }

  /// 把 [lines] 依 [time] 放到這一天該在的位置（[insertionIndex]）
  DayBody placeUnit(TimeRange? time, List<String> lines) {
    var body = this;
    for (var i = 0; i < body.blocks.length; i = body.attachedEnd(i)) {
      body = body._splitContinuation(i);
    }
    return body.insertUnit(body.insertionIndex(time), lines);
  }

  /// [index] 那一行的寫法是方案標頭（`Plan A：…`、子方案 `Plan B1：…`）
  bool isPlanLine(int index) => _planAt(index) != null;

  // 排序：整個單位（block 連同子項目）移動；單位之間的空行留在原位置，版面形狀不變

  int? _previousUnitStart(int index) {
    for (var k = 0; k < index; k++) {
      if (unitEnd(k) == index) return k;
    }
    return null;
  }

  bool canMoveUp(int index) => _previousUnitStart(index) != null;

  bool canMoveDown(int index) {
    final end = unitEnd(index);
    if (end >= blocks.length) return false;
    final block = blocks[index];
    // 項目不能移出父層
    return !(block.isItem &&
        blocks[end].isItem &&
        _width(blocks[end].indent) < _width(block.indent));
  }

  DayBody moveUp(int index) {
    final start = _previousUnitStart(index);
    if (start == null) return this;
    return _swap(start, index, unitEnd(index));
  }

  DayBody moveDown(int index) {
    if (!canMoveDown(index)) return this;
    final end = unitEnd(index);
    return _swap(index, end, unitEnd(end));
  }

  /// [from, mid) 與 [mid, to) 兩段對調；兩段結尾的空行留在原位置，段內的空行跟著 block 走
  DayBody _swap(int from, int mid, int to) {
    final firstEndGap = blocks[mid - 1].gap;
    final secondEndGap = blocks[to - 1].gap;
    final result = [
      ...blocks.sublist(0, from),
      ...blocks.sublist(mid, to),
      ...blocks.sublist(from, mid),
      ...blocks.sublist(to),
    ];
    final firstLast = from + (to - mid) - 1;
    result[firstLast] = result[firstLast]._copy(gap: firstEndGap);
    result[to - 1] = result[to - 1]._copy(gap: secondEndGap);
    return _with(result);
  }

  // 縮排：項目連同子項目一起

  bool canIndent(int index) =>
      blocks[index].isItem &&
      index > 0 &&
      blocks[index - 1].isItem &&
      _width(blocks[index].indent) <= _width(blocks[index - 1].indent);

  bool canOutdent(int index) {
    final unit = indentUnit;
    final block = blocks[index];
    if (!block.isItem || !block.indent.startsWith(unit)) return false;
    return [
      for (var i = index; i < unitEnd(index); i++) blocks[i],
    ].every((b) => b.indent.startsWith(unit));
  }

  DayBody indent(int index) {
    if (!canIndent(index)) return this;
    final unit = indentUnit;
    return _reindent(index, (indent) => '$unit$indent');
  }

  DayBody outdent(int index) {
    if (!canOutdent(index)) return this;
    final unit = indentUnit;
    return _reindent(index, (indent) => indent.substring(unit.length));
  }

  DayBody _reindent(int index, String Function(String indent) change) {
    final end = unitEnd(index);
    return _with([
      for (final (i, b) in blocks.indexed)
        i >= index && i < end
            ? b._copy(lines: ['${change(b.indent)}${b.marker}${b.text}'])
            : b,
    ]);
  }

  // 時間：排序與重疊檢查只看最上層的單位（項目連同子項目、或原文 block）

  /// 最上層單位的範圍 `[start, end)`，依 block 順序；有行首時間的才附 [TimeRange]
  List<({int start, int end, TimeRange? time})> _units() {
    final units = <({int start, int end, TimeRange? time})>[];
    var i = 0;
    while (i < blocks.length) {
      final end = unitEnd(i);
      final top = blocks[i].isItem && depthOf(i) == 0;
      units.add((start: i, end: end, time: top ? blocks[i].time : null));
      i = end;
    }
    return units;
  }

  /// 有時間的單位，依開始時間排序後的順序（相同開始時間維持原本順序）
  List<int> _timedOrder(List<({int start, int end, TimeRange? time})> units) {
    final timed = [
      for (final (k, u) in units.indexed)
        if (u.time != null) k,
    ];
    return [...timed]..sort((a, b) {
      final byStart = units[a].time!.start.compareTo(units[b].time!.start);
      return byStart != 0 ? byStart : a.compareTo(b);
    });
  }

  /// 替 [index] 的項目新增時間時建議的開始時間：它之前最後一個有時間的最上層項目的
  /// 結束時間（沒有結束時間就是開始加一小時），最晚 23:59；前面都沒有時間就是 09:00。
  /// 跨午夜的項目（`23:00-01:00`）略過：它的結束在隔天，不代表這一天接下來的空檔。
  ClockTime suggestedStart(int index) {
    TimeRange? previous;
    for (final u in _units()) {
      if (u.start >= index) break;
      final time = u.time;
      if (time != null && !time.crossesMidnight) previous = time;
    }
    if (previous == null) return ClockTime.hm(9, 0);
    final end = previous.end;
    final after = end != null ? end.minutes : previous.start.minutes + 60;
    return ClockTime(after > 23 * 60 + 59 ? 23 * 60 + 59 : after);
  }

  /// 最後一個最上層單位（項目連同子項目、或原文 block）的第一個 block；沒有內容為 null。
  /// 在它之後新增項目，新項目一定是最上層。
  int? get lastUnitStart {
    int? last;
    var i = 0;
    while (i < blocks.length) {
      last = i;
      i = unitEnd(i);
    }
    return last;
  }

  /// 有時間的項目是否已依開始時間排好
  bool isSortedByTime() {
    final units = _units();
    final order = _timedOrder(units);
    final timed = [
      for (final (k, u) in units.indexed)
        if (u.time != null) k,
    ];
    return listEquals(order, timed);
  }

  /// 有時間的最上層項目（連同子項目）依開始時間排序。
  ///
  /// 有時間的單位只在「原本有時間的單位所佔的位置」之間互換；沒有時間的項目與原文
  /// block 不動。單位之間的空行留在原位置，版面形狀不變。已排好時回傳同一個 [DayBody]。
  DayBody sortByTime() {
    final units = _units();
    final order = _timedOrder(units);
    final slots = [
      for (final (k, u) in units.indexed)
        if (u.time != null) k,
    ];
    if (listEquals(order, slots)) return this;

    final placed = {for (final (n, slot) in slots.indexed) slot: order[n]};
    final result = <DayBodyBlock>[];
    for (final (k, slot) in units.indexed) {
      final source = units[placed[k] ?? k];
      final chunk = blocks.sublist(source.start, source.end);
      if (placed[k] != null) {
        // 空行跟著位置：換進來的單位，結尾接這個位置原本的空行
        chunk[chunk.length - 1] = chunk.last._copy(
          gap: blocks[slot.end - 1].gap,
        );
      }
      result.addAll(chunk);
    }
    return _with(result);
  }

  /// 時間範圍重疊的最上層項目，每一組是兩個 block 的 index（小的在前），依 block 順序。
  ///
  /// 只比較有開始與結束時間的項目；區間是 `[開始, 結束)`，頭尾相接不算重疊；
  /// 跨午夜與時長為 0 的項目略過。
  List<(int, int)> findOverlaps() {
    final ranged = [
      for (final u in _units())
        if (u.time != null &&
            u.time!.end != null &&
            !u.time!.crossesMidnight &&
            u.time!.end != u.time!.start)
          (index: u.start, time: u.time!),
    ];
    final overlaps = <(int, int)>[];
    for (var i = 0; i < ranged.length; i++) {
      for (var j = i + 1; j < ranged.length; j++) {
        final a = ranged[i].time;
        final b = ranged[j].time;
        if (a.start < b.end! && b.start < a.end!) {
          overlaps.add((ranged[i].index, ranged[j].index));
        }
      }
    }
    return overlaps;
  }
}

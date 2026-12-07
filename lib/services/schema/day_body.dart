import 'package:flutter/foundation.dart';

/// block 的種類：一行 bullet 項目，或看不懂、原樣保留的原文
enum DayBlockKind { item, raw }

final RegExp _bullet = RegExp(r'^([ \t]*)([-*+][ \t]+)(.*)$');
final RegExp _wholeWikilink = RegExp(r'^\[\[([^\[\]]+)\]\]$');

/// 縮排寬度；tab 算 4（與 Obsidian 預設相同）
int _width(String indent) =>
    indent.split('').fold(0, (sum, c) => sum + (c == '\t' ? 4 : 1));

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

  /// 項目整行就是一個 wikilink 時，`[[` 與 `]]` 之間的文字；否則 null
  String? get wholeWikilink => isItem
      ? _wholeWikilink.firstMatch(text.trim())?.group(1)
      : null;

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

  /// 刪除 [index] 的 block 連同子項目；前面 block 沒有空行時，承接被刪除範圍後面的空行
  DayBody deleteUnit(int index) {
    final end = unitEnd(index);
    final result = [...blocks]..removeRange(index, end);
    if (index > 0 && result[index - 1].gap.isEmpty) {
      result[index - 1] = result[index - 1]._copy(gap: blocks[end - 1].gap);
    }
    return _with(result);
  }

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
}

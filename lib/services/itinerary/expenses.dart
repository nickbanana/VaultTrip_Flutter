import 'package:flutter/foundation.dart';
import 'package:vault_trip/models/budget.dart';
import 'package:vault_trip/models/item_views.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/item_draft.dart';

/// 單日內容裡的一筆花費：`花費：1,380 午餐`（金額，後面的文字是品項，可省略）
@immutable
class ExpenseEntry {
  /// 花費那一行在 [DayBody.blocks] 的 index
  final int blockIndex;

  /// 花費屬於哪個最上層項目（在 [DayBody.blocks] 的 index）。
  /// 花費行本身就在最上層時是它自己（當天的雜支）。
  final int ownerIndex;

  /// 花費行本身就在最上層（不屬於任何項目）
  final bool isDayLevel;
  final double amount;

  /// 品項（不含分類）；沒寫為空字串
  final String label;

  /// 分類（品項後面的 `#餐飲`）；沒寫為 null
  final String? category;

  const ExpenseEntry({
    required this.blockIndex,
    required this.ownerIndex,
    required this.isDayLevel,
    required this.amount,
    required this.label,
    this.category,
  });
}

/// 一個項目（或當天雜支）名下的花費
@immutable
class ExpenseGroup {
  /// 項目的標題（景點連結已換成名稱）；當天雜支為 null
  final String? title;
  final List<ExpenseEntry> entries;

  const ExpenseGroup(this.title, this.entries);

  double get subtotal => entries.fold(0.0, (sum, e) => sum + e.amount);
}

/// 一天的花費
@immutable
class DayExpenses {
  final List<ExpenseGroup> groups;

  const DayExpenses(this.groups);

  static const DayExpenses empty = DayExpenses([]);

  bool get isEmpty => groups.isEmpty;
  double get total => groups.fold(0.0, (sum, g) => sum + g.subtotal);
  int get count => groups.fold(0, (sum, g) => sum + g.entries.length);
}

/// 花費行：`花費：1,380 午餐`、`花費：¥1380`、`花費：1380円 午餐`。
/// 金額後面如果接著單位就略過，其餘文字是品項。
RegExp _expensePattern(ExpenseSchema schema) => RegExp(
  '^${RegExp.escape(schema.keyword)}[:：]\\s*[¥￥]?\\s*'
  r'(\d[\d,]*(?:\.\d+)?)'
  '(?:\\s*${RegExp.escape(schema.unit)})?'
  r'(?:\s+(.*))?$',
);

/// 品項最後的 `#分類`（前面要有空白，或整個品項就是它）
final RegExp _categoryTail = RegExp(r'(?:^|\s+)#([^\s#]+)$');

/// 把品項文字拆成（品項, 分類）；沒有 `#分類` 時分類為 null
({String label, String? category}) splitExpenseLabel(String text) {
  final trimmed = text.trim();
  final m = _categoryTail.firstMatch(trimmed);
  if (m == null) return (label: trimmed, category: null);
  return (label: trimmed.substring(0, m.start).trim(), category: m.group(1));
}

/// [text]（項目 bullet 之後的文字）是花費行就回傳（金額、品項、分類）；否則 null
({double amount, String label, String? category})? parseExpenseText(
  String text,
  ExpenseSchema schema,
) {
  final m = _expensePattern(schema).firstMatch(text.trim());
  if (m == null) return null;
  final amount = parseAmount(m.group(1));
  if (amount == null) return null;
  final split = splitExpenseLabel(m.group(2) ?? '');
  return (amount: amount, label: split.label, category: split.category);
}

/// 新寫入的花費行內容（bullet 之後的文字）：`花費：1380 午餐 #餐飲`；金額不加千分位。
/// [category] 沒填就不寫 `#分類`。
String expenseLineText(
  ExpenseSchema schema,
  double amount,
  String label, {
  String? category,
}) {
  final number = amount == amount.roundToDouble()
      ? amount.round().toString()
      : amount.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
  final tag = category == null || category.trim().isEmpty
      ? ''
      : '#${category.trim().replaceAll(RegExp(r'[\s#]+'), '')}';
  final item = [
    label.trim().replaceAll(RegExp(r'[\r\n]+'), ' '),
    tag,
  ].where((e) => e.isNotEmpty).join(' ');
  return item.isEmpty
      ? '${schema.keyword}：$number'
      : '${schema.keyword}：$number $item';
}

/// 不計入的範圍：備案底下的行（只是另一個選擇），以及沒有採用的方案
Set<int> _excluded(DayBody body) {
  final skipped = <int>{};
  void skip(int from, int to) {
    for (var i = from; i < to; i++) {
      skipped.add(i);
    }
  }

  for (var i = 0; i < body.blocks.length; i++) {
    for (final alt in body.alternativesOf(i)) {
      skip(alt.index, body.unitEnd(alt.index));
    }
  }
  final plans = body.plansOf();
  if (plans != null) {
    for (final plan in plans.plans) {
      if (!plan.adopted) {
        skip(plan.index, body.planEnd(plan));
        continue;
      }
      for (final sub in plan.subPlans) {
        if (!sub.adopted) skip(sub.index, body.unitEnd(sub.index));
      }
    }
  }
  return skipped;
}

/// 這一天內容裡的花費，依最上層項目分組（順序同檔案）。
///
/// 備案底下與沒有採用的方案裡的花費不計入。
DayExpenses expensesOfBody(DayBody body, ExpenseSchema schema) {
  final skipped = _excluded(body);
  final groups = <ExpenseGroup>[];
  var i = 0;
  while (i < body.blocks.length) {
    final end = body.unitEnd(i);
    final head = body.blocks[i];
    if (!head.isItem || skipped.contains(i)) {
      i = end;
      continue;
    }
    final entries = <ExpenseEntry>[];
    for (var k = i; k < end; k++) {
      final block = body.blocks[k];
      if (!block.isItem || skipped.contains(k)) continue;
      final parsed = parseExpenseText(block.text, schema);
      if (parsed == null) continue;
      entries.add(
        ExpenseEntry(
          blockIndex: k,
          ownerIndex: i,
          isDayLevel: k == i,
          amount: parsed.amount,
          label: parsed.label,
          category: parsed.category,
        ),
      );
    }
    if (entries.isNotEmpty) {
      final dayLevel = entries.first.isDayLevel;
      if (dayLevel) {
        // 最上層的花費行不屬於任何項目：合成一組「當天雜支」，它底下的子行算在裡面
        groups.add(ExpenseGroup(null, entries));
      } else {
        groups.add(ExpenseGroup(_ownerTitle(head), entries));
      }
    }
    i = end;
  }
  return DayExpenses(_mergeDayLevel(groups));
}

/// 項目的標題：行首時間之後的文字，景點連結換成景點名稱
String _ownerTitle(DayBodyBlock head) {
  final split = splitTitleAndPlace(head.body);
  if (split.title.isNotEmpty) return split.title;
  final place = split.place ?? head.body.trim();
  final name = place.split('|').last.split('#').last.trim();
  return name.isEmpty ? place : name;
}

/// 多筆最上層的花費行合成同一組「當天雜支」
List<ExpenseGroup> _mergeDayLevel(List<ExpenseGroup> groups) {
  final loose = [
    for (final g in groups)
      if (g.title == null) ...g.entries,
  ];
  if (loose.isEmpty) return groups;
  final result = <ExpenseGroup>[];
  var placed = false;
  for (final g in groups) {
    if (g.title != null) {
      result.add(g);
    } else if (!placed) {
      result.add(ExpenseGroup(null, loose));
      placed = true;
    }
  }
  return result;
}

/// 旅途的一天與它的花費
@immutable
class TripDayExpenses {
  final DateTime? date;
  final String title;
  final DayExpenses expenses;

  const TripDayExpenses(this.date, this.title, this.expenses);
}

/// 整趟旅途（所有行程筆記）每一天的花費，依日期排序；沒有花費的天不列出
List<TripDayExpenses> tripExpenses(
  Iterable<ItineraryNote> notes,
  VaultSchema schema,
) {
  final days = <TripDayExpenses>[];
  for (final note in notes) {
    for (final entry in note.data.entries) {
      final value = entry.value;
      if (value is! List) continue;
      for (final item in value) {
        if (item is! Map<String, dynamic>) continue;
        final view = DayItemView(schema.dayItem, item);
        final content = view.content;
        if (content == null || content.isEmpty) continue;
        final expenses = expensesOfBody(
          DayBody.parse(content),
          schema.dayItem.expenses,
        );
        if (expenses.isEmpty) continue;
        days.add(TripDayExpenses(view.date, view.title, expenses));
      }
    }
  }
  days.sort((a, b) {
    final da = a.date;
    final db = b.date;
    if (da == null || db == null) return da == null ? (db == null ? 0 : 1) : -1;
    return da.compareTo(db);
  });
  return days;
}

/// 一個分類的合計
@immutable
class CategoryTotal {
  /// 分類名稱；沒標分類是 [uncategorized]
  final String name;
  final double amount;
  final int count;

  const CategoryTotal(this.name, this.amount, this.count);

  bool get isUncategorized => name == uncategorized;
}

/// 沒有標分類的花費歸在這裡
const String uncategorized = '未分類';

/// 依分類加總：先照 schema 清單的順序，清單外的分類接在後面（金額大的在前），
/// 「未分類」放最後。金額為 0 的分類不列出。
List<CategoryTotal> categoryTotals(
  Iterable<DayExpenses> days,
  ExpenseSchema schema,
) {
  final sums = <String, double>{};
  final counts = <String, int>{};
  for (final day in days) {
    for (final group in day.groups) {
      for (final e in group.entries) {
        final key = e.category ?? uncategorized;
        sums[key] = (sums[key] ?? 0) + e.amount;
        counts[key] = (counts[key] ?? 0) + 1;
      }
    }
  }
  sums.removeWhere((_, amount) => amount == 0);
  final known = [
    for (final c in schema.categories)
      if (sums.containsKey(c)) c,
  ];
  final extra =
      sums.keys
          .where((k) => k != uncategorized && !schema.categories.contains(k))
          .toList()
        ..sort((a, b) => sums[b]!.compareTo(sums[a]!));
  return [
    for (final k in [
      ...known,
      ...extra,
      if (sums.containsKey(uncategorized)) uncategorized,
    ])
      CategoryTotal(k, sums[k]!, counts[k]!),
  ];
}

/// 金額顯示：`1,380 円`
String formatMoney(ExpenseSchema schema, double amount) =>
    '${formatAmount(amount)} ${schema.unit}';

/// 換算成另一種貨幣的顯示：`約 290 台幣`；沒設匯率為 null
String? formatConverted(ExpenseSchema schema, double amount) {
  final rate = schema.rate;
  if (rate == null) return null;
  return '約 ${formatAmount((amount * rate).roundToDouble())} ${schema.rateUnit}';
}

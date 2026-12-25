import '../utils/number_format.dart';
import 'item_views.dart';
import 'vault_schema.dart';

/// 預算欄位的文字轉成數字；允許千分位逗號與前後空白，不是數字時回傳 null
double? parseAmount(String? text) {
  if (text == null) return null;
  final cleaned = text.replaceAll(',', '').trim();
  if (cleaned.isEmpty) return null;
  return double.tryParse(cleaned);
}

/// 金額的數字：整數不帶小數，其餘最多兩位，不加千分位
String plainAmount(double value) => value == value.roundToDouble()
    ? value.round().toString()
    : value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');

/// 金額顯示：[plainAmount] 加上千分位
String formatAmount(double value) => formatThousands(plainAmount(value));

/// 預算欄位在 schema 裡設定的單位（例如「円」）；沒有預算角色或沒設單位時為 null
String? budgetUnit(ItemSchema schema) {
  final key = schema.roles[ItemRole.budget]?.first;
  if (key == null) return null;
  for (final field in schema.fields) {
    if (field.type == FieldType.number && field.keys.contains(key)) {
      return field.unit;
    }
  }
  return null;
}

/// 一組景點的預算合計
class BudgetSummary {
  /// 有填預算的項目合計
  final double total;

  /// 其中已預約的部分
  final double reservedTotal;

  /// 有填預算的項目數
  final int countWithBudget;

  const BudgetSummary({
    this.total = 0,
    this.reservedTotal = 0,
    this.countWithBudget = 0,
  });

  double get unreservedTotal => total - reservedTotal;
  bool get isEmpty => countWithBudget == 0;
}

/// 預算空白或不是數字的項目不計入
BudgetSummary summarizeBudget(Iterable<PlaceItemView> items) {
  var total = 0.0;
  var reserved = 0.0;
  var count = 0;
  for (final item in items) {
    final amount = parseAmount(item.budget);
    if (amount == null) continue;
    count++;
    total += amount;
    if (item.reserved) reserved += amount;
  }
  return BudgetSummary(
    total: total,
    reservedTotal: reserved,
    countWithBudget: count,
  );
}

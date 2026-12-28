import 'package:flutter/foundation.dart';

import '../../models/budget.dart';
import '../schema/shopping_list.dart';

/// 代購的手續費；百分比與固定金額可以一起用
@immutable
class SettlementFees {
  /// 換算後金額的百分之幾
  final double percent;

  /// 固定加多少（換算後的貨幣）
  final double fixed;

  /// 分享的文字要不要列出匯率與手續費；不列就只有合計與應付
  final bool itemized;

  const SettlementFees({
    this.percent = 0,
    this.fixed = 0,
    this.itemized = true,
  });

  Map<String, Object> toJson() => {
    'percent': percent,
    'fixed': fixed,
    'itemized': itemized,
  };

  /// 看不懂的值用預設
  factory SettlementFees.fromJson(Map<String, dynamic> json) {
    double amount(String key) => switch (json[key]) {
      final num v when v.isFinite && v >= 0 => v.toDouble(),
      _ => 0,
    };
    return SettlementFees(
      percent: amount('percent'),
      fixed: amount('fixed'),
      itemized: json['itemized'] != false,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is SettlementFees &&
      other.percent == percent &&
      other.fixed == fixed &&
      other.itemized == itemized;

  @override
  int get hashCode => Object.hash(percent, fixed, itemized);
}

/// 和一位委託人的結算
@immutable
class ShoppingSettlement {
  final String client;

  /// 算進去的項目；沒有實付的不能放進來
  final List<ShoppingItem> items;

  /// 1 [unit] 等於多少 [rateUnit]；null 是不換算
  final double? rate;
  final String unit;
  final String rateUnit;
  final SettlementFees fees;

  const ShoppingSettlement({
    required this.client,
    required this.items,
    required this.rate,
    required this.unit,
    required this.rateUnit,
    this.fees = const SettlementFees(),
  });

  /// 實付 × 數量的合計（原幣）
  double get subtotal => items.fold(0, (sum, i) => sum + (i.paidTotal ?? 0));

  /// 換算後的金額。先加總再換算；取整數，讓列出來的數字加得起來
  double get converted => (subtotal * (rate ?? 1)).roundToDouble();

  double get percentFee => (converted * fees.percent / 100).roundToDouble();

  double get total => (converted + percentFee + fees.fixed).roundToDouble();

  /// 應付金額的貨幣
  String get currency => rate == null ? unit : rateUnit;
}

/// 匯率、百分比的顯示：保留所有小數位，整數不帶 `.0`
String plainNumber(double value) =>
    value.toString().replaceFirst(RegExp(r'\.0$'), '');

/// 給委託人看的文字
String settlementText(ShoppingSettlement s) {
  String yen(double v) => '${formatAmount(v)} ${s.unit}';
  String money(double v) => '${formatAmount(v)} ${s.currency}';
  return [
    '${s.client}的代購',
    for (final i in s.items)
      '・${i.name}${i.quantity == 1 ? '' : ' ×${i.quantity}'}　'
          '${yen(i.paidTotal ?? 0)}',
    '合計 ${yen(s.subtotal)}',
    if (s.fees.itemized) ...[
      if (s.rate != null) '匯率 ${plainNumber(s.rate!)} → ${money(s.converted)}',
      if (s.fees.percent > 0)
        '手續費 ${plainNumber(s.fees.percent)}% → ${money(s.percentFee)}',
      if (s.fees.fixed > 0) '手續費 ${money(s.fees.fixed)}',
    ],
    '應付 ${money(s.total)}',
  ].join('\n');
}

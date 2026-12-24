import '../schema/shopping_list.dart';

/// 代購清單的分組方式
enum ShoppingGrouping { client, place, date, status }

/// 代購清單的篩選
enum ShoppingFilter { all, todo, bought, unreceived }

/// 一組代購項目
class ShoppingGroup {
  final String title;
  final List<ShoppingItem> items;
  const ShoppingGroup(this.title, this.items);

  int get boughtCount => items.where((i) => i.done).length;

  /// 應收：已買項目的實付 × 數量（日幣）
  double get receivable => items
      .where((i) => i.done)
      .fold(0.0, (sum, i) => sum + (i.paidTotal ?? 0));

  /// 已收：已買且已收款項目的應收
  double get collected => items
      .where((i) => i.done && i.received)
      .fold(0.0, (sum, i) => sum + (i.paidTotal ?? 0));
}

/// 整份清單的摘要
class ShoppingSummary {
  final int total;
  final int bought;

  /// 預算合計（單價 × 數量）
  final double budget;
  final double receivable;
  final double collected;

  const ShoppingSummary({
    required this.total,
    required this.bought,
    required this.budget,
    required this.receivable,
    required this.collected,
  });

  factory ShoppingSummary.of(Iterable<ShoppingItem> items) {
    final group = ShoppingGroup('', items.toList());
    return ShoppingSummary(
      total: group.items.length,
      bought: group.boughtCount,
      budget: group.items.fold(0.0, (s, i) => s + (i.budgetTotal ?? 0)),
      receivable: group.receivable,
      collected: group.collected,
    );
  }
}

/// 沒有委託人的項目（自己的）
const String ownClientLabel = '自己';
const String noPlaceLabel = '未指定';

/// 地點有兩個以上候選景點的代購，依地點分組時歸在這一組
const String multiPlaceLabel = '多個候選';
const String noDateLabel = '未定哪天';
const String legacyGroupLabel = '其他（沒有核取方塊）';

/// `2027/03/12`
String shoppingDateLabel(DateTime d) =>
    '${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';

bool shoppingMatches(ShoppingItem i, ShoppingFilter f) => switch (f) {
  ShoppingFilter.all => true,
  ShoppingFilter.todo => !i.done,
  ShoppingFilter.bought => i.done,
  // 已買、有委託人、還沒收款
  ShoppingFilter.unreceived => i.done && i.client != null && !i.received,
};

/// 依 [grouping] 分組（組內保留原文順序）。
/// 沒有核取方塊的舊寫法項目不分組，一律放在最後的「其他」組。
List<ShoppingGroup> groupShopping(
  Iterable<ShoppingItem> items,
  ShoppingGrouping grouping, {
  ShoppingFilter filter = ShoppingFilter.all,
}) {
  final shown = [
    for (final i in items)
      if (shoppingMatches(i, filter)) i,
  ];
  final structured = [
    for (final i in shown)
      if (i.hasCheckbox) i,
  ];
  final legacy = [
    for (final i in shown)
      if (!i.hasCheckbox) i,
  ];
  final groups = <ShoppingGroup>[];
  switch (grouping) {
    case ShoppingGrouping.status:
      final todo = [
        for (final i in structured)
          if (!i.done) i,
      ];
      final bought = [
        for (final i in structured)
          if (i.done) i,
      ];
      if (todo.isNotEmpty) groups.add(ShoppingGroup('未買', todo));
      if (bought.isNotEmpty) groups.add(ShoppingGroup('已買', bought));
    case ShoppingGrouping.date:
      final byDate = <DateTime, List<ShoppingItem>>{};
      final undated = <ShoppingItem>[];
      for (final i in structured) {
        final d = i.date;
        if (d == null) {
          undated.add(i);
        } else {
          byDate.putIfAbsent(DateTime(d.year, d.month, d.day), () => []).add(i);
        }
      }
      for (final d in byDate.keys.toList()..sort()) {
        groups.add(ShoppingGroup(shoppingDateLabel(d), byDate[d]!));
      }
      if (undated.isNotEmpty) groups.add(ShoppingGroup(noDateLabel, undated));
    case ShoppingGrouping.client || ShoppingGrouping.place:
      final byKey = <String, List<ShoppingItem>>{};
      for (final i in structured) {
        final key = grouping == ShoppingGrouping.client
            ? (i.client ?? ownClientLabel)
            : (i.placeLinks.length > 1
                  ? multiPlaceLabel
                  : (i.placeName ?? noPlaceLabel));
        byKey.putIfAbsent(key, () => []).add(i);
      }
      // 依第一次出現的順序；「自己」「未指定」排在最後
      final tail = grouping == ShoppingGrouping.client
          ? ownClientLabel
          : noPlaceLabel;
      final keys = byKey.keys.where((k) => k != tail).toList();
      if (byKey.containsKey(tail)) keys.add(tail);
      for (final k in keys) {
        groups.add(ShoppingGroup(k, byKey[k]!));
      }
  }
  if (legacy.isNotEmpty) groups.add(ShoppingGroup(legacyGroupLabel, legacy));
  return groups;
}

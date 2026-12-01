import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/models/budget.dart';
import 'package:vault_trip/models/item_views.dart';
import 'package:vault_trip/services/schema/schema_loader.dart';

void main() {
  final schema = SchemaLoader().parse(
    File('assets/schemas/trip_schema_v1.yml').readAsStringSync(),
  );
  PlaceItemView item({String? budget, bool reserved = false}) => PlaceItemView(
    schema.placeItem,
    {'預算': ?budget, '已預約': reserved ? 'x' : ''},
  );

  test('parseAmount：千分位與空白可解析，其他回傳 null', () {
    expect(parseAmount('12000'), 12000);
    expect(parseAmount(' 12,000 '), 12000);
    expect(parseAmount('1500.5'), 1500.5);
    expect(parseAmount(''), isNull);
    expect(parseAmount(null), isNull);
    expect(parseAmount('約 3000'), isNull);
  });

  test('formatAmount：整數不帶小數、加千分位', () {
    expect(formatAmount(12000), '12,000');
    expect(formatAmount(0), '0');
    expect(formatAmount(1234.5), '1,234.5');
    expect(formatAmount(0.25), '0.25');
  });

  test('budgetUnit 取自 schema', () {
    expect(budgetUnit(schema.placeItem), '円');
  });

  test('summarizeBudget：合計、已預約、未預約；空白與非數字不計入', () {
    final summary = summarizeBudget([
      item(budget: '12000', reserved: true),
      item(budget: '3,000'),
      item(budget: ''),
      item(budget: '約 500'),
      item(),
    ]);
    expect(summary.total, 15000);
    expect(summary.reservedTotal, 12000);
    expect(summary.unreservedTotal, 3000);
    expect(summary.countWithBudget, 2);
    expect(summary.isEmpty, isFalse);
  });

  test('沒有任何預算時 isEmpty', () {
    expect(summarizeBudget([item(), item(budget: '')]).isEmpty, isTrue);
    expect(summarizeBudget(const []).isEmpty, isTrue);
  });
}

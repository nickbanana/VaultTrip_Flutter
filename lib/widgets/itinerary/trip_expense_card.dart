import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/services/itinerary/expenses.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 行程導覽最上面的整趟花費卡片：合計與換算，展開看每天的小計。沒有花費不顯示。
class TripExpenseCard extends StatelessWidget {
  final List<TripDayExpenses> days;
  final ExpenseSchema schema;

  const TripExpenseCard({super.key, required this.days, required this.schema});

  @override
  Widget build(BuildContext context) {
    if (days.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final total = days.fold(0.0, (sum, d) => sum + d.expenses.total);
    final converted = formatConverted(schema, total);
    final categories = categoryTotals(days.map((d) => d.expenses), schema);
    return Card(
      key: const Key('trip-expense-card'),
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        leading: const Icon(Icons.payments_outlined),
        title: Text(
          AppLocalizations.of(context).tripExpenseTotal(schema.keyword),
          style: theme.textTheme.titleMedium,
        ),
        subtitle: Text(
          [formatMoney(schema, total), ?converted].join('（') +
              (converted == null ? '' : '）'),
          key: const Key('trip-expense-total'),
        ),
        children: [
          if (categories.isNotEmpty && !_onlyUncategorized(categories))
            _CategoryBars(
              key: const Key('trip-expense-categories'),
              totals: categories,
              schema: schema,
            ),
          for (final d in days)
            ListTile(
              dense: true,
              title: Text(_plain(d.title)),
              trailing: Text(formatMoney(schema, d.expenses.total)),
            ),
        ],
      ),
    );
  }

  static bool _onlyUncategorized(List<CategoryTotal> t) =>
      t.length == 1 && t.first.isUncategorized;

  static String _plain(String title) =>
      title.replaceFirst(RegExp(r'^#+\s*'), '');
}

/// 依分類的橫條圖：條的長度是佔整趟合計的比例，右邊是金額與百分比
class _CategoryBars extends StatelessWidget {
  final List<CategoryTotal> totals;
  final ExpenseSchema schema;

  const _CategoryBars({super.key, required this.totals, required this.schema});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sum = totals.fold(0.0, (s, t) => s + t.amount);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            AppLocalizations.of(context).expenseByCategory,
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          for (final t in totals)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(t.name)),
                      Text(
                        '${formatMoney(schema, t.amount)}'
                        '（${(t.amount / sum * 100).round()}%）',
                        key: Key('category-total-${t.name}'),
                        style: theme.textTheme.bodyMedium,
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: sum <= 0 ? 0 : t.amount / sum,
                      minHeight: 8,
                      color: t.isUncategorized
                          ? theme.colorScheme.outline
                          : theme.colorScheme.primary,
                      backgroundColor:
                          theme.colorScheme.surfaceContainerHighest,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

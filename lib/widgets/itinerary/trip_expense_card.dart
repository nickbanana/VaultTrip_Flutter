import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/services/itinerary/expenses.dart';

/// 行程頁最上面的整趟花費卡片：合計與換算，展開看每天的小計。沒有花費不顯示。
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
    return Card(
      key: const Key('trip-expense-card'),
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        leading: const Icon(Icons.payments_outlined),
        title: Text(
          '旅途${schema.keyword}合計',
          style: theme.textTheme.titleMedium,
        ),
        subtitle: Text(
          [formatMoney(schema, total), ?converted].join('（') +
              (converted == null ? '' : '）'),
          key: const Key('trip-expense-total'),
        ),
        children: [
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

  static String _plain(String title) =>
      title.replaceFirst(RegExp(r'^#+\s*'), '');
}

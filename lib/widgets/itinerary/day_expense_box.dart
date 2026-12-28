import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/services/itinerary/expenses.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 單日頁的花費卡片：依項目分組列出每一筆（品項與金額），底下是當天合計與換算。
/// 沒有花費時只顯示一個「記一筆」按鈕。
class DayExpenseBox extends StatelessWidget {
  final DayExpenses expenses;
  final ExpenseSchema schema;

  /// 按「記一筆」時呼叫
  final VoidCallback onAdd;

  const DayExpenseBox({
    super.key,
    required this.expenses,
    required this.schema,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final add = TextButton.icon(
      key: const Key('day-expense-add'),
      onPressed: onAdd,
      icon: const Icon(Icons.add, size: 18),
      label: Text(
        AppLocalizations.of(context).expenseAddKeyword(schema.keyword),
      ),
    );
    if (expenses.isEmpty) {
      return Align(alignment: Alignment.centerLeft, child: add);
    }
    final converted = formatConverted(schema, expenses.total);
    return Container(
      key: const Key('day-expense-box'),
      width: double.infinity,
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            AppLocalizations.of(context).expenseTodayKeyword(schema.keyword),
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          for (final group in expenses.groups) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Text(
                    group.title ?? AppLocalizations.of(context).newTripOther,
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                if (group.entries.length > 1)
                  Text(
                    formatMoney(schema, group.subtotal),
                    key: const Key('day-expense-subtotal'),
                    style: theme.textTheme.titleSmall,
                  ),
              ],
            ),
            for (final e in group.entries)
              Padding(
                padding: const EdgeInsets.only(left: 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        [
                          e.label.isEmpty
                              ? AppLocalizations.of(context).expenseNoItem
                              : e.label,
                          if (e.category != null) '· ${e.category}',
                        ].join(' '),
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                    Text(
                      formatMoney(schema, e.amount),
                      style: theme.textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
          ],
          const Divider(height: 16),
          Row(
            children: [
              Text(
                AppLocalizations.of(context).expenseTotal,
                style: theme.textTheme.titleSmall,
              ),
              const Spacer(),
              Text(
                formatMoney(schema, expenses.total),
                key: const Key('day-expense-total'),
                style: theme.textTheme.titleMedium,
              ),
            ],
          ),
          if (converted != null)
            Align(
              alignment: Alignment.centerRight,
              child: Text(
                converted,
                key: const Key('day-expense-converted'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          Align(alignment: Alignment.centerLeft, child: add),
        ],
      ),
    );
  }
}

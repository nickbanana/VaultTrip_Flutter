import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/services/itinerary/expenses.dart';
import 'package:vault_trip/views/itinerary/day_item_actions.dart';
import 'package:vault_trip/widgets/itinerary/itinerary_calendar.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 首頁的記帳卡片：旅途中顯示今天與整趟的花費合計，可「記一筆」到今天，
/// 或選旅途中的其他天補記。旅途結束後只顯示整趟合計；出發前、沒有花費時不顯示。
class HomeExpenseCard extends ConsumerWidget {
  final List<ItineraryNote> notes;
  final VaultSchema schema;
  final DateTime Function() clock;

  const HomeExpenseCard({
    super.key,
    required this.notes,
    required this.schema,
    this.clock = DateTime.now,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final days = collectCalendarDays(notes, schema);
    if (days.isEmpty) return const SizedBox.shrink();
    final now = clock();
    final today = DateTime(now.year, now.month, now.day);
    final first = days.first.date;
    final last = days.last.date;
    if (today.isBefore(first)) return const SizedBox.shrink();
    final inTrip = !today.isAfter(last);

    final all = tripExpenses(notes, schema);
    if (all.isEmpty && !inTrip) return const SizedBox.shrink();
    final expense = schema.dayItem.expenses;
    final tripTotal = all.fold(0.0, (s, d) => s + d.expenses.total);
    final todayTotal = all
        .where((d) => DateUtils.isSameDay(d.date, today))
        .fold(0.0, (s, d) => s + d.expenses.total);
    final editable = {
      for (final d in days)
        if (d.editable) DateTime(d.date.year, d.date.month, d.date.day): d,
    };

    Future<void> record(DateTime date) async {
      final day = editable[date];
      if (day == null) return;
      await DayItemActions(
        ref: ref,
        note: day.note,
        section: day.section!,
        items: day.items!,
        index: day.index!,
        schema: schema,
      ).addExpense(context);
    }

    Future<void> pickDate() async {
      final dates = editable.keys.toList()..sort();
      final initial = dates.lastWhere(
        (d) => !d.isAfter(today),
        orElse: () => dates.first,
      );
      final picked = await showDatePicker(
        context: context,
        initialDate: initial,
        firstDate: dates.first,
        lastDate: dates.last,
        selectableDayPredicate: (d) =>
            editable.containsKey(DateTime(d.year, d.month, d.day)),
        helpText: AppLocalizations.of(
          context,
        ).expensePickDateFor(expense.keyword),
      );
      if (picked == null) return;
      await record(DateTime(picked.year, picked.month, picked.day));
    }

    final theme = Theme.of(context);
    final tripText = formatMoney(expense, tripTotal);
    return Card(
      key: const Key('home-expense-card'),
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.payments_outlined),
                const SizedBox(width: 8),
                Text(expense.keyword, style: theme.textTheme.titleLarge),
              ],
            ),
            const SizedBox(height: 8),
            if (inTrip)
              Text(
                AppLocalizations.of(
                  context,
                ).homeExpenseToday(formatMoney(expense, todayTotal)),
                key: const Key('home-expense-today'),
                style: theme.textTheme.titleMedium,
              ),
            Text(
              AppLocalizations.of(context).homeExpenseTrip(tripText),
              key: const Key('home-expense-trip'),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (inTrip && editable.isNotEmpty) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  FilledButton.icon(
                    key: const Key('home-expense-add'),
                    onPressed: editable.containsKey(today)
                        ? () => record(today)
                        : null,
                    icon: const Icon(Icons.add),
                    label: Text(AppLocalizations.of(context).expenseAdd),
                  ),
                  const SizedBox(width: 8),
                  TextButton.icon(
                    key: const Key('home-expense-pick'),
                    onPressed: pickDate,
                    icon: const Icon(Icons.event),
                    label: Text(AppLocalizations.of(context).expensePickDate),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

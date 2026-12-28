import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/widgets/common/search_fab.dart';
import 'package:vault_trip/widgets/home/countdown_card.dart';
import 'package:vault_trip/widgets/home/home_expense_card.dart';
import 'package:vault_trip/widgets/home/home_shopping_card.dart';
import 'package:vault_trip/widgets/home/home_todo_section.dart';
import 'package:vault_trip/widgets/settings/folder_onboarding.dart';
import 'package:vault_trip/widgets/itinerary/itinerary_calendar.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 首頁：出發前兩天以上顯示倒數；出發前一天起顯示今天與明天的行程
class HomeScreen extends ConsumerWidget {
  /// 測試用：指定「現在」
  final DateTime Function() clock;

  const HomeScreen({super.key, this.clock = DateTime.now});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final hasVault = (settings.value?.vaultPath ?? '').isNotEmpty;
    if (settings.hasValue && !hasVault) {
      return const _Welcome();
    }
    final l10n = AppLocalizations.of(context);
    final notesAsync = ref.watch(parsedNotesProvider);
    final schema = ref.watch(activeSchemaProvider);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.homeTitle)),
      floatingActionButton: const SearchFab(),
      body: notesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, s) => Center(child: Text(l10n.homeError(e))),
        data: (states) {
          if (schema == null) {
            return const Center(child: CircularProgressIndicator());
          }
          final days = collectCalendarDays(
            states.notes.whereType<ItineraryNote>(),
            schema,
          );
          final now = clock();
          final today = DateTime(now.year, now.month, now.day);
          // 用 UTC 算日期差，避免日光節約時間少算一天
          final daysLeft = days.isEmpty
              ? 0
              : _daysBetween(today, days.first.date);
          return RefreshIndicator(
            onRefresh: () =>
                ref.read(parsedNotesProvider.notifier).updateNotes(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
              children: [
                if (states.unreadable.isNotEmpty)
                  _UnreadableNotes(paths: states.unreadable),
                if (daysLeft >= 2)
                  CountdownCard(
                    daysLeft: daysLeft,
                    firstDayLabel: l10n.homeFirstDay(
                      _ymd(days.first.date),
                      l10n.weekdayShort('${days.first.date.weekday}'),
                    ),
                  )
                else ...[
                  _DaySection(
                    label: l10n.homeToday,
                    date: today,
                    days: days,
                    emptyHint: _emptyHint(l10n, days, today, isToday: true),
                  ),
                  _DaySection(
                    label: l10n.homeTomorrow,
                    date: DateTime(today.year, today.month, today.day + 1),
                    days: days,
                    emptyHint: _emptyHint(
                      l10n,
                      days,
                      DateTime(today.year, today.month, today.day + 1),
                      isToday: false,
                    ),
                  ),
                ],
                HomeExpenseCard(
                  notes: states.notes.whereType<ItineraryNote>().toList(),
                  schema: schema,
                  clock: clock,
                ),
                if (schema.itinerary.shoppingHeading != null)
                  HomeShoppingCard(notes: states.notes, schema: schema),
                // 待辦事項：所有行程筆記集中在一處（出發前倒數期間也顯示）
                if (schema.itinerary.todoHeading != null &&
                    states.notes.whereType<ItineraryNote>().isNotEmpty)
                  HomeTodoSection(
                    notes: states.notes.whereType<ItineraryNote>().toList(),
                    schema: schema,
                    clock: clock,
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// 有筆記讀不出來（例如不是 UTF-8）時的提示：其他筆記照常顯示
class _UnreadableNotes extends StatelessWidget {
  final List<String> paths;
  const _UnreadableNotes({required this.paths});

  @override
  Widget build(BuildContext context) => Card(
    key: const Key('home-unreadable'),
    child: ListTile(
      leading: Icon(
        Icons.warning_amber,
        color: Theme.of(context).colorScheme.error,
      ),
      title: Text(
        AppLocalizations.of(context).homeUnreadableTitle(paths.length),
      ),
      subtitle: Text(
        AppLocalizations.of(context).homeUnreadableBody(paths.join('、')),
      ),
    ),
  );
}

/// 這天沒有行程時顯示的說明；行程尚未開始或已結束時，說明整趟旅程的狀態
String _emptyHint(
  AppLocalizations l10n,
  List<CalendarDay> days,
  DateTime date, {
  required bool isToday,
}) {
  final which = isToday
      ? l10n.homeTodayInSentence
      : l10n.homeTomorrowInSentence;
  if (days.isEmpty) return l10n.homeNoNotes;
  final first = days.first.date;
  final last = days.last.date;
  if (date.isBefore(first)) {
    final left = _daysBetween(date, first);
    return l10n.homeNotStarted(which, _ymd(first), left);
  }
  if (date.isAfter(last)) return l10n.homeTripEnded(_ymd(last));
  return l10n.homeNothingPlanned(which);
}

String _ymd(DateTime d) => '${d.year}/${d.month}/${d.day}';

int _daysBetween(DateTime from, DateTime to) => DateTime.utc(
  to.year,
  to.month,
  to.day,
).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

class _DaySection extends StatelessWidget {
  final String label;
  final DateTime date;
  final List<CalendarDay> days;
  final String emptyHint;

  const _DaySection({
    required this.label,
    required this.date,
    required this.days,
    required this.emptyHint,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final entries = days.where((d) => d.date == date).toList();
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: label,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  TextSpan(
                    text: '  ${_ymd(date)}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (entries.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  emptyHint,
                  style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                ),
              ),
            )
          else
            for (final day in entries) CalendarDayCard(day: day),
        ],
      ),
    );
  }
}

/// 還沒選旅途資料夾時的歡迎畫面
class _Welcome extends ConsumerWidget {
  const _Welcome();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.homeTitle)),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.luggage, size: 64, color: theme.colorScheme.primary),
              const SizedBox(height: 16),
              Text(l10n.welcomeTitle, style: theme.textTheme.titleLarge),
              const SizedBox(height: 8),
              Text(
                l10n.welcomeBody,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                icon: const Icon(Icons.folder_open),
                label: Text(l10n.welcomePickFolder),
                onPressed: () => pickFolderWithOnboarding(context, ref),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

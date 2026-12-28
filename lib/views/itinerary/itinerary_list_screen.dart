import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/widgets/common/centered_message.dart';
import 'package:vault_trip/widgets/common/search_fab.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_trip/services/itinerary/note_todos.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import '../../models/parsed_notes.dart';
import '../../providers/schema_provider.dart';
import '../../models/vault_schema.dart';
import '../../services/itinerary/day_list.dart';
import '../../services/itinerary/expenses.dart';
import '../../services/schema/day_structure.dart';
import '../../widgets/itinerary/itinerary_calendar.dart';
import '../../widgets/itinerary/trip_expense_card.dart';
import '../export/export_day_screen.dart';
import 'day_screen.dart';
import 'itinerary_detail_screen.dart';
import 'new_day_actions.dart';
import 'reschedule_actions.dart' show postponeClockProvider;
import 'wishlist_screen.dart';
import 'package:vault_trip/l10n/app_localizations.dart';
import 'package:vault_trip/utils/date_format.dart';

class ItineraryListScreen extends ConsumerStatefulWidget {
  const ItineraryListScreen({super.key});

  @override
  ConsumerState<ItineraryListScreen> createState() =>
      _ItineraryListScreenState();
}

class _ItineraryListScreenState extends ConsumerState<ItineraryListScreen> {
  bool _calendarMode = false;

  /// 已經捲到今天過；之後重新載入或切回清單都停在原本的位置
  bool _shownToday = false;

  @override
  Widget build(BuildContext context) {
    final parsedNotesAsync = ref.watch(parsedNotesProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(AppLocalizations.of(context).navItinerary),
        actions: [
          IconButton(
            key: const Key('list-wishlist'),
            tooltip: AppLocalizations.of(context).wishlistTitle,
            icon: const Icon(Icons.bookmark_border),
            onPressed: () => openWishlist(context),
          ),
          IconButton(
            key: const Key('trips-export'),
            tooltip: AppLocalizations.of(context).itineraryExport,
            icon: const Icon(Icons.ios_share),
            onPressed: () => openExportTripScreen(context),
          ),
          IconButton(
            tooltip: _calendarMode
                ? AppLocalizations.of(context).listModeList
                : AppLocalizations.of(context).listModeCalendar,
            icon: Icon(_calendarMode ? Icons.view_list : Icons.calendar_month),
            onPressed: () => setState(() => _calendarMode = !_calendarMode),
          ),
        ],
      ),
      floatingActionButton: const SearchFab(),
      body: parsedNotesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        data: (states) {
          final itineraryNotes = states.notes
              .whereType<ItineraryNote>()
              .toList();
          final schema = ref.watch(activeSchemaProvider);
          if (itineraryNotes.isEmpty) {
            return Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    AppLocalizations.of(context).itineraryEmpty,
                    textAlign: TextAlign.center,
                  ),
                ),
                if (schema != null)
                  _AddDayButton(notes: const [], schema: schema),
              ],
            );
          }
          if (schema == null) {
            return const Center(child: CircularProgressIndicator());
          }
          if (_calendarMode) {
            if (schema.dayItem.dateKeys == null) {
              return const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(noDayDateMessage),
                ),
              );
            }
            return ItineraryCalendar(
              days: collectCalendarDays(itineraryNotes, schema),
              todos: collectTodos(itineraryNotes, schema),
            );
          }
          return RefreshIndicator(
            onRefresh: () =>
                ref.read(parsedNotesProvider.notifier).updateNotes(),
            child: _DayList(
              notes: itineraryNotes,
              schema: schema,
              scrollToToday: !_shownToday,
              onShown: () => _shownToday = true,
            ),
          );
        },
        error: (e, s) => CenteredMessage(
          AppLocalizations.of(context).homeError(e),
          padding: 16,
        ),
      ),
    );
  }
}

/// 旅途花費，接著依日期列出每一天；點了進單日頁。
/// 寫了好幾天的筆記有自己的標題，點了進整份（航班、住宿、備註等都在那裡編輯）。
class _DayList extends ConsumerStatefulWidget {
  final List<ItineraryNote> notes;
  final VaultSchema schema;
  final bool scrollToToday;
  final VoidCallback onShown;
  const _DayList({
    required this.notes,
    required this.schema,
    required this.scrollToToday,
    required this.onShown,
  });

  @override
  ConsumerState<_DayList> createState() => _DayListState();
}

class _DayListState extends ConsumerState<_DayList> {
  final _todayKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    if (!widget.scrollToToday) return;
    // 旅途期間打開時捲到今天
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.onShown();
      final today = _todayKey.currentContext;
      if (today != null) Scrollable.ensureVisible(today, alignment: 0.2);
    });
  }

  void _openNote(ItineraryNote note) => Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => ItineraryDetailScreen(note: note)),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final expenses = widget.schema.dayItem.expenses;
    final list = buildDayList(widget.notes, widget.schema);
    final today = DateUtils.dateOnly(ref.watch(postponeClockProvider)());
    final trip = tripExpenses(widget.notes, widget.schema);
    var foundToday = false;
    return SingleChildScrollView(
      key: const PageStorageKey('day-list'),
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 88),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TripExpenseCard(days: trip, schema: expenses),
          for (final group in list.groups) ...[
            if (group.noteDayCount > 1)
              _NoteHeader(
                note: group.note,
                dayCount: group.noteDayCount,
                onTap: () => _openNote(group.note),
              ),
            for (final day in group.days)
              () {
                final isToday = DateUtils.isSameDay(day.date, today);
                // 同一天可能寫在兩份筆記裡，捲到第一個就好
                final key = isToday && !foundToday ? _todayKey : null;
                foundToday = foundToday || isToday;
                return _DayCard(
                  key: key,
                  day: day,
                  isToday: isToday,
                  noteName: group.noteDayCount > 1 ? null : group.note.title,
                  titles: dayTitles(day.view.content ?? '', expenses),
                );
              }(),
          ],
          _AddDayButton(notes: widget.notes, schema: widget.schema),
          if (list.undated.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 20, 4, 4),
              child: Text(
                AppLocalizations.of(context).itineraryUndated,
                style: theme.textTheme.titleSmall,
              ),
            ),
            for (final note in list.undated)
              _NoteHeader(
                note: note,
                dayCount: dayCountOf(note),
                onTap: () => _openNote(note),
              ),
          ],
        ],
      ),
    );
  }
}

class _AddDayButton extends ConsumerWidget {
  final List<ItineraryNote> notes;
  final VaultSchema schema;
  const _AddDayButton({required this.notes, required this.schema});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Center(
    child: TextButton.icon(
      key: const Key('day-list-add'),
      icon: const Icon(Icons.add),
      label: Text(AppLocalizations.of(context).dayNew),
      onPressed: () => addDayFromList(context, ref, notes, schema),
    ),
  );
}

class _NoteHeader extends StatelessWidget {
  final ItineraryNote note;
  final int dayCount;
  final VoidCallback onTap;
  const _NoteHeader({
    required this.note,
    required this.dayCount,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => ListTile(
    key: Key('day-list-note-${note.filePath}'),
    dense: true,
    contentPadding: const EdgeInsets.fromLTRB(4, 8, 0, 0),
    title: Text(
      note.title,
      style: const TextStyle(fontWeight: FontWeight.bold),
    ),
    subtitle: Text(AppLocalizations.of(context).itineraryDayCount(dayCount)),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(AppLocalizations.of(context).itineraryWhole),
        Icon(Icons.chevron_right),
      ],
    ),
    onTap: onTap,
  );
}

class _DayCard extends StatelessWidget {
  final CalendarDay day;
  final bool isToday;

  /// 只有一天的筆記沒有自己的標題，名稱寫在這裡
  final String? noteName;
  final List<String> titles;

  const _DayCard({
    super.key,
    required this.day,
    required this.isToday,
    required this.noteName,
    required this.titles,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final date = day.date;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 3),
      color: isToday ? scheme.primaryContainer : null,
      child: ListTile(
        key: Key('day-list-${day.note.filePath}-${day.section}-${day.index}'),
        title: Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: shortDateWithWeekday(AppLocalizations.of(context), date),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              if (isToday)
                TextSpan(
                  text: AppLocalizations.of(context).homeToday,
                  style: TextStyle(
                    color: scheme.primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
            ],
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 自己一行：和日期同一行時，名稱稍長就被截斷
            if (noteName != null)
              Text(
                noteName!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
              ),
            Text(
              titles.isEmpty
                  ? AppLocalizations.of(context).itineraryNoItems
                  : titles.join('、'),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => openDayScreen(
          context,
          note: day.note,
          section: day.section!,
          index: day.index!,
        ),
      ),
    );
  }
}

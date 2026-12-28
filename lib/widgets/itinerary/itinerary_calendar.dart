import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_trip/models/item_views.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/views/itinerary/day_screen.dart';
import 'package:vault_trip/services/itinerary/note_todos.dart';
import 'package:vault_trip/widgets/itinerary/day_timeline.dart';
import 'package:vault_trip/widgets/itinerary/day_todo_box.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 行程裡的某一天（來自某份行程筆記的單日項目）
class CalendarDay {
  final DateTime date;
  final ItineraryNote note;
  final DayItemView view;

  /// 這一天在筆記裡的位置：所在區塊（H2）標題、該區塊的單日項目與它在其中的序號。
  /// 有了它才能像行程頁一樣定位到檔案裡的那一天來編輯；沒有就只能看
  final String? section;
  final List<Map<String, dynamic>>? items;
  final int? index;

  const CalendarDay(
    this.date,
    this.note,
    this.view, {
    this.section,
    this.items,
    this.index,
  });

  bool get editable => section != null && items != null && index != null;
}

/// 從所有行程筆記收集有日期的單日項目。
/// 日期依 schema 的日期角色（`day_item.roles.date`，或標題的 `{年}{月}{日}`）取得；
/// 沒有日期角色，或缺漏、不是合法日期的項目略過。
List<CalendarDay> collectCalendarDays(
  Iterable<ItineraryNote> notes,
  VaultSchema schema,
) {
  final days = <CalendarDay>[];
  for (final note in notes) {
    for (final entry in note.data.entries) {
      final value = entry.value;
      if (value is! List) continue;
      final items = [
        for (final item in value)
          if (item is Map<String, dynamic>) item,
      ];
      for (var i = 0; i < items.length; i++) {
        final view = DayItemView(schema.dayItem, items[i]);
        final date = view.date;
        if (date == null) continue;
        days.add(
          CalendarDay(
            date,
            note,
            view,
            section: entry.key,
            items: items,
            index: i,
          ),
        );
      }
    }
  }
  days.sort((a, b) => a.date.compareTo(b.date));
  return days;
}

/// 月曆模式：點日期，下方顯示當天的行程
class ItineraryCalendar extends StatefulWidget {
  final List<CalendarDay> days;

  /// 所有行程筆記的待辦：日期格上標示有未完成待辦涵蓋的日子，選取的日子列出涵蓋它的待辦
  final List<NoteTodo> todos;

  const ItineraryCalendar({
    super.key,
    required this.days,
    this.todos = const [],
  });

  @override
  State<ItineraryCalendar> createState() => _ItineraryCalendarState();
}

class _ItineraryCalendarState extends State<ItineraryCalendar> {
  /// 週日排在最前面（[DateTime.weekday]：7 是週日）
  static const _weekdays = [7, 1, 2, 3, 4, 5, 6];

  late DateTime _month; // 該月 1 號
  DateTime? _selected;

  @override
  void initState() {
    super.initState();
    final today = DateUtils.dateOnly(DateTime.now());
    final days = widget.days;
    DateTime start = today;
    if (days.isNotEmpty) {
      final first = days.first.date;
      final last = days.last.date;
      // 今天在行程範圍內就從今天開始，否則從第一天開始
      start = (today.isBefore(first) || today.isAfter(last)) ? first : today;
    }
    _month = DateTime(start.year, start.month);
    _selected = days.any((d) => d.date == start) ? start : null;
  }

  List<CalendarDay> _daysOn(DateTime date) =>
      widget.days.where((d) => d.date == date).toList();

  /// 可瀏覽的月份範圍：第一天所在月份到最後一天所在月份（沒有行程時只有當月）
  DateTime get _minMonth {
    final first = widget.days.isEmpty ? DateTime.now() : widget.days.first.date;
    return DateTime(first.year, first.month);
  }

  DateTime get _maxMonth {
    final last = widget.days.isEmpty ? DateTime.now() : widget.days.last.date;
    return DateTime(last.year, last.month);
  }

  /// 「回到今天」：今天在可瀏覽範圍內才有意義；
  /// 不在範圍內時改回行程的第一個月（行程尚未開始）或最後一個月（已結束）。
  DateTime get _todayTarget {
    final today = DateUtils.dateOnly(DateTime.now());
    final month = DateTime(today.year, today.month);
    if (month.isBefore(_minMonth)) return widget.days.first.date;
    if (month.isAfter(_maxMonth)) return widget.days.last.date;
    return today;
  }

  void _goToToday() {
    final target = _todayTarget;
    setState(() {
      _month = DateTime(target.year, target.month);
      _selected = target;
    });
  }

  bool _canChangeMonth(int delta) {
    final target = DateTime(_month.year, _month.month + delta);
    return !target.isBefore(_minMonth) && !target.isAfter(_maxMonth);
  }

  void _changeMonth(int delta) {
    if (!_canChangeMonth(delta)) return;
    setState(() {
      _month = DateTime(_month.year, _month.month + delta);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final today = DateUtils.dateOnly(DateTime.now());
    final daysInMonth = DateUtils.getDaysInMonth(_month.year, _month.month);
    final leading = _month.weekday % 7; // 週日為 0
    final rows = ((leading + daysInMonth) / 7).ceil();
    final planned = {
      for (final d in widget.days)
        if (d.date.year == _month.year && d.date.month == _month.month)
          d.date.day,
    };
    final selectedDays = _selected == null
        ? <CalendarDay>[]
        : _daysOn(_selected!);
    final todoDays = openTodoDaysInMonth(
      widget.todos,
      _month.year,
      _month.month,
    );

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragEnd: (details) {
        final v = details.primaryVelocity ?? 0;
        if (v < -300) _changeMonth(1);
        if (v > 300) _changeMonth(-1);
      },
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                tooltip: AppLocalizations.of(context).calendarPrevMonth,
                icon: const Icon(Icons.chevron_left),
                onPressed: _canChangeMonth(-1) ? () => _changeMonth(-1) : null,
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    AppLocalizations.of(
                      context,
                    ).yearMonth('${_month.year}', '${_month.month}'),
                    style: theme.textTheme.titleMedium,
                  ),
                  IconButton(
                    tooltip: AppLocalizations.of(context).calendarToday,
                    icon: const Icon(Icons.today),
                    onPressed: widget.days.isEmpty ? null : _goToToday,
                  ),
                ],
              ),
              IconButton(
                tooltip: AppLocalizations.of(context).calendarNextMonth,
                icon: const Icon(Icons.chevron_right),
                onPressed: _canChangeMonth(1) ? () => _changeMonth(1) : null,
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                for (final w in _weekdays)
                  Expanded(
                    child: Center(
                      child: Text(
                        AppLocalizations.of(context).weekdayShort('$w'),
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Column(
              children: [
                for (var r = 0; r < rows; r++)
                  Row(
                    children: [
                      for (var c = 0; c < 7; c++)
                        Expanded(
                          child: _cell(
                            context,
                            r * 7 + c - leading + 1,
                            daysInMonth,
                            today,
                            planned,
                            todoDays,
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
          const Divider(height: 24),
          Expanded(child: _detail(context, selectedDays)),
        ],
      ),
    );
  }

  Widget _cell(
    BuildContext context,
    int day,
    int daysInMonth,
    DateTime today,
    Set<int> planned,
    Set<int> todoDays,
  ) {
    if (day < 1 || day > daysInMonth) return const SizedBox(height: 48);
    final theme = Theme.of(context);
    final date = DateTime(_month.year, _month.month, day);
    final isSelected = _selected == date;
    final isToday = date == today;
    final hasPlan = planned.contains(day);
    final hasTodo = todoDays.contains(day);
    final dotColor = isSelected
        ? theme.colorScheme.onPrimary
        : theme.colorScheme.primary;
    final todoColor = isSelected
        ? theme.colorScheme.onPrimary
        : theme.colorScheme.tertiary;

    return InkWell(
      borderRadius: BorderRadius.circular(24),
      onTap: () => setState(() => _selected = date),
      child: SizedBox(
        height: 48,
        child: Center(
          child: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isSelected ? theme.colorScheme.primary : null,
              border: isToday && !isSelected
                  ? Border.all(color: theme.colorScheme.primary)
                  : null,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '$day',
                  style: TextStyle(
                    color: isSelected
                        ? theme.colorScheme.onPrimary
                        : hasPlan
                        ? theme.colorScheme.onSurface
                        : theme.colorScheme.onSurfaceVariant,
                    fontWeight: hasPlan ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
                const SizedBox(height: 2),
                // 行程（實心圓點）與待辦（較小的方點）
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: hasPlan ? dotColor : Colors.transparent,
                      ),
                    ),
                    if (hasTodo) ...[
                      const SizedBox(width: 2),
                      Container(
                        key: Key('todo-dot-$day'),
                        width: 4,
                        height: 4,
                        color: todoColor,
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _detail(BuildContext context, List<CalendarDay> selectedDays) {
    if (_selected == null) {
      return Center(child: Text(AppLocalizations.of(context).calendarTapHint));
    }
    final todos = todosCovering(widget.todos, _selected!);
    if (selectedDays.isEmpty && todos.isEmpty) {
      return Center(
        child: Text(AppLocalizations.of(context).calendarNoItinerary),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 88),
      children: [
        // 涵蓋這天的待辦（可能來自不同行程筆記）
        DayTodoBox(todos: todos, showSource: true),
        for (final day in selectedDays) CalendarDayCard(day: day),
      ],
    );
  }
}

/// 某一天的行程卡片：標題、來源筆記、當天內容；點擊進單日頁
class CalendarDayCard extends ConsumerWidget {
  final CalendarDay day;
  const CalendarDayCard({super.key, required this.day});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final schema = ref.watch(activeSchemaProvider);
    final content = day.view.content ?? '';
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: () => openDayScreen(
          context,
          note: day.note,
          section: day.section!,
          index: day.index!,
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      day.view.title.replaceFirst(RegExp(r'^#+\s*'), ''),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const Icon(Icons.chevron_right),
                ],
              ),
              Text(
                day.note.title,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (content.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  // 有位置資訊與 schema 時，時間軸上可以編輯；否則只看
                  child: day.editable && schema != null
                      // 縮小版（唯讀）：點時間軸開單日頁，編輯都在單日頁
                      ? DayContent(
                          content: content,
                          sourcePath: day.note.filePath,
                          onOpenDay: () => openDayScreen(
                            context,
                            note: day.note,
                            section: day.section!,
                            index: day.index!,
                          ),
                        )
                      : DayContent(
                          content: content,
                          sourcePath: day.note.filePath,
                        ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

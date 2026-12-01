import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/widgets/itinerary/itinerary_calendar.dart';

/// 首頁：今天與明天的行程
class HomeScreen extends ConsumerWidget {
  /// 測試用：指定「現在」
  final DateTime Function() clock;

  const HomeScreen({super.key, this.clock = DateTime.now});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notesAsync = ref.watch(parsedNotesProvider);
    final schema = ref.watch(activeSchemaProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('首頁')),
      body: notesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, s) => Center(child: Text('發生錯誤：$e')),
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
          return RefreshIndicator(
            onRefresh: () => ref.read(parsedNotesProvider.notifier).updateNotes(),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _DaySection(
                  label: '今天',
                  date: today,
                  days: days,
                  emptyHint: _emptyHint(days, today, isToday: true),
                ),
                _DaySection(
                  label: '明天',
                  date: DateTime(today.year, today.month, today.day + 1),
                  days: days,
                  emptyHint: _emptyHint(
                    days,
                    DateTime(today.year, today.month, today.day + 1),
                    isToday: false,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// 這天沒有行程時顯示的說明；行程尚未開始或已結束時，說明整趟旅程的狀態
String _emptyHint(List<CalendarDay> days, DateTime date, {required bool isToday}) {
  final which = isToday ? '今天' : '明天';
  if (days.isEmpty) return '沒有找到行程筆記';
  final first = days.first.date;
  final last = days.last.date;
  if (date.isBefore(first)) {
    final left = first.difference(date).inDays;
    return '$which還沒出發，距離第一天（${_ymd(first)}）還有 $left 天';
  }
  if (date.isAfter(last)) return '行程已結束（最後一天是 ${_ymd(last)}）';
  return '$which沒有安排行程';
}

String _ymd(DateTime d) => '${d.year}/${d.month}/${d.day}';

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

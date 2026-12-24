import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/services/itinerary/wishlist.dart';
import 'package:vault_trip/widgets/itinerary/itinerary_calendar.dart';

/// 選好的日子與要帶的景點
@immutable
class WishlistSchedulePick {
  final CalendarDay day;
  final List<WishlistPoint> points;
  const WishlistSchedulePick(this.day, this.points);
}

/// 把待選行程 [trip] 排進某天：選一天、勾選要帶的景點（預設全勾）。
/// 取消回傳 null。
Future<WishlistSchedulePick?> showWishlistScheduleSheet(
  BuildContext context,
  WishlistTrip trip,
) => showModalBottomSheet<WishlistSchedulePick>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => WishlistScheduleSheet(trip: trip),
);

class WishlistScheduleSheet extends ConsumerStatefulWidget {
  final WishlistTrip trip;
  const WishlistScheduleSheet({super.key, required this.trip});

  @override
  ConsumerState<WishlistScheduleSheet> createState() =>
      _WishlistScheduleSheetState();
}

class _WishlistScheduleSheetState extends ConsumerState<WishlistScheduleSheet> {
  CalendarDay? _day;
  late final Set<String> _checked = {
    for (final p in widget.trip.points)
      if (p.defaultChecked) p.name,
  };

  String _dateLabel(DateTime d) => '${d.month}/${d.day}';

  @override
  Widget build(BuildContext context) {
    final schema = ref.watch(activeSchemaProvider);
    final notes = ref.watch(parsedNotesProvider).value?.notes;
    final days = schema == null || notes == null
        ? const <CalendarDay>[]
        : [
            for (final d in collectCalendarDays(
              notes.whereType<ItineraryNote>(),
              schema,
            ))
              if (d.editable) d,
          ];
    final trip = widget.trip;
    final picked = _day;
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.8,
      child: Column(
        children: [
          ListTile(
            title: Text('排進某天：${trip.title}'),
            subtitle: const Text('原本的檔案不會改，那天只多一行連回它的連結'),
          ),
          Expanded(
            child: ListView(
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
                  child: Text('選一天'),
                ),
                if (days.isEmpty)
                  const ListTile(
                    key: Key('wishlist-no-days'),
                    title: Text('還沒有可以加的日子（行程要有日期）'),
                  ),
                RadioGroup<CalendarDay>(
                  groupValue: picked,
                  onChanged: (v) => setState(() => _day = v),
                  child: Column(
                    children: [
                      for (final d in days)
                        RadioListTile<CalendarDay>(
                          key: Key(
                            'wishlist-day-${d.note.title}-${d.date.month}-${d.date.day}',
                          ),
                          dense: true,
                          value: d,
                          title: Text(
                            '${_dateLabel(d.date)}　${d.view.title.replaceFirst(RegExp(r'^#+\s*'), '')}',
                          ),
                          subtitle: Text(d.note.title),
                        ),
                    ],
                  ),
                ),
                if (trip.points.isNotEmpty) ...[
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 16, 16, 4),
                    child: Text('要帶哪些點（有景點連結的，當天地圖與代購提醒才抓得到）'),
                  ),
                  for (final p in trip.points)
                    CheckboxListTile(
                      key: Key('wishlist-place-${p.name}'),
                      dense: true,
                      value: _checked.contains(p.name),
                      title: Text(p.name),
                      onChanged: (v) => setState(() {
                        if (v == true) {
                          _checked.add(p.name);
                        } else {
                          _checked.remove(p.name);
                        }
                      }),
                    ),
                ],
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  key: const Key('wishlist-schedule-confirm'),
                  onPressed: picked == null
                      ? null
                      : () => Navigator.of(context).pop(
                          WishlistSchedulePick(picked, [
                            for (final p in trip.points)
                              if (_checked.contains(p.name)) p,
                          ]),
                        ),
                  child: const Text('排進這一天'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

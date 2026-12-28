import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/services/itinerary/wishlist.dart';
import 'package:vault_trip/widgets/itinerary/day_picker_list.dart';
import 'package:vault_trip/widgets/itinerary/itinerary_calendar.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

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
  useRootNavigator: true,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => WishlistScheduleSheet(trip: trip),
);

class WishlistScheduleSheet extends StatefulWidget {
  final WishlistTrip trip;
  const WishlistScheduleSheet({super.key, required this.trip});

  @override
  State<WishlistScheduleSheet> createState() => _WishlistScheduleSheetState();
}

class _WishlistScheduleSheetState extends State<WishlistScheduleSheet> {
  CalendarDay? _day;
  late final Set<String> _checked = {
    for (final p in widget.trip.points)
      if (p.defaultChecked) p.name,
  };

  @override
  Widget build(BuildContext context) {
    final trip = widget.trip;
    final picked = _day;
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.8,
      child: Column(
        children: [
          ListTile(
            title: Text(
              AppLocalizations.of(context).wishScheduleTitle(trip.title),
            ),
            subtitle: Text(AppLocalizations.of(context).wishScheduleHelp),
          ),
          Expanded(
            child: ListView(
              children: [
                Padding(
                  padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
                  child: Text(AppLocalizations.of(context).wishPickDay),
                ),
                DayPickerList(
                  selected: picked,
                  onChanged: (v) => setState(() => _day = v),
                ),
                if (trip.points.isNotEmpty) ...[
                  Padding(
                    padding: EdgeInsets.fromLTRB(16, 16, 16, 4),
                    child: Text(AppLocalizations.of(context).wishWhichPlaces),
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
                  child: Text(AppLocalizations.of(context).wishScheduleThisDay),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

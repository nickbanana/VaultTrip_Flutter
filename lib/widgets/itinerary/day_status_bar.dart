import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/l10n/app_localizations.dart';
import 'package:vault_trip/services/itinerary/day_progress.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/day_time.dart';
import 'package:vault_trip/services/schema/day_timeline.dart';

String _duration(AppLocalizations l10n, int minutes) {
  final (hours, rest) = (minutes ~/ 60, minutes % 60);
  if (hours == 0) return l10n.durationMinutes(rest);
  return rest == 0
      ? l10n.durationHours(hours)
      : l10n.durationHoursMinutes(hours, rest);
}

/// 狀態列的文字。[body] 是算出 [progress] 的那份內容，[stops] 是當天的站數
/// （沒有時間可以推算時顯示）。
String dayStatusText(
  AppLocalizations l10n,
  DayProgress progress,
  DayBody body, {
  required int stops,
}) {
  final name = progress.next?.place.name ?? '';
  final item = progress.item == null
      ? ''
      : plainEventTitle(body.blocks[progress.item!].body);
  final left = _duration(l10n, progress.minutesLeft ?? 0);
  String clock(int? minutes) => ClockTime(minutes ?? 0).format();
  final hasNext = progress.next != null;
  final hotel = progress.returnTo?.name;
  return switch (progress.phase) {
    DayPhase.untimed => l10n.dayMapStops(stops),
    DayPhase.beforeFirst => l10n.dayStatusBeforeFirst(name, left),
    DayPhase.atStop =>
      hasNext
          ? l10n.dayStatusAtStopNext(
              progress.here!.place.name,
              clock(progress.nextAt),
              name,
            )
          : hotel != null
          ? l10n.dayStatusAtStopHotel(progress.here!.place.name, hotel)
          : l10n.dayStatusAtStop(progress.here!.place.name),
    DayPhase.free => l10n.dayStatusFree(name, left),
    DayPhase.heading => l10n.dayStatusHeading(name, left),
    DayPhase.rideSoon => l10n.dayStatusRideSoon(left, item),
    DayPhase.riding => l10n.dayStatusRiding(item, clock(progress.itemEnd)),
    DayPhase.busy =>
      hasNext
          ? l10n.dayStatusBusyNext(item, clock(progress.nextAt), name)
          : l10n.dayStatusBusy(item),
    DayPhase.upcoming => l10n.dayStatusUpcoming(item, left),
    DayPhase.done =>
      hotel != null ? l10n.dayStatusDoneHotel(hotel) : l10n.dayStatusDone,
  };
}

/// 「地圖」檢視裡，地圖和時間軸之間的一列：現在的狀態、到下一站的大眾運輸，
/// 以及當天有幾個景點沒有座標。
class DayStatusBar extends StatelessWidget {
  final String text;

  /// 開到下一站（都走完了就是今晚的飯店）的路線；沒有為 null，不顯示按鈕
  final VoidCallback? onDirections;

  /// 沒給就是「到下一站」
  final String? directionsTooltip;
  final int missingCount;
  final VoidCallback? onMissing;

  const DayStatusBar({
    super.key,
    required this.text,
    this.onDirections,
    this.directionsTooltip,
    this.missingCount = 0,
    this.onMissing,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    return Material(
      key: const Key('day-status'),
      color: theme.colorScheme.surfaceContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 4, 0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (missingCount > 0)
              InkWell(
                key: const Key('day-status-missing'),
                onTap: onMissing,
                child: Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 2),
                  child: Row(
                    children: [
                      Icon(
                        Icons.location_off_outlined,
                        size: 16,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          l10n.mapMissingCount(missingCount),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 40),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      text,
                      key: const Key('day-status-text'),
                      // 倒數多半在句尾，字大時折成兩行，不能截掉
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
                  if (onDirections != null)
                    IconButton(
                      key: const Key('day-status-directions'),
                      tooltip: directionsTooltip ?? l10n.mapNextStopTransit,
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.directions_transit),
                      onPressed: onDirections,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

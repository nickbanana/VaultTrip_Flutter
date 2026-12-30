import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 「地圖」檢視裡，地圖和時間軸之間的一列：現在的狀態、到下一站的大眾運輸，
/// 以及當天有幾個景點沒有座標。
class DayStatusBar extends StatelessWidget {
  final String text;

  /// 開到下一站的路線；沒有下一站為 null，不顯示按鈕
  final VoidCallback? onDirections;
  final int missingCount;
  final VoidCallback? onMissing;

  const DayStatusBar({
    super.key,
    required this.text,
    this.onDirections,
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
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
                  if (onDirections != null)
                    IconButton(
                      key: const Key('day-status-directions'),
                      tooltip: l10n.mapNextStopTransit,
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

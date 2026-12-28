import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 出發前的大型倒數卡片
class CountdownCard extends StatelessWidget {
  /// 距離第一天的天數
  final int daysLeft;

  /// 第一天的日期說明
  final String firstDayLabel;

  const CountdownCard({
    super.key,
    required this.daysLeft,
    required this.firstDayLabel,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onPrimaryContainer;
    return Card(
      color: theme.colorScheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.flight_takeoff, size: 40, color: color),
            const SizedBox(height: 16),
            Text(
              AppLocalizations.of(context).countdownBefore,
              style: theme.textTheme.titleLarge?.copyWith(color: color),
            ),
            // 天數很多或系統字體放大時縮小，避免超出卡片
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '$daysLeft',
                style: theme.textTheme.displayLarge?.copyWith(
                  fontSize: 128,
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
              ),
            ),
            Text(
              AppLocalizations.of(context).countdownDays,
              style: theme.textTheme.headlineSmall?.copyWith(color: color),
            ),
            const SizedBox(height: 24),
            Text(
              firstDayLabel,
              style: theme.textTheme.bodyLarge?.copyWith(color: color),
            ),
          ],
        ),
      ),
    );
  }
}

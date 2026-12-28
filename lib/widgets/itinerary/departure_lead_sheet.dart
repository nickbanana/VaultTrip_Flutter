import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 出門提醒可選的提前分鐘數
const List<int> departureLeadOptions = [15, 30, 60, 90, 120];

/// 問使用者要在項目開始前多久提醒；取消回傳 null
Future<int?> showDepartureLeadSheet(BuildContext context) =>
    showModalBottomSheet<int>(
      context: context,
      useRootNavigator: true,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(title: Text(AppLocalizations.of(context).leadSheetTitle)),
            for (final minutes in departureLeadOptions)
              ListTile(
                key: Key('departure-lead-$minutes'),
                title: Text(_label(minutes)),
                onTap: () => Navigator.of(sheetContext).pop(minutes),
              ),
          ],
        ),
      ),
    );

String _label(int minutes) {
  if (minutes < 60) return '$minutes 分鐘前';
  if (minutes % 60 == 0) return '${minutes ~/ 60} 小時前';
  return '${minutes ~/ 60} 小時 ${minutes % 60} 分鐘前';
}

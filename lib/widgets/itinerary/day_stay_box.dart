import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/services/itinerary/note_stays.dart';
import 'package:vault_trip/services/reminders/reminder_time.dart';
import 'package:vault_trip/services/schema/reminder_zones.dart';
import 'package:vault_trip/services/schema/stay_list.dart';
import 'package:vault_trip/widgets/markdown/vault_markdown.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 單日頁上方的「今晚住宿」卡片：名稱、入住退房、地址、訂房代碼、取消期限。
/// 沒有住宿就不佔空間；地址與訂房代碼可以選取複製。
class DayStayBox extends StatelessWidget {
  final List<NoteStay> stays;

  /// 現在的時間，用來判斷取消期限過了沒（測試可指定）
  final DateTime? now;

  /// 沒對到景點清單的住宿回傳「選景點」要做的事，對到的回傳 null
  final VoidCallback? Function(NoteStay stay)? onLink;

  const DayStayBox({super.key, required this.stays, this.now, this.onLink});

  static String _two(int n) => n.toString().padLeft(2, '0');

  static String _when(DateTime at, bool hasTime, {String? zone}) {
    final date = '${at.month}/${at.day}';
    if (!hasTime) return date;
    final label = reminderZoneLabel(zone);
    return '$date ${_two(at.hour)}:${_two(at.minute)}${label == null ? '' : ' $label'}';
  }

  @override
  Widget build(BuildContext context) {
    if (stays.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final current = now ?? DateTime.now();
    return Container(
      key: const Key('day-stay-box'),
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.tertiaryContainer.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            AppLocalizations.of(context).dayStayTonight,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          for (final (i, s) in stays.indexed) ...[
            if (i > 0) const Divider(height: 16),
            _StayRow(
              stay: s.stay,
              sourcePath: s.note.filePath,
              now: current,
              index: i,
              onLink: onLink?.call(s),
            ),
          ],
        ],
      ),
    );
  }
}

class _StayRow extends StatelessWidget {
  final Stay stay;
  final DateTime now;
  final int index;

  /// 住宿所在的筆記（解析連結用）
  final String sourcePath;

  /// 有給就提示沒對到景點清單
  final VoidCallback? onLink;
  const _StayRow({
    required this.stay,
    required this.sourcePath,
    required this.now,
    required this.index,
    this.onLink,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final inAt = stay.checkIn;
    final outAt = stay.checkOut;
    final cancel = stay.cancelBy;
    final cancelClosed =
        cancel != null &&
        !reminderInstant(
          DateTime(
            cancel.year,
            cancel.month,
            cancel.day,
            stay.cancelByHasTime ? cancel.hour : 23,
            stay.cancelByHasTime ? cancel.minute : 59,
          ),
          stay.cancelZone,
        ).isAfter(now);
    Widget line(IconData icon, String text, {Key? key, TextStyle? style}) =>
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 16, color: theme.colorScheme.onSurfaceVariant),
              const SizedBox(width: 6),
              Expanded(
                child: hasLink(text)
                    ? VaultMarkdownBlock(
                        key: key,
                        data: text,
                        sourcePath: sourcePath,
                      )
                    : SelectableText(text, key: key, style: style),
              ),
            ],
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (stay.linkedName case final linked?)
          VaultMarkdownBlock(
            key: Key('day-stay-name-$index'),
            data: linked,
            sourcePath: sourcePath,
          )
        else
          Text(
            stay.name,
            key: Key('day-stay-name-$index'),
            style: theme.textTheme.titleMedium,
          ),
        if (inAt != null || outAt != null)
          line(
            Icons.login,
            [
              if (inAt != null)
                AppLocalizations.of(
                  context,
                ).stayCheckIn(DayStayBox._when(inAt, stay.checkInHasTime)),
              if (outAt != null)
                AppLocalizations.of(
                  context,
                ).stayCheckOut(DayStayBox._when(outAt, stay.checkOutHasTime)),
            ].join('　'),
            key: Key('day-stay-times-$index'),
          ),
        if (stay.address != null)
          line(
            Icons.place_outlined,
            stay.address!,
            key: Key('day-stay-address-$index'),
          ),
        if (stay.confirmation != null)
          line(
            Icons.confirmation_number_outlined,
            AppLocalizations.of(context).stayConfirmation(stay.confirmation!),
            key: Key('day-stay-code-$index'),
          ),
        if (cancel != null)
          line(
            Icons.event_busy_outlined,
            '${AppLocalizations.of(context).stayCancelBy(DayStayBox._when(cancel, stay.cancelByHasTime, zone: stay.cancelZone))}'
            '${cancelClosed ? AppLocalizations.of(context).dayStayPast : ''}',
            key: Key('day-stay-cancel-$index'),
            style: cancelClosed
                ? theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  )
                : theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.error,
                  ),
          ),
        for (final n in stay.notes) line(Icons.notes, n),
        if (onLink != null)
          Row(
            key: Key('day-stay-unlinked-$index'),
            children: [
              Icon(
                Icons.location_off_outlined,
                size: 16,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  AppLocalizations.of(context).stayUnlinked,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              TextButton(
                key: Key('day-stay-link-$index'),
                onPressed: onLink,
                child: Text(AppLocalizations.of(context).shopPickPlace),
              ),
            ],
          ),
      ],
    );
  }
}

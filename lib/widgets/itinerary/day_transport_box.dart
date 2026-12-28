import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/services/itinerary/note_transports.dart';
import 'package:vault_trip/services/schema/stay_list.dart' show hasLink;
import 'package:vault_trip/services/schema/transport_list.dart';
import 'package:vault_trip/widgets/markdown/vault_markdown.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 單日頁上方的「今天的交通」卡片：名稱、出發與抵達（當地時間）、訂位代號、座位、行李。
/// 當天沒有有訂位的交通就不佔空間；訂位代號、座位可以選取複製。
class DayTransportBox extends StatelessWidget {
  final List<NoteTransport> transports;

  /// 正在看的那天：出發、抵達不是這天時，時間前面會加日期
  final DateTime date;

  const DayTransportBox({
    super.key,
    required this.transports,
    required this.date,
  });

  @override
  Widget build(BuildContext context) {
    if (transports.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Container(
      key: const Key('day-transport-box'),
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            AppLocalizations.of(context).transportToday,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          for (final (i, t) in transports.indexed) ...[
            if (i > 0) const Divider(height: 16),
            _TransportRow(
              transport: t.transport,
              sourcePath: t.note.filePath,
              date: date,
              index: i,
            ),
          ],
        ],
      ),
    );
  }
}

class _TransportRow extends StatelessWidget {
  final Transport transport;
  final String sourcePath;
  final DateTime date;
  final int index;

  const _TransportRow({
    required this.transport,
    required this.sourcePath,
    required this.date,
    required this.index,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget line(IconData icon, String text, {Key? key}) => Padding(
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
                : SelectableText(text, key: key),
          ),
        ],
      ),
    );
    String point(String label, TransportPoint p) => [
      label,
      transportTimeText(p, viewing: date),
      if (p.place != null) p.place!,
    ].join(' ');
    final dep = transport.departure;
    final arr = transport.arrival;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (transport.linkedName case final linked?)
          VaultMarkdownBlock(
            key: Key('day-transport-name-$index'),
            data: linked,
            sourcePath: sourcePath,
          )
        else
          Text(
            transport.name,
            key: Key('day-transport-name-$index'),
            style: theme.textTheme.titleMedium,
          ),
        if (dep != null)
          line(
            Icons.trending_flat,
            point(AppLocalizations.of(context).transportDeparture, dep),
            key: Key('day-transport-departure-$index'),
          ),
        if (arr != null)
          line(
            Icons.flag_outlined,
            point(AppLocalizations.of(context).transportArrival, arr),
            key: Key('day-transport-arrival-$index'),
          ),
        if (transport.confirmation != null)
          line(
            Icons.confirmation_number_outlined,
            AppLocalizations.of(
              context,
            ).transportConfirmation(transport.confirmation!),
            key: Key('day-transport-code-$index'),
          ),
        if (transport.seat != null)
          line(
            Icons.event_seat_outlined,
            AppLocalizations.of(context).transportSeat(transport.seat!),
            key: Key('day-transport-seat-$index'),
          ),
        if (transport.luggage != null)
          line(
            Icons.luggage_outlined,
            AppLocalizations.of(context).transportLuggage(transport.luggage!),
            key: Key('day-transport-luggage-$index'),
          ),
        for (final n in transport.notes) line(Icons.notes, n),
      ],
    );
  }
}

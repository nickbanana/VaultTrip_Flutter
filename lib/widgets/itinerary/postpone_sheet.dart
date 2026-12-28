import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/services/itinerary/postpone.dart';
import 'package:vault_trip/services/schema/day_time.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

const List<int> _presets = [15, 30, 60];
const int _step = 5;
const int _maxMinutes = 12 * 60;

/// 選要順延哪些項目、延多久，即時看到新時間與重疊；取消回傳 null。
/// `picked` 是 [PostponeItem.index]。
Future<({Set<int> picked, int minutes})?> showPostponeSheet(
  BuildContext context, {
  required PostponeDay day,
  required String dateLabel,
}) => showModalBottomSheet<({Set<int> picked, int minutes})>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => _PostponeSheet(day: day, dateLabel: dateLabel),
);

class _PostponeSheet extends StatefulWidget {
  final PostponeDay day;
  final String dateLabel;

  const _PostponeSheet({required this.day, required this.dateLabel});

  @override
  State<_PostponeSheet> createState() => _PostponeSheetState();
}

class _PostponeSheetState extends State<_PostponeSheet> {
  /// 使用者的勾選。延太久而暫時不能延的也留著，時間改短後勾選會回來
  late final Set<int> _picked = {
    for (final item in widget.day.items)
      if (item.tentative) item.index,
  };
  int _minutes = 30;
  bool _custom = false;
  bool _submitted = false;

  void _setMinutes(int value) =>
      setState(() => _minutes = value.clamp(_step, _maxMinutes));

  void _confirm(PostponePreview preview) {
    if (_submitted) return;
    setState(() => _submitted = true);
    Navigator.of(
      context,
    ).pop((picked: preview.times.keys.toSet(), minutes: _minutes));
  }

  @override
  Widget build(BuildContext context) {
    final preview = previewPostpone(
      widget.day,
      picked: _picked,
      minutes: _minutes,
    );
    final count = preview.times.length;
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.8,
      child: Column(
        children: [
          ListTile(
            title: Text(
              AppLocalizations.of(context).postponeTitle(widget.dateLabel),
            ),
            subtitle: Text(AppLocalizations.of(context).postponePreselect),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Wrap(
                spacing: 8,
                children: [
                  for (final m in _presets)
                    ChoiceChip(
                      key: Key('postpone-$m'),
                      label: Text(
                        AppLocalizations.of(context).postponeMinutesShort(m),
                      ),
                      selected: !_custom && _minutes == m,
                      onSelected: (_) => setState(() {
                        _custom = false;
                        _minutes = m;
                      }),
                    ),
                  ChoiceChip(
                    key: const Key('postpone-custom'),
                    label: Text(AppLocalizations.of(context).postponeCustom),
                    selected: _custom,
                    onSelected: (_) => setState(() => _custom = true),
                  ),
                ],
              ),
            ),
          ),
          if (_custom)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  key: const Key('postpone-less'),
                  tooltip: AppLocalizations.of(context).postponeLess(_step),
                  icon: const Icon(Icons.remove),
                  onPressed: _minutes <= _step
                      ? null
                      : () => _setMinutes(_minutes - _step),
                ),
                Text(
                  AppLocalizations.of(context).minutesShort(_minutes),
                  key: const Key('postpone-minutes'),
                ),
                IconButton(
                  key: const Key('postpone-more'),
                  tooltip: AppLocalizations.of(context).postponeMore(_step),
                  icon: const Icon(Icons.add),
                  onPressed: _minutes >= _maxMinutes
                      ? null
                      : () => _setMinutes(_minutes + _step),
                ),
              ],
            ),
          Expanded(
            child: ListView(
              children: [
                for (final item in widget.day.items) _tile(item, preview),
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
                  key: const Key('postpone-confirm'),
                  onPressed: count == 0 || _submitted
                      ? null
                      : () => _confirm(preview),
                  child: Text(
                    count == 0
                        ? AppLocalizations.of(context).postponeNoneSelected
                        : AppLocalizations.of(context).postponeCount(count),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tile(PostponeItem item, PostponePreview preview) {
    final theme = Theme.of(context);
    final to = preview.times[item.index];
    final blocked = preview.blocked[item.index];
    final alternatives = [
      for (final time in item.alternatives)
        if (time != null) formatTimeRange(time),
    ];
    final error = TextStyle(color: theme.colorScheme.error);
    return CheckboxListTile(
      key: Key('postpone-item-${item.index}'),
      controlAffinity: ListTileControlAffinity.leading,
      value: to != null,
      onChanged: blocked != null
          ? null
          : (v) => setState(
              () => v ?? false
                  ? _picked.add(item.index)
                  : _picked.remove(item.index),
            ),
      title: Text('${formatTimeRange(item.time)} ${item.title}'),
      subtitle: to == null && blocked == null && item.alternatives.isEmpty
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (to != null)
                  Text(
                    '→ ${formatTimeRange(to)}',
                    style: TextStyle(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                if (blocked != null) Text(blocked),
                if (item.alternatives.isNotEmpty)
                  Text(
                    [
                      AppLocalizations.of(context).postponeHasBackup,
                      ...alternatives,
                    ].join(' '),
                  ),
                for (final other in preview.overlaps[item.index] ?? const [])
                  Text(
                    AppLocalizations.of(
                      context,
                    ).overlapWith(formatTimeRange(other.time), other.title),
                    style: error,
                  ),
              ],
            ),
    );
  }
}

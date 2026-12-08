import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/day_time.dart';
import 'package:vault_trip/services/schema/day_timeline.dart';
import 'package:vault_trip/widgets/markdown/vault_markdown.dart';

/// 點時間軸上的項目要編輯時的回呼：項目在單日內容的 block index，與當時該項目的原文行
/// （呼叫端用來確認檔案裡的內容沒有被改過）
typedef EditItemCallback =
    Future<void> Function(int blockIndex, List<String> lines);

/// 單日的內容：有行首時間的項目時預設以時間軸顯示，可切換成原本的清單（Markdown）；
/// 沒有任何時間的項目就只顯示 Markdown，不出現切換。唯讀。
class DayContent extends StatefulWidget {
  final String content;

  /// 內容所在筆記的絕對路徑（解析 wikilink 用）
  final String? sourcePath;

  /// 點時間軸上的項目要編輯時呼叫；沒有就只顯示完整內容（唯讀）
  final EditItemCallback? onEditItem;

  const DayContent({
    super.key,
    required this.content,
    required this.sourcePath,
    this.onEditItem,
  });

  @override
  State<DayContent> createState() => _DayContentState();
}

class _DayContentState extends State<DayContent> {
  bool _timeline = true;

  @override
  Widget build(BuildContext context) {
    final body = DayBody.parse(widget.content);
    final markdown = VaultMarkdownBlock(
      data: widget.content,
      sourcePath: widget.sourcePath,
    );
    if (timelineEventsOf(body).isEmpty) return markdown;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            key: const Key('day-view-toggle'),
            style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
            onPressed: () => setState(() => _timeline = !_timeline),
            icon: Icon(
              _timeline ? Icons.view_list_outlined : Icons.schedule,
              size: 18,
            ),
            label: Text(_timeline ? '清單' : '時間軸'),
          ),
        ),
        if (_timeline)
          DayTimeline(
            body: body,
            sourcePath: widget.sourcePath,
            onEditItem: widget.onEditItem,
          )
        else
          markdown,
      ],
    );
  }
}

const double _hourHeight = 56;
const double _gutterWidth = 44;
const double _minEventHeight = 22;

/// 單日時間軸：上方是全日（沒有時間）的內容，下面是依時間排列的項目，
/// 時間重疊的項目並排；沒有結束時間的項目畫 30 分鐘。
/// 點項目：有 [onEditItem] 就交給它編輯，否則顯示完整內容。
class DayTimeline extends StatelessWidget {
  final DayBody body;
  final String? sourcePath;
  final EditItemCallback? onEditItem;

  const DayTimeline({
    super.key,
    required this.body,
    required this.sourcePath,
    this.onEditItem,
  });

  @override
  Widget build(BuildContext context) {
    final slots = layoutTimeline(timelineEventsOf(body));
    final allDay = allDayMarkdownOf(body);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (allDay.isNotEmpty)
          _AllDay(markdown: allDay, sourcePath: sourcePath),
        if (slots.isNotEmpty)
          _Grid(
            slots: slots,
            body: body,
            sourcePath: sourcePath,
            onEditItem: onEditItem,
          ),
      ],
    );
  }
}

class _AllDay extends StatelessWidget {
  final String markdown;
  final String? sourcePath;

  const _AllDay({required this.markdown, required this.sourcePath});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      key: const Key('timeline-all-day'),
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '全日',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          VaultMarkdownBlock(data: markdown, sourcePath: sourcePath),
        ],
      ),
    );
  }
}

class _Grid extends StatelessWidget {
  final List<TimelineSlot> slots;
  final DayBody body;
  final String? sourcePath;
  final EditItemCallback? onEditItem;

  const _Grid({
    required this.slots,
    required this.body,
    required this.sourcePath,
    required this.onEditItem,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    var first = 24 * 60;
    var last = 0;
    for (final slot in slots) {
      if (slot.event.startMinutes < first) first = slot.event.startMinutes;
      if (slot.event.endMinutes > last) last = slot.event.endMinutes;
    }
    // 顯示從最早項目所在的整點，到最晚結束的整點；至少兩小時
    final startHour = first ~/ 60;
    var endHour = (last + 59) ~/ 60;
    if (endHour - startHour < 2) {
      endHour = startHour + 2 > 24 ? 24 : startHour + 2;
    }
    final height = (endHour - startHour) * _hourHeight;
    double top(int minutes) => (minutes - startHour * 60) / 60 * _hourHeight;

    return SizedBox(
      key: const Key('timeline-grid'),
      height: height,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final areaWidth = constraints.maxWidth - _gutterWidth;
          return Stack(
            children: [
              for (var h = startHour; h <= endHour; h++) ...[
                Positioned(
                  left: 0,
                  top: top(h * 60) - 7,
                  width: _gutterWidth - 6,
                  child: Text(
                    '${h.toString().padLeft(2, '0')}:00',
                    textAlign: TextAlign.right,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                Positioned(
                  left: _gutterWidth,
                  right: 0,
                  top: top(h * 60),
                  height: 1,
                  child: ColoredBox(color: theme.dividerColor),
                ),
              ],
              for (final slot in slots)
                Positioned(
                  left: _gutterWidth + areaWidth / slot.columns * slot.column,
                  top: top(slot.event.startMinutes) + 1,
                  width: areaWidth / slot.columns - 2,
                  height: _eventHeight(slot.event),
                  child: _EventBox(
                    event: slot.event,
                    title: plainEventTitle(body.blocks[slot.event.index].body),
                    markdown: unitMarkdownOf(body, slot.event.index),
                    sourcePath: sourcePath,
                    onEdit: onEditItem == null
                        ? null
                        : () => onEditItem!(
                            slot.event.index,
                            body.blocks[slot.event.index].lines,
                          ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  double _eventHeight(TimelineEvent event) {
    final h = (event.endMinutes - event.startMinutes) / 60 * _hourHeight - 2;
    return h < _minEventHeight ? _minEventHeight : h;
  }
}

String _rangeLabel(TimeRange time) {
  final end = time.end;
  return end == null ? '${time.start}' : '${time.start}–$end';
}

class _EventBox extends StatelessWidget {
  final TimelineEvent event;
  final String title;
  final String markdown;
  final String? sourcePath;
  final VoidCallback? onEdit;

  const _EventBox({
    required this.event,
    required this.title,
    required this.markdown,
    required this.sourcePath,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final label = _rangeLabel(event.time);
    return Material(
      color: scheme.primaryContainer,
      borderRadius: BorderRadius.circular(6),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: Key('timeline-event-${event.index}'),
        onTap:
            onEdit ??
            () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              useSafeArea: true,
              showDragHandle: true,
              builder: (_) => Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      VaultMarkdownBlock(
                        data: markdown,
                        sourcePath: sourcePath,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          child: ClipRect(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: title.isEmpty ? label : title,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onPrimaryContainer,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (title.isNotEmpty)
                    TextSpan(
                      text: '  $label',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                ],
              ),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ),
    );
  }
}

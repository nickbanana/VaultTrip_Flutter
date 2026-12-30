import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/providers/day_view_mode_provider.dart';
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/day_time.dart';
import 'package:vault_trip/services/schema/day_timeline.dart';
import 'package:vault_trip/services/schema/item_draft.dart';
import 'package:vault_trip/widgets/markdown/vault_markdown.dart';
import 'package:vault_trip/services/wikilink/wikilink_resolver.dart';
import 'package:vault_trip/widgets/markdown/open_wikilink.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 點時間軸上的項目要編輯時的回呼：項目在單日內容的 block index，與當時該項目的原文行
/// （呼叫端用來確認檔案裡的內容沒有被改過）
typedef EditItemCallback =
    Future<void> Function(int blockIndex, List<String> lines);

/// 點時間軸的空白處要新增項目時的回呼：點到的時間（午夜起算的分鐘，已取整到 15 分鐘）
typedef AddItemCallback = Future<void> Function(int startMinutes);

/// 長按拖曳時間軸上的項目、放開時的回呼：項目的 block index、當時的原文行，
/// 與新的開始時間（午夜起算的分鐘，15 分鐘為單位）；時長不變
typedef MoveItemCallback =
    Future<void> Function(int blockIndex, List<String> lines, int startMinutes);

/// 長按拖曳項目下緣、放開時的回呼：項目的 block index、當時的原文行，
/// 與新的結束時間（午夜起算的分鐘，15 分鐘為單位）；開始時間不變
typedef ResizeItemCallback =
    Future<void> Function(int blockIndex, List<String> lines, int endMinutes);

/// 在檢視 modal 上按「改用」備案時的回呼：主項目的 block index、畫面上這個單位
/// （主項目連同子項目）的原文，與備案行在單位裡的位置（主項目是 0）
typedef UseAlternativeCallback =
    Future<void> Function(int blockIndex, String unitMarkdown, int offset);

/// 點開項目時才問：這一項能不能「就選這天」，不能回傳 null。
/// 要看別天的內容，所以不在畫時間軸時每一項都算
typedef PickOneResolver =
    VoidCallback? Function(int blockIndex, List<String> lines);

/// 單日頁的「地圖」檢視接到時間軸上的東西。index 都是目前畫的內容（[DayContent.body]
/// 或解析 [DayContent.content] 得到的）的 block index。
@immutable
class TimelineMapLink {
  /// 項目在地圖上的編號（`2`、`2–4`）
  final Map<int, String> labels;

  /// 在地圖上有點的項目：第一下選取，再點一下才開檢視 modal
  final Set<int> mapped;
  final int? selected;
  final void Function(int index) onSelect;

  /// 現在（午夜起算的分鐘），畫一條線；不是今天為 null
  final int? nowMinutes;

  /// 掛在項目與現在線上，捲動定位用
  final Key Function(int index) itemKey;
  final Key? nowKey;

  const TimelineMapLink({
    required this.labels,
    required this.mapped,
    required this.selected,
    required this.onSelect,
    required this.nowMinutes,
    required this.itemKey,
    required this.nowKey,
  });

  /// 點 [index] 時改成選取；已經選取、或地圖上沒有點就回傳 null（照常開 modal）
  VoidCallback? selectOf(int index) =>
      mapped.contains(index) && selected != index
      ? () => onSelect(index)
      : null;
}

/// 單日的內容：有行首時間的項目時預設以時間軸顯示，可切換成原本的清單（Markdown）；
/// 沒有任何時間的項目就只顯示 Markdown，不出現切換。唯讀。
class DayContent extends StatefulWidget {
  final String content;

  /// 內容所在筆記的絕對路徑（解析 wikilink 用）
  final String? sourcePath;

  /// 點時間軸上的項目要編輯時呼叫；沒有就只顯示完整內容（唯讀）
  final EditItemCallback? onEditItem;

  /// 檢視 modal 上按「新增待辦」時呼叫（block index 與當時該項目的原文行）；沒有就不顯示按鈕
  final EditItemCallback? onAddTodo;

  /// 檢視 modal 上按「出門提醒」時呼叫（參數同 [onAddTodo]）；沒有就不顯示按鈕。只有有時間的項目才有
  final EditItemCallback? onAddDeparture;

  /// 點時間軸空白處要新增項目時呼叫；沒有就不能從時間軸新增
  final AddItemCallback? onAddItem;

  /// 長按拖曳時間軸上的項目換時間時呼叫；沒有就不能拖曳
  final MoveItemCallback? onMoveItem;

  /// 長按拖曳項目下緣調整時長時呼叫；沒有就不能調整
  final ResizeItemCallback? onResizeItem;

  /// 檢視 modal 上改用某個備案時呼叫；沒有就只列出備案
  final UseAlternativeCallback? onUseAlternative;

  /// 檢視 modal「⋮」選單的「移到別天」「退回待選」「從這一項開始順延」（有時間的項目才有）；
  /// 都是 null 時不顯示選單
  final EditItemCallback? onMoveToDay;
  final EditItemCallback? onReturnToWishlist;
  final EditItemCallback? onPostpone;
  final PickOneResolver? pickOneOf;

  /// 縮小版（唯讀）：點時間軸（項目、全日區）時呼叫，通常是開單日頁；
  /// 沒有編輯回呼時才使用
  final VoidCallback? onOpenDay;

  /// 時間軸每小時的高度
  final double hourHeight;

  /// 固定用這種檢視，不顯示切換鈕（單日頁在頁面最上方切換）；null 就有自己的切換鈕
  final DayViewMode? view;

  /// 接上地圖的編號、選取與現在線（地圖檢視才有）
  final TimelineMapLink? mapLink;

  /// 直接指定要畫的內容（方案檢視用）；指定時不再檢查方案，[content] 是它的原文
  final DayBody? body;

  const DayContent({
    super.key,
    required this.content,
    this.body,
    required this.sourcePath,
    this.onEditItem,
    this.onAddTodo,
    this.onAddDeparture,
    this.onAddItem,
    this.onMoveItem,
    this.onResizeItem,
    this.onUseAlternative,
    this.onMoveToDay,
    this.onReturnToWishlist,
    this.onPostpone,
    this.pickOneOf,
    this.onOpenDay,
    this.hourHeight = defaultTimelineHourHeight,
    this.view,
    this.mapLink,
  });

  @override
  State<DayContent> createState() => _DayContentState();
}

class _DayContentState extends State<DayContent> {
  bool _timeline = true;

  @override
  Widget build(BuildContext context) {
    final body = widget.body ?? DayBody.parse(widget.content);
    final markdown = VaultMarkdownBlock(
      data: widget.content,
      sourcePath: widget.sourcePath,
    );
    final plans = widget.body == null ? body.plansOf() : null;
    if (plans != null) return _buildPlans(context, body, plans);
    final timeline = DayTimeline(
      body: body,
      sourcePath: widget.sourcePath,
      onEditItem: widget.onEditItem,
      onAddTodo: widget.onAddTodo,
      onAddDeparture: widget.onAddDeparture,
      onAddItem: widget.onAddItem,
      onMoveItem: widget.onMoveItem,
      onResizeItem: widget.onResizeItem,
      onUseAlternative: widget.onUseAlternative,
      onMoveToDay: widget.onMoveToDay,
      onReturnToWishlist: widget.onReturnToWishlist,
      onPostpone: widget.onPostpone,
      pickOneOf: widget.pickOneOf,
      onOpenDay: widget.onOpenDay,
      hourHeight: widget.hourHeight,
      mapLink: widget.mapLink,
    );
    final view = widget.view;
    // 地圖檢視沒有時間的日子也用時間軸的樣式（只有全日區），才點得到項目
    if (view == DayViewMode.map) return timeline;
    if (timelineEventsOf(body).isEmpty) return markdown;
    if (view != null) return view == DayViewMode.list ? markdown : timeline;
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
            label: Text(
              _timeline
                  ? AppLocalizations.of(context).timelineList
                  : AppLocalizations.of(context).timelineTimeline,
            ),
          ),
        ),
        if (_timeline) timeline else markdown,
      ],
    );
  }
}

extension on _DayContentState {
  /// 有方案的一天（縮小版）：標示方案數，或已採用的方案；已採用時畫共用項目加上
  /// 該方案的內容，沒有採用就只列共用項目，點了開單日頁
  Widget _buildPlans(BuildContext context, DayBody body, DayPlans plans) {
    final adopted = plans.plans.where((p) => p.adopted).firstOrNull;
    final label = adopted == null
        ? AppLocalizations.of(context).plansCount(plans.plans.length)
        : '${AppLocalizations.of(context).planAdopted(adopted.id)}'
              '${adopted.condition == null ? '' : '（${adopted.condition}）'}';
    final badge = Align(
      alignment: Alignment.centerLeft,
      child: ActionChip(
        key: const Key('day-plans-badge'),
        visualDensity: VisualDensity.compact,
        avatar: Icon(adopted == null ? Icons.alt_route : Icons.check, size: 18),
        label: Text(label),
        onPressed: widget.onOpenDay,
      ),
    );
    final PlanView? view = adopted == null
        ? null
        : body.planView(
            adopted,
            sub: adopted.subPlans.where((p) => p.adopted).firstOrNull,
          );
    final shared = [for (final i in plans.sharedIndexes) body.unitContent(i)];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        badge,
        if (view != null)
          DayContent(
            content: view.body.toText(),
            body: view.body,
            sourcePath: widget.sourcePath,
            onOpenDay: widget.onOpenDay,
            hourHeight: widget.hourHeight,
          )
        else if (shared.isNotEmpty)
          VaultMarkdownBlock(
            data: shared.join('\n'),
            sourcePath: widget.sourcePath,
          ),
      ],
    );
  }
}

/// 時間軸每小時的預設高度（縮小版、行程頁與月曆日卡用）
const double defaultTimelineHourHeight = 56;
const double _gutterWidth = 44;
const double _minEventHeight = 22;

/// 短項目蓋住下一個項目多少以內不用並排
const double _overlapTolerance = 4;

/// 單日時間軸：上方是全日（沒有時間）的內容，下面是依時間排列的項目，
/// 時間重疊的項目並排；沒有結束時間的項目畫 30 分鐘。
/// 點項目（含全日區的項目）：有 [onEditItem] 就交給它編輯，否則顯示完整內容；
/// 點空白處：有 [onAddItem] 就交給它新增，這時上下各多顯示一小時，方便點到最早與最晚項目之外。
class DayTimeline extends StatelessWidget {
  final DayBody body;
  final String? sourcePath;
  final EditItemCallback? onEditItem;
  final EditItemCallback? onAddTodo;
  final EditItemCallback? onAddDeparture;
  final AddItemCallback? onAddItem;
  final MoveItemCallback? onMoveItem;
  final ResizeItemCallback? onResizeItem;
  final UseAlternativeCallback? onUseAlternative;
  final EditItemCallback? onMoveToDay;
  final EditItemCallback? onReturnToWishlist;
  final EditItemCallback? onPostpone;
  final PickOneResolver? pickOneOf;

  /// 縮小版：點項目或全日區時呼叫（沒有 [onEditItem] 時才用）
  final VoidCallback? onOpenDay;
  final double hourHeight;
  final TimelineMapLink? mapLink;

  const DayTimeline({
    super.key,
    required this.body,
    required this.sourcePath,
    this.onEditItem,
    this.onAddTodo,
    this.onAddDeparture,
    this.onAddItem,
    this.onMoveItem,
    this.onResizeItem,
    this.onUseAlternative,
    this.onMoveToDay,
    this.onReturnToWishlist,
    this.onPostpone,
    this.pickOneOf,
    this.onOpenDay,
    this.hourHeight = defaultTimelineHourHeight,
    this.mapLink,
  });

  @override
  Widget build(BuildContext context) {
    final slots = layoutTimeline(
      timelineEventsOf(body),
      // 蓋住下一個項目一點點邊緣還看得清楚，不必為此並排
      minMinutes: (_minEventHeight - _overlapTolerance) / hourHeight * 60,
    );
    final allDay = allDayUnitsOf(body);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (allDay.isNotEmpty)
          _AllDay(
            units: allDay,
            body: body,
            sourcePath: sourcePath,
            onEditItem: onEditItem,
            onAddTodo: onAddTodo,
            onUseAlternative: onUseAlternative,
            onMoveToDay: onMoveToDay,
            onReturnToWishlist: onReturnToWishlist,
            pickOneOf: pickOneOf,
            onOpenDay: onOpenDay,
            mapLink: mapLink,
          ),
        if (slots.isNotEmpty)
          _Grid(
            slots: slots,
            body: body,
            sourcePath: sourcePath,
            onEditItem: onEditItem,
            onAddTodo: onAddTodo,
            onAddDeparture: onAddDeparture,
            onAddItem: onAddItem,
            onMoveItem: onMoveItem,
            onResizeItem: onResizeItem,
            onUseAlternative: onUseAlternative,
            onMoveToDay: onMoveToDay,
            onReturnToWishlist: onReturnToWishlist,
            onPostpone: onPostpone,
            pickOneOf: pickOneOf,
            onOpenDay: onOpenDay,
            hourHeight: hourHeight,
            mapLink: mapLink,
          ),
      ],
    );
  }
}

class _AllDay extends StatelessWidget {
  final List<AllDayUnit> units;
  final DayBody body;
  final String? sourcePath;
  final EditItemCallback? onEditItem;
  final EditItemCallback? onAddTodo;
  final UseAlternativeCallback? onUseAlternative;
  final EditItemCallback? onMoveToDay;
  final EditItemCallback? onReturnToWishlist;
  final PickOneResolver? pickOneOf;
  final VoidCallback? onOpenDay;
  final TimelineMapLink? mapLink;

  const _AllDay({
    required this.units,
    required this.body,
    required this.sourcePath,
    required this.onEditItem,
    required this.onAddTodo,
    required this.onUseAlternative,
    required this.onMoveToDay,
    required this.onReturnToWishlist,
    required this.pickOneOf,
    required this.onOpenDay,
    required this.mapLink,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final box = Container(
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
            AppLocalizations.of(context).itemAllDay,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          for (final unit in units)
            if (unit.isItem && onEditItem != null)
              // 和有時間的項目一樣：點整列先開檢視 modal，按鉛筆才編輯。不能選取文字（選取會吃掉點擊），
              // 標題裡的 wikilink 仍然點得開
              _Linked(
                link: mapLink,
                index: unit.index,
                child: InkWell(
                  key: Key('all-day-item-${unit.index}'),
                  borderRadius: BorderRadius.circular(6),
                  onTap:
                      mapLink?.selectOf(unit.index) ??
                      () => showItemViewDialog(
                        context,
                        label: AppLocalizations.of(context).itemAllDay,
                        markdown: unit.markdown,
                        sourcePath: sourcePath,
                        onEdit: () => onEditItem!(
                          unit.index,
                          body.blocks[unit.index].lines,
                        ),
                        onAddTodo: onAddTodo == null
                            ? null
                            : () => onAddTodo!(
                                unit.index,
                                body.blocks[unit.index].lines,
                              ),
                        onUseAlternative: onUseAlternative == null
                            ? null
                            : (offset) => onUseAlternative!(
                                unit.index,
                                unit.markdown,
                                offset,
                              ),
                        onMoveToDay:
                            onMoveToDay == null || body.isPlanLine(unit.index)
                            ? null
                            : () => onMoveToDay!(
                                unit.index,
                                body.blocks[unit.index].lines,
                              ),
                        onReturnToWishlist:
                            onReturnToWishlist == null ||
                                body.isPlanLine(unit.index)
                            ? null
                            : () => onReturnToWishlist!(
                                unit.index,
                                body.blocks[unit.index].lines,
                              ),
                        onPickOne: body.isPlanLine(unit.index)
                            ? null
                            : pickOneOf?.call(
                                unit.index,
                                body.blocks[unit.index].lines,
                              ),
                      ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (mapLink?.labels[unit.index] case final number?)
                        _MapLabel(number, index: unit.index),
                      Expanded(
                        child: VaultMarkdownBlock(
                          data: unit.markdown,
                          sourcePath: sourcePath,
                          selectable: false,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              VaultMarkdownBlock(data: unit.markdown, sourcePath: sourcePath),
        ],
      ),
    );
    if (onOpenDay == null || onEditItem != null) return box;
    return GestureDetector(
      key: const Key('timeline-all-day-open'),
      behavior: HitTestBehavior.opaque,
      onTap: onOpenDay,
      child: box,
    );
  }
}

class _Grid extends StatelessWidget {
  final List<TimelineSlot> slots;
  final DayBody body;
  final String? sourcePath;
  final EditItemCallback? onEditItem;
  final EditItemCallback? onAddTodo;
  final EditItemCallback? onAddDeparture;
  final AddItemCallback? onAddItem;
  final MoveItemCallback? onMoveItem;
  final ResizeItemCallback? onResizeItem;
  final UseAlternativeCallback? onUseAlternative;
  final EditItemCallback? onMoveToDay;
  final EditItemCallback? onReturnToWishlist;
  final EditItemCallback? onPostpone;
  final PickOneResolver? pickOneOf;
  final VoidCallback? onOpenDay;
  final double hourHeight;
  final TimelineMapLink? mapLink;

  const _Grid({
    required this.slots,
    required this.body,
    required this.sourcePath,
    required this.onEditItem,
    required this.onAddTodo,
    required this.onAddDeparture,
    required this.onAddItem,
    required this.onMoveItem,
    required this.onResizeItem,
    required this.onUseAlternative,
    required this.onMoveToDay,
    required this.onReturnToWishlist,
    required this.onPostpone,
    required this.pickOneOf,
    required this.onOpenDay,
    required this.hourHeight,
    required this.mapLink,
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
    var startHour = first ~/ 60;
    var endHour = (last + 59) ~/ 60;
    if (onAddItem != null) {
      // 可以新增時，上下各多一小時，才點得到最早與最晚項目之外的時間
      if (startHour > 0) startHour -= 1;
      if (endHour < 24) endHour += 1;
    }
    if (endHour - startHour < 2) {
      endHour = startHour + 2 > 24 ? 24 : startHour + 2;
    }
    final height = (endHour - startHour) * hourHeight;
    double top(int minutes) => (minutes - startHour * 60) / 60 * hourHeight;

    // 上下各留一點空間，最上與最下的橫線和時間文字才不會貼在容器邊緣被切到
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: SizedBox(
        key: const Key('timeline-grid'),
        height: height,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final areaWidth = constraints.maxWidth - _gutterWidth;
            return Stack(
              clipBehavior: Clip.none,
              children: [
                if (onAddItem != null)
                  Positioned(
                    key: const Key('timeline-blank'),
                    left: _gutterWidth,
                    right: 0,
                    top: 0,
                    bottom: 0,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapUp: (details) => onAddItem!(
                        minutesAtOffset(
                          offset: details.localPosition.dy,
                          startHour: startHour,
                          hourHeight: hourHeight,
                        ),
                      ),
                    ),
                  ),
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
                    child: _Movable(
                      key: Key('timeline-move-${slot.event.index}'),
                      startMinutes: slot.event.startMinutes,
                      // 最大由 movedRange 決定（結束不超過 24:00）
                      maxStart:
                          movedRange(slot.event.time, 24 * 60)?.start.minutes ??
                          0,
                      enabled:
                          onMoveItem != null &&
                          !slot.event.time.crossesMidnight,
                      height: _eventHeight(slot.event),
                      hourHeight: hourHeight,
                      endMinutes: slot.event.endMinutes,
                      canResize:
                          onResizeItem != null &&
                          !slot.event.time.crossesMidnight,
                      onResized: (end) => onResizeItem!(
                        slot.event.index,
                        body.blocks[slot.event.index].lines,
                        end,
                      ),
                      onMoved: (start) => onMoveItem!(
                        slot.event.index,
                        body.blocks[slot.event.index].lines,
                        start,
                      ),
                      child: _Linked(
                        link: mapLink,
                        index: slot.event.index,
                        child: _EventBox(
                          event: slot.event,
                          mapLabel: mapLink?.labels[slot.event.index],
                          onSelect: mapLink?.selectOf(slot.event.index),
                          title: plainEventTitle(
                            body.blocks[slot.event.index].body,
                          ),
                          markdown: unitMarkdownOf(body, slot.event.index),
                          alternatives: body
                              .alternativesOf(slot.event.index)
                              .length,
                          onUseAlternative: onUseAlternative == null
                              ? null
                              : (offset) => onUseAlternative!(
                                  slot.event.index,
                                  unitMarkdownOf(body, slot.event.index),
                                  offset,
                                ),
                          sourcePath: sourcePath,
                          onEdit: onEditItem == null
                              ? null
                              : () => onEditItem!(
                                  slot.event.index,
                                  body.blocks[slot.event.index].lines,
                                ),
                          onAddTodo: onAddTodo == null
                              ? null
                              : () => onAddTodo!(
                                  slot.event.index,
                                  body.blocks[slot.event.index].lines,
                                ),
                          onAddDeparture: onAddDeparture == null
                              ? null
                              : () => onAddDeparture!(
                                  slot.event.index,
                                  body.blocks[slot.event.index].lines,
                                ),
                          onMoveToDay:
                              onMoveToDay == null ||
                                  body.isPlanLine(slot.event.index)
                              ? null
                              : () => onMoveToDay!(
                                  slot.event.index,
                                  body.blocks[slot.event.index].lines,
                                ),
                          onReturnToWishlist:
                              onReturnToWishlist == null ||
                                  body.isPlanLine(slot.event.index)
                              ? null
                              : () => onReturnToWishlist!(
                                  slot.event.index,
                                  body.blocks[slot.event.index].lines,
                                ),
                          onPostpone:
                              onPostpone == null ||
                                  body.isPlanLine(slot.event.index)
                              ? null
                              : () => onPostpone!(
                                  slot.event.index,
                                  body.blocks[slot.event.index].lines,
                                ),
                          pickOneOf:
                              pickOneOf == null ||
                                  body.isPlanLine(slot.event.index)
                              ? null
                              : () => pickOneOf!(
                                  slot.event.index,
                                  body.blocks[slot.event.index].lines,
                                ),
                          onOpen: onEditItem == null ? onOpenDay : null,
                        ),
                      ),
                    ),
                  ),
                if (mapLink?.nowMinutes case final now?
                    when now >= startHour * 60 && now <= endHour * 60)
                  Positioned(
                    key: const Key('timeline-now'),
                    left: _gutterWidth - 4,
                    right: 0,
                    top: top(now) - 4,
                    height: 8,
                    child: IgnorePointer(child: _NowLine(key: mapLink?.nowKey)),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  double _eventHeight(TimelineEvent event) {
    final h = (event.endMinutes - event.startMinutes) / 60 * hourHeight - 2;
    return h < _minEventHeight ? _minEventHeight : h;
  }
}

/// 項目在地圖上的編號
class _MapLabel extends StatelessWidget {
  final String number;
  final int index;

  _MapLabel(this.number, {required this.index})
    : super(key: Key('timeline-label-$index'));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(right: 6),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.primary,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Text(
        number,
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onPrimary,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// 現在時間線：左端一個圓點，其餘是細線
class _NowLine extends StatelessWidget {
  const _NowLine({super.key});

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.error;
    return Row(
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        Expanded(child: Container(height: 2, color: color)),
      ],
    );
  }
}

/// 接上地圖時：掛捲動定位的 key，選取時加外框；沒有接上就是原本的 [child]
class _Linked extends StatelessWidget {
  final TimelineMapLink? link;
  final int index;
  final Widget child;

  const _Linked({required this.link, required this.index, required this.child});

  @override
  Widget build(BuildContext context) {
    final link = this.link;
    if (link == null) return child;
    final selected = link.selected == index;
    return Semantics(
      key: link.itemKey(index),
      selected: selected,
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          border: selected
              ? Border.all(
                  color: Theme.of(context).colorScheme.primary,
                  width: 2,
                )
              : null,
        ),
        child: child,
      ),
    );
  }
}

class _EventBox extends StatelessWidget {
  final TimelineEvent event;
  final String title;
  final String markdown;
  final String? sourcePath;
  final VoidCallback? onEdit;
  final VoidCallback? onAddTodo;
  final VoidCallback? onAddDeparture;
  final VoidCallback? onMoveToDay;
  final VoidCallback? onReturnToWishlist;
  final VoidCallback? onPostpone;
  final VoidCallback? Function()? pickOneOf;

  /// 備案數；有備案時在標題後面標示
  final int alternatives;
  final void Function(int offset)? onUseAlternative;

  /// 縮小版：點項目就開單日頁（沒有 [onEdit] 時）
  final VoidCallback? onOpen;

  /// 在地圖上的編號；沒有為 null
  final String? mapLabel;

  /// 有的話，點一下只選取、不開檢視 modal
  final VoidCallback? onSelect;

  const _EventBox({
    required this.event,
    required this.title,
    required this.markdown,
    required this.sourcePath,
    required this.onEdit,
    this.alternatives = 0,
    this.onUseAlternative,
    this.onAddTodo,
    this.onAddDeparture,
    this.onMoveToDay,
    this.onReturnToWishlist,
    this.onPostpone,
    this.pickOneOf,
    this.onOpen,
    this.mapLabel,
    this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final label = formatTimeRange(event.time, separator: '–');
    return Material(
      color: scheme.primaryContainer,
      borderRadius: BorderRadius.circular(6),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: Key('timeline-event-${event.index}'),
        // 縮小版（沒有 onEdit、有 onOpen）直接開單日頁；其餘先開檢視 modal，
        // 可編輯時 modal 上有鉛筆
        onTap: onEdit == null && onOpen != null
            ? onOpen
            : onSelect ??
                  () => showItemViewDialog(
                    context,
                    label: label,
                    markdown: markdown,
                    sourcePath: sourcePath,
                    onEdit: onEdit,
                    onAddTodo: onAddTodo,
                    onAddDeparture: onAddDeparture,
                    onMoveToDay: onMoveToDay,
                    onReturnToWishlist: onReturnToWishlist,
                    onPostpone: onPostpone,
                    onPickOne: pickOneOf?.call(),
                    onUseAlternative: onUseAlternative,
                  ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          child: ClipRect(
            child: Text.rich(
              TextSpan(
                children: [
                  if (mapLabel case final number?)
                    WidgetSpan(
                      alignment: PlaceholderAlignment.middle,
                      child: _MapLabel(number, index: event.index),
                    ),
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
                  if (alternatives > 0)
                    TextSpan(
                      text:
                          '  ${AppLocalizations.of(context).alternativesCount(alternatives)}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.tertiary,
                        fontWeight: FontWeight.w700,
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

/// 長按後上下拖曳換時間（吸附 15 分鐘）；放開才呼叫 [onMoved]。拖曳中項目跟著手指並加陰影。
/// 長按才開始拖曳，一般的點擊與捲動不受影響。
/// 有 [canResize] 時，項目下緣中間有一個把手，長按後上下拖曳調整結束時間（[onResized]）。
class _Movable extends StatefulWidget {
  final int startMinutes;
  final int endMinutes;
  final int maxStart;
  final double height;
  final double hourHeight;
  final bool enabled;
  final bool canResize;
  final Future<void> Function(int startMinutes) onMoved;
  final Future<void> Function(int endMinutes) onResized;
  final Widget child;

  const _Movable({
    super.key,
    required this.startMinutes,
    required this.endMinutes,
    required this.maxStart,
    required this.height,
    required this.hourHeight,
    required this.enabled,
    required this.canResize,
    required this.onMoved,
    required this.onResized,
    required this.child,
  });

  @override
  State<_Movable> createState() => _MovableState();
}

class _MovableState extends State<_Movable> {
  static const _step = 15;
  bool _dragging = false;
  int _delta = 0; // 分鐘，已吸附並限制在當天內
  int _grow = 0; // 調整時長：結束時間增加的分鐘數（可為負）

  int _deltaFor(double dy) {
    // 吸附的是目標時間本身（整點與 15 分鐘的倍數），不是移動量，
    // 所以 10:39 能拖到 10:30、10:00，不會卡在 10:24、10:09
    final raw = dy / widget.hourHeight * 60;
    final snapped = ((widget.startMinutes + raw) / _step).round() * _step;
    final target = snapped.clamp(0, widget.maxStart);
    return target - widget.startMinutes;
  }

  /// 結束時間：沒有結束時間的項目照畫出來的時間算；至少比開始晚 15 分鐘、最晚 24:00
  int _growFor(double dy) {
    final raw = dy / widget.hourHeight * 60;
    final snapped = ((widget.endMinutes + raw) / _step).round() * _step;
    final earliest = widget.startMinutes + _step;
    final target = snapped.clamp(
      earliest > 24 * 60 ? 24 * 60 : earliest,
      24 * 60,
    );
    return target - widget.endMinutes;
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled && !widget.canResize) return widget.child;
    final height = widget.height + _grow / 60 * widget.hourHeight;
    final box = SizedBox(height: height, child: widget.child);
    final body = Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          height: height,
          child: widget.enabled
              ? GestureDetector(
                  onLongPressStart: (_) => setState(() {
                    _dragging = true;
                    _delta = 0;
                  }),
                  onLongPressMoveUpdate: (d) =>
                      setState(() => _delta = _deltaFor(d.offsetFromOrigin.dy)),
                  onLongPressCancel: () => setState(() {
                    _dragging = false;
                    _delta = 0;
                  }),
                  onLongPressEnd: (_) {
                    final delta = _delta;
                    setState(() {
                      _dragging = false;
                      _delta = 0;
                    });
                    if (delta != 0) widget.onMoved(widget.startMinutes + delta);
                  },
                  child: _dragging
                      ? Material(
                          elevation: 6,
                          borderRadius: BorderRadius.circular(6),
                          color: Colors.transparent,
                          child: box,
                        )
                      : box,
                )
              : box,
        ),
        if (widget.canResize)
          Positioned(
            left: 0,
            right: 0,
            top: height - 14,
            height: 14,
            child: Center(
              child: GestureDetector(
                key: Key('${(widget.key as ValueKey?)?.value ?? ''}-resize'),
                behavior: HitTestBehavior.opaque,
                onLongPressStart: (_) => setState(() => _grow = 0),
                onLongPressMoveUpdate: (d) =>
                    setState(() => _grow = _growFor(d.offsetFromOrigin.dy)),
                onLongPressCancel: () => setState(() => _grow = 0),
                onLongPressEnd: (_) {
                  final grow = _grow;
                  setState(() => _grow = 0);
                  if (grow != 0) widget.onResized(widget.endMinutes + grow);
                },
                child: SizedBox(
                  width: 48,
                  height: 14,
                  child: Center(
                    child: Container(
                      width: 24,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Theme.of(
                          context,
                        ).colorScheme.onPrimaryContainer.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
    return Transform.translate(
      offset: Offset(0, _delta / 60 * widget.hourHeight),
      child: body,
    );
  }
}

/// 點時間軸或全日區的項目：置中的檢視 modal。
/// 標題是項目名稱（時間是結構資料，不放進標題），下面依序是時間、景點卡片
/// （整行只有一個 wikilink 時）與「說明」（子項目條列，其他連結照常可點）。
/// 有 [onEdit] 時標題列有鉛筆，按了關掉 modal 並進入編輯。
/// 備案另外列出；有 [onUseAlternative] 時每個備案可以改用（主項目有時間、備案沒有
/// 時間的除外，改用了項目會從時間軸上消失）。
Future<void> showItemViewDialog(
  BuildContext context, {
  required String label,
  required String markdown,
  required String? sourcePath,
  VoidCallback? onEdit,
  VoidCallback? onAddTodo,
  VoidCallback? onAddDeparture,
  VoidCallback? onMoveToDay,
  VoidCallback? onReturnToWishlist,
  VoidCallback? onPostpone,
  VoidCallback? onPickOne,
  void Function(int offset)? onUseAlternative,
}) {
  final body = DayBody.parse(markdown);
  final allowMenu =
      !body.isPlanLine(0) &&
      (onMoveToDay != null ||
          onReturnToWishlist != null ||
          onPostpone != null ||
          onPickOne != null);
  final split = splitTitleAndPlace(body.blocks.first.body);
  final text = split.title;
  final place = split.place;
  final title = plainEventTitle(
    text.isEmpty && place != null ? '[[$place]]' : text,
  );
  final alternatives = body.alternativesOf(0);
  final details = _detailMarkdown(body, alternatives);
  return showDialog<void>(
    context: context,
    builder: (dialogContext) {
      final theme = Theme.of(dialogContext);
      return AlertDialog(
        key: const Key('item-view-dialog'),
        title: Row(
          children: [
            Expanded(
              child: _hasLink(text)
                  ? VaultMarkdownBlock(
                      key: const Key('item-view-title'),
                      data: text,
                      sourcePath: sourcePath,
                    )
                  : Text(title, key: const Key('item-view-title')),
            ),
            if (onEdit != null)
              IconButton(
                key: const Key('item-view-edit'),
                tooltip: AppLocalizations.of(context).commonEdit,
                icon: const Icon(Icons.edit_outlined),
                onPressed: () {
                  Navigator.of(dialogContext).pop();
                  onEdit();
                },
              ),
            if (allowMenu)
              PopupMenuButton<String>(
                key: const Key('item-view-more'),
                tooltip: AppLocalizations.of(context).moreOperations,
                onSelected: (value) {
                  Navigator.of(dialogContext).pop();
                  if (value == 'move') {
                    onMoveToDay?.call();
                  } else if (value == 'return') {
                    onReturnToWishlist?.call();
                  } else if (value == 'postpone') {
                    onPostpone?.call();
                  } else if (value == 'pick-one') {
                    onPickOne?.call();
                  }
                },
                itemBuilder: (_) => [
                  if (onMoveToDay != null)
                    PopupMenuItem(
                      key: Key('item-view-move-day'),
                      value: 'move',
                      child: Text(AppLocalizations.of(context).moveToOtherDay),
                    ),
                  if (onReturnToWishlist != null)
                    PopupMenuItem(
                      key: Key('item-view-return-wishlist'),
                      value: 'return',
                      child: Text(
                        AppLocalizations.of(context).returnToWishlist,
                      ),
                    ),
                  if (onPostpone != null)
                    PopupMenuItem(
                      key: Key('item-view-postpone'),
                      value: 'postpone',
                      child: Text(
                        AppLocalizations.of(context).postponeFromHere,
                      ),
                    ),
                  if (onPickOne != null)
                    PopupMenuItem(
                      key: Key('item-view-pick-one'),
                      value: 'pick-one',
                      child: Text(AppLocalizations.of(context).pickThisDay),
                    ),
                ],
              ),
          ],
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  key: const Key('item-view-time'),
                  children: [
                    Icon(
                      Icons.schedule,
                      size: 18,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 8),
                    Text(label),
                  ],
                ),
                if (place != null) ...[
                  const SizedBox(height: 12),
                  Card(
                    key: const Key('item-view-place'),
                    margin: EdgeInsets.zero,
                    child: ListTile(
                      leading: const Icon(Icons.place_outlined),
                      title: Text(
                        AppLocalizations.of(
                          context,
                        ).timelinePlaceLabel(parseLinktext(place).displayText),
                        style: TextStyle(
                          color: theme.colorScheme.primary,
                          decoration: TextDecoration.underline,
                          decorationColor: theme.colorScheme.primary,
                        ),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            key: const Key('item-view-directions'),
                            tooltip: AppLocalizations.of(
                              context,
                            ).navigateTransit,
                            icon: const Icon(Icons.directions_transit),
                            onPressed: () => openPlaceDirections(
                              context,
                              parseLinktext(place),
                              sourcePath: sourcePath,
                            ),
                          ),
                          const Icon(Icons.chevron_right),
                        ],
                      ),
                      onTap: () {
                        Navigator.of(dialogContext).pop();
                        openWikiLink(
                          context,
                          parseLinktext(place),
                          sourcePath: sourcePath,
                        );
                      },
                    ),
                  ),
                ],
                if (details.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(
                    AppLocalizations.of(context).itemNotes,
                    style: theme.textTheme.labelLarge,
                  ),
                  const SizedBox(height: 4),
                  VaultMarkdownBlock(
                    key: const Key('item-view-details'),
                    data: details,
                    sourcePath: sourcePath,
                  ),
                ],
                if (alternatives.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(
                    AppLocalizations.of(context).plansBackup,
                    style: theme.textTheme.labelLarge,
                  ),
                  for (final alternative in alternatives)
                    _AlternativeTile(
                      key: Key('item-view-alternative-${alternative.index}'),
                      body: body,
                      alternative: alternative,
                      sourcePath: sourcePath,
                      onUse:
                          onUseAlternative == null ||
                              (alternative.time == null &&
                                  body.blocks.first.time != null)
                          ? null
                          : () {
                              Navigator.of(dialogContext).pop();
                              onUseAlternative(alternative.index);
                            },
                    ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          if (onAddDeparture != null)
            TextButton.icon(
              key: const Key('item-view-add-departure'),
              onPressed: () {
                Navigator.of(dialogContext).pop();
                onAddDeparture();
              },
              icon: const Icon(Icons.directions_walk),
              label: Text(AppLocalizations.of(context).leaveReminder),
            ),
          if (onAddTodo != null)
            TextButton.icon(
              key: const Key('item-view-add-todo'),
              onPressed: () {
                Navigator.of(dialogContext).pop();
                onAddTodo();
              },
              icon: const Icon(Icons.checklist),
              label: Text(AppLocalizations.of(context).todoAdd),
            ),
          TextButton(
            key: const Key('item-view-close'),
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(AppLocalizations.of(context).commonClose),
          ),
        ],
      );
    },
  );
}

bool _hasLink(String text) => text.contains('[[') || text.contains('](');

/// 檢視 modal 上的一個備案：時間、名稱（連結可點）、它自己的說明，與「改用」
class _AlternativeTile extends StatelessWidget {
  final DayBody body;
  final DayAlternative alternative;
  final String? sourcePath;
  final VoidCallback? onUse;

  const _AlternativeTile({
    super.key,
    required this.body,
    required this.alternative,
    required this.sourcePath,
    required this.onUse,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final time = alternative.time;
    final details = DayBody.dedent([
      for (
        var i = alternative.index + 1;
        i < body.unitEnd(alternative.index);
        i++
      )
        ...body.blocks[i].lines,
    ]);
    return Card(
      margin: const EdgeInsets.only(top: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (time != null)
              Text(
                formatTimeRange(time, separator: '–'),
                style: theme.textTheme.labelMedium,
              ),
            VaultMarkdownBlock(data: alternative.title, sourcePath: sourcePath),
            if (details.isNotEmpty)
              VaultMarkdownBlock(data: details, sourcePath: sourcePath),
            if (onUse != null)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  key: Key('use-alternative-${alternative.index}'),
                  onPressed: onUse,
                  icon: const Icon(Icons.swap_horiz, size: 18),
                  label: Text(AppLocalizations.of(context).plansSwitchTo),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 單位裡第一行以外、不屬於備案的行（子項目），拿掉最外層的縮排後原樣當作 Markdown
String _detailMarkdown(DayBody body, List<DayAlternative> alternatives) {
  final skip = {
    for (final a in alternatives)
      for (var i = a.index; i < body.unitEnd(a.index); i++) i,
  };
  return DayBody.dedent([
    for (var i = 1; i < body.blocks.length; i++)
      if (!skip.contains(i)) ...body.blocks[i].lines,
  ]);
}

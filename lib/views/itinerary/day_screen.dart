import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/services/ai/ai_link.dart';
import 'package:vault_trip/widgets/common/export_menu.dart';
import 'package:vault_trip/models/item_views.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/models/vault_schema.dart';
import 'package:vault_trip/providers/clock_provider.dart';
import 'package:vault_trip/services/itinerary/day_progress.dart';
import 'package:vault_trip/providers/day_view_mode_provider.dart';
import 'package:vault_trip/providers/place_lookup_provider.dart';
import 'package:vault_trip/providers/day_plan_selection_provider.dart';
import 'package:vault_trip/views/itinerary/day_map_page.dart';
import 'package:vault_trip/widgets/itinerary/day_status_bar.dart';
import 'package:vault_trip/widgets/itinerary/day_timeline.dart';
import 'package:vault_trip/widgets/map/day_route_map.dart';
import 'package:vault_trip/widgets/map/map_parts.dart';
import 'package:vault_trip/services/itinerary/day_hotels.dart';
import 'package:vault_trip/services/itinerary/day_places.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' show LatLng;
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/timeline_zoom_provider.dart';
import 'package:vault_trip/services/itinerary/day_sections.dart';
import 'package:vault_trip/services/itinerary/expenses.dart';
import 'package:vault_trip/widgets/itinerary/day_expense_box.dart';
import 'package:vault_trip/services/itinerary/note_shopping.dart';
import 'package:vault_trip/services/itinerary/note_stays.dart';
import 'package:vault_trip/services/itinerary/note_todos.dart';
import 'package:vault_trip/services/itinerary/note_transports.dart';
import 'package:vault_trip/services/itinerary/trip_notes.dart';
import 'package:vault_trip/widgets/itinerary/itinerary_calendar.dart'
    show collectCalendarDays;
import 'package:vault_trip/services/schema/day_body.dart';
import 'package:vault_trip/services/schema/day_timeline.dart'
    show timelineEventsOf;
import 'package:vault_trip/views/export/export_day_screen.dart';
import 'package:vault_trip/views/itinerary/day_item_actions.dart';
import 'package:vault_trip/views/itinerary/itinerary_detail_screen.dart';
import 'package:vault_trip/views/itinerary/reschedule_actions.dart';
import 'package:vault_trip/views/itinerary/show_mode_screen.dart';
import 'package:vault_trip/widgets/itinerary/day_closed_box.dart';
import 'package:vault_trip/widgets/itinerary/day_map_box.dart';
import 'package:vault_trip/widgets/itinerary/day_nearby_box.dart';
import 'package:vault_trip/widgets/itinerary/day_shopping_box.dart';
import 'package:vault_trip/widgets/itinerary/day_sections_box.dart';
import 'package:vault_trip/views/itinerary/stay_link_actions.dart';
import 'package:vault_trip/widgets/itinerary/day_stay_box.dart';
import 'package:vault_trip/widgets/itinerary/day_todo_box.dart';
import 'package:vault_trip/widgets/itinerary/day_transport_box.dart';
import 'package:vault_trip/l10n/app_localizations.dart';
import 'package:vault_trip/utils/date_format.dart';

/// 開某一天的單日頁
Future<void> openDayScreen(
  BuildContext context, {
  required ItineraryNote note,
  required String section,
  required int index,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => DayScreen(note: note, section: section, index: index),
  ),
);

/// 單日頁：一整頁的時間軸，每小時比行程頁的縮小版高，項目看得清楚、也好拖曳。
/// 編輯（點項目、點空白新增、長按拖曳換時間、拖下緣調時長）都在這裡；
/// 可以左右滑動（或用標題列的箭頭）切到旅途的前一天、後一天：
/// 依日期排序，跨過同一份行程的所有區塊與其他行程筆記，所以每份行程只有一天也能滑。
class DayScreen extends ConsumerStatefulWidget {
  /// 進入頁面時的筆記；之後以最新解析的內容為準
  final ItineraryNote note;

  /// 這一天所在的區塊（H2）標題與它在該區塊單日項目裡的序號
  final String section;
  final int index;

  const DayScreen({
    super.key,
    required this.note,
    required this.section,
    required this.index,
  });

  @override
  ConsumerState<DayScreen> createState() => _DayScreenState();
}

/// 「⋮」選單裡不是時間軸大小的項目（大小用 0 以上的序號）
const int _postpone = -1;
const int _wholeNote = -2;

/// 單日頁上的一天：它所在的筆記、區塊與在區塊裡的序號
class _Slot {
  final ItineraryNote note;
  final String section;
  final List<Map<String, dynamic>> items;
  final int index;
  const _Slot(this.note, this.section, this.items, this.index);

  bool isSame(String path, String sec, int i) =>
      note.filePath == path && section == sec && index == i;

  /// 認得「同一天」用：重新載入後序號可能變了，檔案、區塊與標題不變
  String dayKey(ItemSchema schema) =>
      '${note.filePath}|$section|${DayItemView(schema, items[index]).title}';
}

/// 「地圖」檢視的計時：今天每 30 秒重算，別天等到午夜，看不到時停止
enum _ClockMode { off, today, untilMidnight }

class _DayScreenState extends ConsumerState<DayScreen> {
  PageController? _pages;

  /// 上面多一塊地圖時，換天的 [PageView] 不重建
  final GlobalKey _pagesKey = GlobalKey();

  /// 「地圖」檢視選取的項目：block index 與它的文字（不含時間）
  ({int index, String text})? _selected;

  /// 每次選取加一，同一個項目再點一次也會重新對準
  int _focusToken = 0;

  /// 正在看的那一天的項目，捲動定位用
  Map<int, GlobalKey> _itemKeys = {};

  /// 現在時間線，捲動定位用
  final GlobalKey _nowKey = GlobalKey();

  /// 進入頁面或切到「地圖」時要捲到現在一次；之後不再自動捲，才不會打斷編輯
  bool _scrollToNow = true;

  Timer? _clock;
  _ClockMode _clockMode = _ClockMode.off;
  late final AppLifecycleListener _lifecycle;
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        final foreground =
            state == AppLifecycleState.resumed ||
            state == AppLifecycleState.inactive;
        if (foreground == _foreground) return;
        _foreground = foreground;
        if (foreground) {
          // 重畫：時間立刻是新的，計時也重新開始
          setState(() {});
        } else {
          // 進背景後不會再畫下一格，等 build 來停就來不及了
          _runClock(_ClockMode.off);
        }
      },
    );
  }

  DateTime get _now => ref.read(clockProvider)();

  /// 時間到就重畫，讓推算跟著時間走。模式沒變就不重設。
  void _runClock(_ClockMode mode) {
    if (mode == _clockMode) return;
    _clock?.cancel();
    _clockMode = mode;
    final now = _now;
    _clock = switch (mode) {
      _ClockMode.off => null,
      _ClockMode.today => Timer.periodic(
        const Duration(seconds: 30),
        (_) => setState(() {}),
      ),
      _ClockMode.untilMidnight => Timer(
        DateTime(now.year, now.month, now.day + 1).difference(now),
        () => setState(() => _clockMode = _ClockMode.off),
      ),
    };
  }

  void _clearSelection() {
    _selected = null;
    _itemKeys = {};
  }

  late int _page;

  /// 目前顯示的那一天（[_Slot.dayKey]）
  String? _shown;

  @override
  void dispose() {
    _clock?.cancel();
    _lifecycle.dispose();
    _pages?.dispose();
    super.dispose();
  }

  String _plain(String title) => title.replaceFirst(RegExp(r'^#+\s*'), '');

  String _shortDate(DateTime d) =>
      shortDateWithWeekday(AppLocalizations.of(context), d);

  void _go(int page) => _pages?.animateToPage(
    page,
    duration: const Duration(milliseconds: 250),
    curve: Curves.easeOut,
  );

  /// 可以切換的所有天：整個旅途所有行程筆記的單日項目，依日期排序。
  /// 這樣一份行程只有一天（或一個區塊只有一天）時，也能滑到旅途的前後一天。
  /// 找不到這一天（例如標題沒有日期）就退回同一個區塊裡的天。
  List<_Slot> _slots(ItineraryNote note, dynamic schema) {
    final notes = <ItineraryNote>[
      for (final n in ref.watch(parsedNotesProvider).value?.notes ?? const [])
        if (n is ItineraryNote)
          if (n.filePath == note.filePath) note else n,
    ];
    if (!notes.any((n) => n.filePath == note.filePath)) notes.add(note);
    final slots = [
      for (final d in collectCalendarDays(notes, schema))
        _Slot(d.note, d.section!, d.items!, d.index!),
    ];
    final here = slots.indexWhere(
      (s) => s.isSame(note.filePath, widget.section, widget.index),
    );
    if (here >= 0) return slots;
    final items = [
      for (final item in (note.data[widget.section] as List? ?? const []))
        item as Map<String, dynamic>,
    ];
    return [
      for (var i = 0; i < items.length; i++)
        _Slot(note, widget.section, items, i),
    ];
  }

  /// 目前的檢視
  DayViewMode get _view => ref.watch(dayViewModeProvider);

  DayItemActions _actionsOf(_Slot slot, VaultSchema schema) => DayItemActions(
    ref: ref,
    note: slot.note,
    section: slot.section,
    items: slot.items,
    index: slot.index,
    schema: schema,
  );

  DayMapData _mapDataOf(_Slot slot, VaultSchema schema) => DayMapData.of(
    ref,
    content: DayItemView(schema.dayItem, slot.items[slot.index]).content ?? '',
    planKey: '${slot.note.filePath}|${slot.section}|${slot.index}',
    sourcePath: slot.note.filePath,
    hotels: _hotelsOf(slot, schema),
  );

  /// 昨晚與今晚的飯店；住宿找所有行程筆記，連住幾晚的只寫在其中一份
  DayHotels _hotelsOf(_Slot slot, VaultSchema schema) {
    final date = DayItemView(schema.dayItem, slot.items[slot.index]).date;
    final places = ref.watch(tripPlacesProvider);
    if (date == null || places == null) return noHotels;
    final trip = tripNotesWith(
      ref.watch(parsedNotesProvider).value?.notes ?? const [],
      slot.note,
    );
    return hotelsOfDay(
      date: date,
      stays: collectStays(trip, schema),
      listed: places.listed,
      lookup: places.lookup,
    );
  }

  /// 選取的項目還在就回傳它的 block index。內容重新載入後，同一個位置可能換成別的項目，
  /// 所以連文字（不含時間）一起比對。
  int? _selectedIn(DayMapData data) {
    final selected = _selected;
    if (selected == null) return null;
    final blocks = data.body.blocks;
    return selected.index < blocks.length &&
            blocks[selected.index].body == selected.text
        ? selected.index
        : null;
  }

  void _select(DayMapData data, int index, {bool scroll = false}) {
    setState(() {
      _selected = (index: index, text: data.body.blocks[index].body);
      _focusToken++;
    });
    if (scroll) _scrollTo(_itemKeys[index]);
  }

  /// 把 [key] 的項目捲到看得見。只動最近的捲動區：`Scrollable.ensureVisible`
  /// 會連外層換天的 [PageView] 一起捲。
  void _scrollTo(GlobalKey? key) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = key?.currentContext;
      if (!mounted || target == null) return;
      final box = target.findRenderObject();
      if (box == null) return;
      Scrollable.maybeOf(target)?.position.ensureVisible(
        box,
        alignment: 0.3,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  /// 接到時間軸上的編號與選取；[current] 是正在看的那一天
  TimelineMapLink _linkOf(
    DayMapData data, {
    required bool current,
    required bool today,
  }) {
    final route = data.route;
    return TimelineMapLink(
      labels: {for (final i in route.placesByBlock.keys) i: ?route.labelOf(i)},
      mapped: {
        for (final i in route.placesByBlock.keys)
          if (data.pointsOf(i).isNotEmpty) i,
      },
      selected: current ? _selectedIn(data) : null,
      onSelect: (i) => _select(data, i),
      nowMinutes: today ? _minutesOf(_now) : null,
      itemKey: (i) => current
          ? _itemKeys.putIfAbsent(i, GlobalKey.new)
          : ValueKey('timeline-item-$i'),
      nowKey: current ? _nowKey : null,
    );
  }

  static int _minutesOf(DateTime time) => time.hour * 60 + time.minute;

  bool _isToday(_Slot slot, VaultSchema schema) {
    final date = DayItemView(schema.dayItem, slot.items[slot.index]).date;
    final now = _now;
    return date != null &&
        DateTime(date.year, date.month, date.day) ==
            DateTime(now.year, now.month, now.day);
  }

  /// 捲到現在時間線；現在比最後一個項目還晚時沒有線，捲到最後一個項目
  void _scrollToNowOnce(DayMapData data) {
    if (!_scrollToNow) return;
    _scrollToNow = false;
    final now = _minutesOf(_now);
    final events = timelineEventsOf(data.body);
    if (events.isEmpty) return;
    final last = events.reduce((a, b) => a.endMinutes >= b.endMinutes ? a : b);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_nowKey.currentContext != null) {
        _scrollTo(_nowKey);
      } else if (now > last.endMinutes) {
        _scrollTo(_itemKeys[last.index]);
      }
    });
  }

  /// 今天的進度；不是今天、或景點還沒載入為 null
  DayProgress? _progressOf(_Slot slot, VaultSchema schema, DayMapData data) {
    if (!_isToday(slot, schema) || ref.watch(tripPlacesProvider) == null) {
      return null;
    }
    final now = _now;
    final trip = tripNotesWith(
      ref.watch(parsedNotesProvider).value?.notes ?? const [],
      slot.note,
    );
    return dayProgress(
      route: data.route,
      body: data.body,
      nowMinutes: _minutesOf(now),
      departures: departureMinutesOn(now, [
        for (final t in collectTransports(trip, schema)) t.transport,
      ]),
    );
  }

  /// 同一個景點的標記點一次選一站，再點換下一站
  void _tapPin(DayMapData data, String identity) {
    final blocks = {
      for (final s in data.route.stops)
        if (s.place.identity == identity) s.blockIndexes.first,
    }.toList();
    final at = blocks.indexOf(_selectedIn(data) ?? -1);
    _select(data, blocks[(at + 1) % blocks.length], scroll: true);
  }

  void _tapLoose(DayMapData data, ListedPlace place) {
    final block = data.route.placesByBlock.entries
        .where((e) => e.value.any((p) => p.identity == place.identity))
        .firstOrNull
        ?.key;
    if (block == null) {
      // 飯店、方案標題裡的景點，時間軸上沒有對應的項目
      openListedPlace(context, ref, place);
    } else {
      _select(data, block, scroll: true);
    }
  }

  Widget _map(
    _Slot slot,
    VaultSchema schema,
    DayMapData data,
    DayProgress? progress,
  ) {
    final places = ref.watch(tripPlacesProvider);
    if (places == null) return const SizedBox.expand();
    if (places.all.isEmpty) {
      return MapPlaceholder(
        key: const Key('day-map-empty'),
        message: AppLocalizations.of(context).mapNoData,
        height: double.infinity,
      );
    }
    final route = data.route;
    final numbers = <String, List<int>>{};
    for (final s in route.located) {
      (numbers[s.place.identity] ??= []).add(s.number);
    }
    final byIdentity = {
      for (final s in route.located) s.place.identity: s.place,
    };
    final hotels = route.hotelPins;
    final hotelIds = {for (final p in hotels) p.identity};
    final selected = _selectedIn(data);
    LoosePin pin(ListedPlace p, VoidCallback onTap) =>
        (id: p.identity, name: p.name, position: latLngOf(p)!, onTap: onTap);
    return DayRouteMap(
      dayKey: slot.dayKey(schema.dayItem),
      pins: [
        for (final MapEntry(key: id, value: place) in byIdentity.entries)
          (
            id: id,
            label: numbers[id]!.join('·'),
            name: place.name,
            position: latLngOf(place)!,
            onTap: () => _tapPin(data, id),
          ),
      ],
      line: [for (final p in route.path) latLngOf(p)!],
      loose: [
        for (final p in route.loose)
          if (p.point != null && !hotelIds.contains(p.identity))
            pin(p, () => _tapLoose(data, p)),
      ],
      hotels: [for (final p in hotels) pin(p, () => _tapLoose(data, p))],
      unscheduled: [
        for (final u in places.unscheduled)
          if (!hotelIds.contains(u.place.identity))
            pin(
              u.place,
              () => showUnscheduledPlaceSheet(
                context,
                name: u.place.name,
                onDetails: () => openListedPlace(context, ref, u.place),
                onAdd: () =>
                    _actionsOf(slot, schema).addLinkToDay(context, u.wikilink),
              ),
            ),
      ],
      fallback: [for (final p in places.all) latLngOf(p)!],
      focus: selected == null ? const <LatLng>[] : data.pointsOf(selected),
      focusToken: _focusToken,
      dot: switch (progress?.dot) {
        final dot? => (
          from: latLngOf(dot.from.place)!,
          to: latLngOf(dot.to.place)!,
          fraction: dot.fraction,
        ),
        null => null,
      },
      flowing: progress?.flowing ?? false,
    );
  }

  /// 上半：所有天共用的地圖與狀態列。換天只換參數，地圖不重新載入。
  List<Widget> _mapHeader(_Slot slot, VaultSchema schema, double available) {
    final data = _mapDataOf(slot, schema);
    final missing = data.route.missing;
    final progress = _progressOf(slot, schema, data);
    if (progress != null) {
      _scrollToNowOnce(data);
    } else if (ref.watch(tripPlacesProvider) != null) {
      _scrollToNow = false;
    }
    final l10n = AppLocalizations.of(context);
    final returnTo = progress?.returnTo;
    final directions = (progress?.next?.place ?? returnTo)?.view.directionsUri;
    return [
      SizedBox(
        height: math.min(
          (available * 0.4).clamp(180.0, 360.0),
          available * 0.5,
        ),
        child: _map(slot, schema, data, progress),
      ),
      DayStatusBar(
        text: progress == null
            ? l10n.dayMapStops(data.route.stops.length)
            : dayStatusText(
                l10n,
                progress,
                data.body,
                stops: data.route.stops.length,
              ),
        onDirections: directions == null
            ? null
            : () => openDirectionsOrTell(context, directions),
        directionsTooltip: returnTo == null ? null : l10n.mapHotelTransit,
        missingCount: missing.length,
        onMissing: () => showMissingPlacesSheet(
          context,
          ref,
          places: missing,
          schema: schema,
        ),
      ),
    ];
  }

  Widget _viewSwitch(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
    child: SizedBox(
      width: double.infinity,
      child: SegmentedButton<DayViewMode>(
        key: const Key('day-view-mode'),
        showSelectedIcon: false,
        style: SegmentedButton.styleFrom(visualDensity: VisualDensity.compact),
        segments: [
          for (final (mode, label) in [
            (DayViewMode.list, AppLocalizations.of(context).timelineList),
            (
              DayViewMode.timeline,
              AppLocalizations.of(context).timelineTimeline,
            ),
            (DayViewMode.map, AppLocalizations.of(context).dayViewMap),
          ])
            ButtonSegment(
              value: mode,
              // 窄手機加大字級時縮小，不折行
              label: FittedBox(fit: BoxFit.scaleDown, child: Text(label)),
            ),
        ],
        selected: {_view},
        onSelectionChanged: (v) {
          _scrollToNow = true;
          ref.read(dayViewModeProvider.notifier).select(v.first);
        },
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final latest = ref.watch(noteByPathProvider(widget.note.filePath)).value;
    final note = latest is ItineraryNote ? latest : widget.note;
    final schema = ref.watch(activeSchemaProvider);
    if (schema == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    // 換方案後 block index 指的是別的項目
    ref.listen(dayPlanSelectionProvider, (_, _) => setState(_clearSelection));
    final slots = _slots(note, schema);
    final first = slots.indexWhere(
      (s) => s.isSame(widget.note.filePath, widget.section, widget.index),
    );
    if (_pages == null) {
      _page = first < 0 ? 0 : first;
      _pages = PageController(initialPage: _page);
    }
    final pages = _pages!;
    if (slots.isEmpty ||
        !(note.data[widget.section] as List? ?? const []).isNotEmpty &&
            first < 0) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: Text(
            AppLocalizations.of(context).dayGone,
            key: Key('day-screen-gone'),
          ),
        ),
      );
    }
    // 同步進來較早的一天、或少了一天時，頁碼會變：跟著原本那天走
    final shown = _shown;
    if (shown != null &&
        (_page >= slots.length ||
            slots[_page].dayKey(schema.dayItem) != shown)) {
      final moved = slots.indexWhere((s) => s.dayKey(schema.dayItem) == shown);
      if (moved >= 0) {
        _page = moved;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && pages.hasClients) pages.jumpToPage(moved);
        });
      }
    }
    final page = _page.clamp(0, slots.length - 1);
    _shown = slots[page].dayKey(schema.dayItem);
    final shownDay = DayItemView(
      schema.dayItem,
      slots[page].items[slots[page].index],
    );
    final title = _plain(shownDay.title);
    final date = shownDay.date;

    // 看別天時不必一直算，但跨過午夜可能就變成今天
    final live =
        _view == DayViewMode.map &&
        _foreground &&
        TickerMode.valuesOf(context).enabled;
    _runClock(
      !live
          ? _ClockMode.off
          : _isToday(slots[page], schema)
          ? _ClockMode.today
          : _ClockMode.untilMidnight,
    );

    return Scaffold(
      appBar: AppBar(
        // 右邊按鈕多，手機上放不下完整標題：有日期就只顯示「3/14（日）」
        titleSpacing: 0,
        title: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            date == null ? title : _shortDate(date),
            key: const Key('day-screen-title'),
            semanticsLabel: title,
          ),
        ),
        actions: [
          IconButton(
            key: const Key('day-prev'),
            tooltip: AppLocalizations.of(context).dayPrevious,
            icon: const Icon(Icons.chevron_left),
            onPressed: page > 0 ? () => _go(page - 1) : null,
          ),
          IconButton(
            key: const Key('day-next'),
            tooltip: AppLocalizations.of(context).dayNext,
            icon: const Icon(Icons.chevron_right),
            onPressed: page < slots.length - 1 ? () => _go(page + 1) : null,
          ),
          IconButton(
            key: const Key('day-show-mode'),
            tooltip: AppLocalizations.of(context).showModeTitle,
            icon: const Icon(Icons.badge_outlined),
            onPressed: () => openShowModeScreen(
              context,
              note: slots[page].note,
              schema: schema,
              dayItem: slots[page].items[slots[page].index],
            ),
          ),
          ExportMenu(
            key: const Key('day-export'),
            exportLabel: AppLocalizations.of(context).dayExport,
            aiRequest: date == null ? null : AiDays(date, date),
            onExport: () => openExportDayScreen(
              context,
              note: slots[page].note,
              section: slots[page].section,
              index: slots[page].index,
            ),
          ),
          PopupMenuButton<int>(
            key: const Key('day-zoom'),
            tooltip: AppLocalizations.of(context).commonMore,
            icon: const Icon(Icons.more_vert),
            onSelected: (v) {
              if (v >= 0) {
                ref.read(timelineZoomProvider.notifier).select(v);
                return;
              }
              if (v == _wholeNote) {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        ItineraryDetailScreen(note: slots[page].note),
                  ),
                );
                return;
              }
              final slot = slots[page];
              RescheduleActions(
                ref: ref,
                note: slot.note,
                section: slot.section,
                items: slot.items,
                index: slot.index,
                schema: schema,
              ).postpone(context);
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                key: Key('day-postpone'),
                value: _postpone,
                child: Text(AppLocalizations.of(context).dayPostpone),
              ),
              PopupMenuItem(
                key: Key('day-whole-note'),
                value: _wholeNote,
                child: Text(AppLocalizations.of(context).dayWholeNote),
              ),
              const PopupMenuDivider(),
              for (final (i, level) in timelineZoomLevels.indexed)
                CheckedPopupMenuItem(
                  key: Key('day-zoom-$i'),
                  checked: i == ref.read(timelineZoomProvider),
                  value: i,
                  child: Text(
                    AppLocalizations.of(context).dayTimelineZoom(
                      level.label(AppLocalizations.of(context)),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('day-add'),
        icon: const Icon(Icons.add),
        label: Text(AppLocalizations.of(context).itemAdd),
        onPressed: () {
          final slot = slots[page];
          final body = DayBody.parse(
            DayItemView(schema.dayItem, slot.items[slot.index]).content ?? '',
          );
          DayItemActions(
            ref: ref,
            note: slot.note,
            section: slot.section,
            items: slot.items,
            index: slot.index,
            schema: schema,
          ).addItem(context, body.suggestedStart(body.blocks.length).minutes);
        },
      ),
      body: LayoutBuilder(
        builder: (context, constraints) => Column(
          children: [
            _viewSwitch(context),
            if (_view == DayViewMode.map)
              ..._mapHeader(slots[page], schema, constraints.maxHeight),
            Expanded(
              child: PageView.builder(
                key: _pagesKey,
                controller: pages,
                itemCount: slots.length,
                onPageChanged: (p) => setState(() {
                  _page = p;
                  _clearSelection();
                  _shown = slots[p].dayKey(schema.dayItem);
                }),
                itemBuilder: (context, i) {
                  final hourHeight =
                      timelineZoomLevels[ref.watch(timelineZoomProvider)]
                          .hourHeight;
                  if (_view == DayViewMode.map) {
                    final data = _mapDataOf(slots[i], schema);
                    return DayMapPage(
                      key: Key('day-page-$i'),
                      actions: _actionsOf(slots[i], schema),
                      data: data,
                      date: DayItemView(
                        schema.dayItem,
                        slots[i].items[slots[i].index],
                      ).date,
                      hourHeight: hourHeight,
                      link: _linkOf(
                        data,
                        current: i == page,
                        today: _isToday(slots[i], schema),
                      ),
                    );
                  }
                  return _DayPage(
                    note: slots[i].note,
                    section: slots[i].section,
                    items: slots[i].items,
                    index: slots[i].index,
                    pageKey: i,
                    schema: schema,
                    hourHeight: hourHeight,
                    view: _view,
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 當天地圖用的內容：有已採用的方案就只看共用項目加那個方案，否則全部
DayBody _mapBody(DayBody body, DayPlans? plans) {
  if (plans == null) return body;
  for (final plan in plans.plans) {
    if (plan.adopted) {
      final sub = plan.subPlans.where((s) => s.adopted).firstOrNull;
      return body.planView(plan, sub: sub).body;
    }
  }
  return body;
}

class _DayPage extends ConsumerWidget {
  final ItineraryNote note;
  final String section;
  final List<Map<String, dynamic>> items;
  final int index;
  final int pageKey;
  final dynamic schema;
  final double hourHeight;
  final DayViewMode view;

  const _DayPage({
    required this.note,
    required this.section,
    required this.items,
    required this.index,
    required this.pageKey,
    required this.schema,
    required this.hourHeight,
    required this.view,
  });

  /// 對不到景點清單的住宿，地圖檢視不會顯示：可以選一個景點。
  /// 一個景點都沒有時不提示，沒有東西可選。
  VoidCallback? _linkOfStay(
    BuildContext context,
    WidgetRef ref,
    NoteStay stay,
    VaultSchema schema,
  ) {
    final places = ref.watch(tripPlacesProvider);
    return places == null ||
            places.listed.isEmpty ||
            placeOfStay(stay, places.listed, places.lookup) != null
        ? null
        : () => linkStayToPlace(context, ref, stay: stay, schema: schema);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final day = DayItemView(schema.dayItem, items[index]);
    final content = day.content ?? '';
    final actions = DayItemActions(
      ref: ref,
      note: note,
      section: section,
      items: items,
      index: index,
      schema: schema,
    );
    final body = DayBody.parse(content);
    final plans = body.plansOf();
    final dayKey = '${note.filePath}|$section|$index';
    final trip = tripNotesWith(
      ref.watch(parsedNotesProvider).value?.notes ?? const [],
      note,
    );
    return ListView(
      key: Key('day-page-$pageKey'),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 88),
      children: [
        // 公休會打亂當天的安排，放最上面才不會漏看
        if (day.date != null)
          DayClosedBox(body: _mapBody(body, plans), date: day.date!),
        // 待辦與住宿找所有行程筆記：一天一份時，連住幾晚的飯店只寫在其中一份
        if (day.date != null)
          DayTodoBox(
            todos: uniqueTodos(
              todosCovering(collectTodos(trip, schema), day.date!),
            ),
          ),
        if (day.date != null)
          DayStayBox(
            stays: uniqueStays(
              staysOnNight(collectStays(trip, schema), day.date!),
            ),
            onLink: (stay) => _linkOfStay(context, ref, stay, schema),
          ),
        if (day.date != null)
          DayTransportBox(
            date: day.date!,
            transports: uniqueTransports(
              transportsOnDay(collectTransports(trip, schema), day.date!),
            ),
          ),
        DayMapBox(
          body: _mapBody(body, plans),
          dayKey: dayKey,
          onAdd: (link) => actions.addLinkToDay(context, link),
        ),
        DayNearbyBox(
          body: _mapBody(body, plans),
          dayKey: dayKey,
          onAdd: (link) => actions.addLinkToDay(context, link),
        ),
        DayShoppingBox(body: _mapBody(body, plans)),
        if (plans != null)
          actions.buildPlans(
            context,
            body,
            plans,
            hourHeight: hourHeight,
            view: view,
          )
        else if (content.isNotEmpty)
          actions.buildContent(
            context,
            content,
            hourHeight: hourHeight,
            view: view,
          )
        else
          Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Text(
              AppLocalizations.of(context).dayNoItems,
              key: Key('day-empty'),
            ),
          ),
        if (day.date != null)
          DaySectionsBox(
            sections: [
              // 有訂位的交通已經在上面的卡片，不重複列
              ...withoutBookedTransports(
                daySections(note, schema, day.date!),
                schema,
              ),
              ...shoppingNoteSections(
                ref.watch(parsedNotesProvider).value?.notes ?? const [],
                schema,
                day.date!,
              ),
            ],
            sourcePath: note.filePath,
          ),
        DayExpenseBox(
          expenses: expensesOfBody(body, schema.dayItem.expenses),
          schema: schema.dayItem.expenses,
          onAdd: () => actions.addExpense(context),
        ),
      ],
    );
  }
}

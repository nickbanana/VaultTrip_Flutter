import 'dart:math';

import 'package:flutter/foundation.dart';

import '../schema/day_body.dart';
import '../schema/day_timeline.dart';
import '../schema/transport_list.dart';
import 'day_places.dart';
import 'day_route.dart';

/// 出發前多久開始提示、沒有車程時多久前開始移動（分鐘）
const int departureNoticeMinutes = 30;

/// 依行程時間推算的狀態
enum DayPhase {
  /// 沒有任何有時間的項目
  untimed,

  /// 一站都還沒開始
  beforeFirst,

  /// 在某一站
  atStop,

  /// 空檔，離下一站還久
  free,

  /// 該往下一站了
  heading,

  /// 快開車了
  rideSoon,

  /// 車程中
  riding,

  /// 沒連景點的項目進行中（例如午餐）
  busy,

  /// 後面沒有景點了，但還有項目
  upcoming,

  /// 今天結束了
  done,
}

/// 紅點在 [from] 往 [to] 的幾分之幾；停在一站時兩者相同
typedef DotPosition = ({RouteStop from, RouteStop to, double fraction});

@immutable
class DayProgress {
  final DayPhase phase;

  /// [DayPhase.atStop] 時所在的站
  final RouteStop? here;

  /// 下一站（沒有座標的也算）與到達的時間
  final RouteStop? next;
  final int? nextAt;

  /// 還有幾分鐘：[DayPhase.rideSoon]、[DayPhase.upcoming] 是到 [item] 開始，其他是到 [next]
  final int? minutesLeft;

  /// 進行中或即將開始的項目（block index）與它的結束時間
  final int? item;
  final int? itemEnd;

  /// 照時間推算的位置，不是定位；還沒到第一個有座標的站為 null
  final DotPosition? dot;

  /// 該出發或移動中：地圖上要顯示往下一站的流動效果
  final bool flowing;

  /// 後面沒有任何項目了，該回今晚的這間飯店；還沒到、或最後一站就是它時為 null
  final ListedPlace? returnTo;

  const DayProgress({
    required this.phase,
    this.here,
    this.next,
    this.nextAt,
    this.minutesLeft,
    this.item,
    this.itemEnd,
    this.dot,
    this.flowing = false,
    this.returnTo,
  });
}

/// 「搭」開頭但不是搭車的詞
final RegExp _rideStart = RegExp('^搭(?![配檔訕話])');

/// 這個項目是不是車程：「搭」開頭、寫了 `→`，或和當天某筆交通的出發時間相同
bool isRide(String body, int start, Set<int> departures) {
  final title = plainEventTitle(body);
  return _rideStart.hasMatch(title) ||
      title.contains('→') ||
      departures.contains(start);
}

/// [day] 當天出發的交通的出發時間（午夜起算的分鐘），沒寫時間的不算
Set<int> departureMinutesOn(DateTime day, Iterable<Transport> transports) => {
  for (final t in transports)
    if (t.departure case final d?
        when d.hasTime && d.day == DateTime(day.year, day.month, day.day))
      d.at.hour * 60 + d.at.minute,
};

typedef _Unit = ({int index, int start, int end, bool ride});

/// 依 [route] 與 [body]（同一份內容）的時間，推算 [nowMinutes] 時在哪裡、該做什麼。
DayProgress dayProgress({
  required DayRoute route,
  required DayBody body,
  required int nowMinutes,
  Set<int> departures = const {},
}) {
  final now = nowMinutes;
  final units =
      <_Unit>[
        for (final e in timelineEventsOf(body))
          (
            index: e.index,
            start: e.startMinutes,
            end: e.endMinutes,
            ride: isRide(body.blocks[e.index].body, e.startMinutes, departures),
          ),
      ]..sort((a, b) {
        final byStart = a.start.compareTo(b.start);
        return byStart != 0 ? byStart : a.index.compareTo(b.index);
      });
  if (units.isEmpty) return const DayProgress(phase: DayPhase.untimed);

  final arrivals = _arrivals(route, units);
  final next = arrivals.where((s) => s.at > now).firstOrNull;
  final position = _position(arrivals, units, now);

  final active = units.lastWhereOrNull((u) => u.start <= now && now < u.end);
  final coming = units.where((u) => u.start > now).firstOrNull;
  final here = active == null
      ? null
      : route.stops
            .where((s) => s.blockIndexes.contains(active.index))
            .firstOrNull;

  DayProgress result(
    DayPhase phase, {
    _Unit? item,
    int? minutesLeft,
    RouteStop? here,
  }) => DayProgress(
    phase: phase,
    here: here,
    next: next?.stop,
    nextAt: next?.at,
    minutesLeft: minutesLeft ?? (next == null ? null : next.at - now),
    returnTo:
        next == null &&
            coming == null &&
            (phase == DayPhase.atStop || phase == DayPhase.done)
        ? route.endHotel
        : null,
    item: item?.index,
    itemEnd: item?.end,
    dot: position?.dot,
    flowing:
        position != null &&
        position.dot.fraction < 1 &&
        switch (phase) {
          // 要搭的車真的會把紅點帶到下一站，才指方向
          DayPhase.rideSoon ||
          DayPhase.riding => position.rides.contains(item?.index),
          DayPhase.heading => position.moving,
          _ => false,
        },
  );

  if (active != null && active.ride) {
    return result(DayPhase.riding, item: active);
  }
  if (coming != null &&
      coming.ride &&
      coming.start - now <= departureNoticeMinutes) {
    return result(
      DayPhase.rideSoon,
      item: coming,
      minutesLeft: coming.start - now,
    );
  }
  if (here != null) return result(DayPhase.atStop, item: active, here: here);
  if (active != null) return result(DayPhase.busy, item: active);
  if (next != null) {
    // 從飯店出發也會提示該走了；沒有起點時只有「下一站」
    final started = arrivals.any((s) => s.at <= now);
    if (started && next.at - now <= departureNoticeMinutes) {
      return result(DayPhase.heading);
    }
    return result(
      arrivals.any((s) => s.at <= now && s.stop.number > 0)
          ? DayPhase.free
          : DayPhase.beforeFirst,
    );
  }
  if (coming != null) {
    return result(
      DayPhase.upcoming,
      item: coming,
      minutesLeft: coming.start - now,
    );
  }
  return result(DayPhase.done);
}

typedef _Arrival = ({RouteStop stop, int at});

/// 每一站什麼時候到，依到達時間排。車程自己連到景點時（`搭地鐵到 [[上野]]`、
/// `[[甲]] → [[乙]]`），最後一個是目的地，車程結束才到。
List<_Arrival> _arrivals(DayRoute route, List<_Unit> units) {
  final byIndex = {for (final u in units) u.index: u};
  final hotel = route.startHotel;
  final arrivals = [
    // 飯店當作 00:00 就在的第 0 站。當天沒有畫得出來的站時不算，
    // 否則退房搭飛機後紅點還留在飯店
    if (hotel?.point != null && route.located.isNotEmpty)
      (
        stop: RouteStop(
          number: 0,
          blockIndexes: const [-1],
          start: 0,
          end: 0,
          place: hotel!,
        ),
        at: 0,
      ),
    for (final stop in route.stops)
      if (byIndex[stop.blockIndexes.first] case final unit?)
        (
          stop: stop,
          at:
              unit.ride &&
                  route.stops.lastWhere(
                        (s) => s.blockIndexes.contains(unit.index),
                      ) ==
                      stop
              ? unit.end
              : unit.start,
        ),
  ];
  // sort 不保證同時間的維持原順序，用編號決定
  return arrivals..sort((a, b) {
    final byTime = a.at.compareTo(b.at);
    return byTime != 0 ? byTime : a.stop.number.compareTo(b.stop.number);
  });
}

/// 紅點的位置；`moving` 是已經開始往下一站走，`rides` 是這一段的車程。
/// 只看有座標的站。
({DotPosition dot, bool moving, Set<int> rides})? _position(
  List<_Arrival> arrivals,
  List<_Unit> units,
  int now,
) {
  final located = [
    for (final s in arrivals)
      if (s.stop.place.point != null) s,
  ];
  final reached = located.lastWhereOrNull((s) => s.at <= now);
  if (reached == null) return null;
  // 一個項目有好幾站：進行中停在第一站，結束後從最後一站出發
  final from = now < reached.stop.end!
      ? located.firstWhere(
          (s) =>
              s.at == reached.at &&
              s.stop.blockIndexes.first == reached.stop.blockIndexes.first,
        )
      : reached;
  final to = located.where((s) => s.at > now).firstOrNull;
  if (to == null) {
    return (
      dot: (from: from.stop, to: from.stop, fraction: 0),
      moving: false,
      rides: const {},
    );
  }

  final between = units.where((u) => u.start >= from.at && u.start < to.at);
  // 中間有沒座標的站時，去那一站的車程不會往 to 走，只算離開它之後的
  final leftMissing = arrivals
      .where(
        (s) => s.stop.place.point == null && s.at >= from.at && s.at < to.at,
      )
      .map((s) => s.at)
      .fold(from.at, max);
  final rides = between.where((u) => u.ride && u.start >= leftMissing).toList();
  final int start;
  final int end;
  if (rides.isNotEmpty) {
    start = rides.first.start;
    end = min(rides.map((u) => u.end).reduce(max), to.at);
  } else {
    start = [
      to.at - departureNoticeMinutes,
      from.stop.end!,
      for (final u in between)
        if (!from.stop.blockIndexes.contains(u.index)) u.end,
    ].reduce(max);
    end = to.at;
  }
  return (
    dot: (
      from: from.stop,
      to: to.stop,
      fraction: end <= start
          ? 0
          : ((now - start) / (end - start)).clamp(0, 1).toDouble(),
    ),
    moving: now >= start,
    rides: {for (final u in rides) u.index},
  );
}

extension<T> on List<T> {
  T? lastWhereOrNull(bool Function(T) test) {
    for (final item in reversed) {
      if (test(item)) return item;
    }
    return null;
  }
}

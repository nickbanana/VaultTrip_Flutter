import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show Factory, setEquals;
import 'package:flutter/gestures.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/models/place_proximity.dart';
import 'package:vault_trip/widgets/map/map_parts.dart';
import 'package:vault_trip/widgets/map/map_style.dart';
import 'package:vault_trip/widgets/map/numbered_marker.dart';

/// 有編號的站。同一個景點去好幾次只有一個標記，[label] 是 `1·4`
typedef RoutePin = ({
  String id,
  String label,
  String name,
  LatLng position,
  VoidCallback onTap,
});

/// 沒有編號的點：當天的全日項目，或還沒排進任何一天的景點
typedef LoosePin = ({
  String id,
  String name,
  LatLng position,
  VoidCallback onTap,
});

/// 紅點：在 [from] 往 [to] 的幾分之幾
typedef MapDot = ({LatLng from, LatLng to, double fraction});

/// [a] 到 [b] 直線上的位置（經緯度線性內插，和畫出來的直線一致）
LatLng pointAlong(LatLng a, LatLng b, double t) => LatLng(
  a.latitude + (b.latitude - a.latitude) * t,
  a.longitude + (b.longitude - a.longitude) * t,
);

/// 內容改變時鏡頭要做什麼
enum CameraMove { none, fit, focus }

/// 把 [hotel] 也放進畫面時，[day] 的點會不會擠到疊在一起：範圍變成 6 倍以上就算。
/// 當天的點本來就很近時當作 300 公尺，走得到的飯店才不會跑出畫面。只有一個點時不會疊。
bool _cramps(LatLng hotel, List<LatLng> day) {
  if (day.toSet().length < 2) return false;
  double size(List<LatLng> points) {
    final LatLngBounds(:southwest, :northeast) = boundsOf(points);
    return distanceMeters(
      (latitude: southwest.latitude, longitude: southwest.longitude),
      (latitude: northeast.latitude, longitude: northeast.longitude),
    );
  }

  return size([...day, hotel]) > 6 * math.max(size(day), 300);
}

/// 縮放要包含的點：當天的點與不太遠的飯店；一個都沒有才用還沒排的景點，再沒有就用 [DayRouteMap.fallback]
List<LatLng> fitTargets(DayRouteMap map) {
  final day = [
    for (final p in map.pins) p.position,
    for (final p in map.loose) p.position,
  ];
  final hotels = [
    for (final p in map.hotels)
      if (!_cramps(p.position, day)) p.position,
  ];
  if (day.isNotEmpty || hotels.isNotEmpty) return [...day, ...hotels];
  final nearby = [for (final p in map.unscheduled) p.position];
  return nearby.isNotEmpty ? nearby : map.fallback;
}

/// 換天、點有增減才重新縮放；只改時間或順序時鏡頭不動，旅途中改行程才不會跳走
CameraMove cameraMoveFor(DayRouteMap? old, DayRouteMap now) {
  if (old == null ||
      old.dayKey != now.dayKey ||
      !setEquals(fitTargets(old).toSet(), fitTargets(now).toSet())) {
    return CameraMove.fit;
  }
  return old.focusToken != now.focusToken && now.focus.isNotEmpty
      ? CameraMove.focus
      : CameraMove.none;
}

/// 單日頁「地圖」檢視的地圖：所有天共用一張，換天只換參數，不重新載入。
/// 大小由外層決定；地圖範圍內的手勢都交給地圖。
class DayRouteMap extends StatefulWidget {
  /// 這是哪一天；改變時重新縮放
  final String dayKey;
  final List<RoutePin> pins;

  /// 依站的順序連線（直線，只表示順序），同一點可以重複經過
  final List<LatLng> line;
  final List<LoosePin> loose;

  /// 早上出發、晚上回去的飯店，用床的圖示
  final List<LoosePin> hotels;

  /// 還沒排進任何一天的景點，距離近的收成 cluster
  final List<LoosePin> unscheduled;

  /// 當天沒有點、也沒有還沒排的景點時，鏡頭看哪裡
  final List<LatLng> fallback;

  /// 選取的點；空的表示沒有選取。[focusToken] 改變時鏡頭對準它們
  final List<LatLng> focus;
  final int focusToken;

  /// 照時間推算的位置（不是定位）；沒有為 null
  final MapDot? dot;

  /// 該出發或移動中：有亮點從紅點滑向下一站
  final bool flowing;

  const DayRouteMap({
    super.key,
    required this.dayKey,
    required this.pins,
    required this.line,
    this.loose = const [],
    this.hotels = const [],
    this.unscheduled = const [],
    this.fallback = const [],
    this.focus = const [],
    this.focusToken = 0,
    this.dot,
    this.flowing = false,
  });

  @override
  State<DayRouteMap> createState() => _DayRouteMapState();
}

class _DayRouteMapState extends State<DayRouteMap>
    with TickerProviderStateMixin {
  static const _clusterId = ClusterManagerId('unscheduled');
  static const _padding = 48.0;

  /// 動畫每一格都要把標記送到原生端，所以最多每 100 毫秒更新一次
  static const _frame = Duration(milliseconds: 100);
  static const _slideTime = Duration(milliseconds: 400);
  static const _flowTime = Duration(milliseconds: 2500);

  /// 亮點滑完一次停多久。一直滑會持續吃 CPU（實機約 28% 單核），停的時候完全不重畫
  static const _flowRest = Duration(milliseconds: 7500);

  late final AnimationController _slide = AnimationController(
    vsync: this,
    duration: _slideTime,
  )..addListener(_tick);
  late final AnimationController _flow =
      AnimationController(vsync: this, duration: _flowTime)
        ..addListener(_tick)
        ..addStatusListener((status) {
          if (status != AnimationStatus.completed) return;
          setState(() {});
          _flowTimer = Timer(_flowRest, () => _flow.forward(from: 0));
        });
  Timer? _flowTimer;
  bool _flowOn = false;

  // 這兩個類別沒有定義 ==，每次建新的，外掛就會把沒變的標記與線全部重送一次
  static final _redPin = BitmapDescriptor.defaultMarkerWithHue(
    BitmapDescriptor.hueRed,
  );
  static final _orangePin = BitmapDescriptor.defaultMarkerWithHue(
    BitmapDescriptor.hueOrange,
  );
  static final _bluePin = BitmapDescriptor.defaultMarkerWithHue(
    BitmapDescriptor.hueAzure,
  );
  static final _dashes = [PatternItem.dash(16), PatternItem.gap(10)];

  /// 紅點換位置時從哪裡滑過來
  LatLng? _slideFrom;

  /// 上次畫的是第幾格
  (int, int) _drawn = (0, 0);
  BitmapDescriptor? _nowIcon;
  BitmapDescriptor? _flowIcon;

  /// 停在站上時的紅點，畫在編號標記的右上角
  BitmapDescriptor? _stayIcon;

  /// 飯店圖示；key 是深淺色
  final Map<bool, BitmapDescriptor> _hotelIcons = {};

  GoogleMapController? _controller;
  NumberedMarkerCache? _cache;

  /// 畫好的編號圖；key 是編號、有沒有選取與深淺色
  final Map<(String, bool, bool), BitmapDescriptor> _icons = {};

  bool get _dark => Theme.of(context).brightness == Brightness.dark;
  Color get _accent => _dark ? Colors.orangeAccent : Colors.redAccent;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ratio = MediaQuery.devicePixelRatioOf(context);
    if (_cache?.pixelRatio != ratio) {
      _cache = NumberedMarkerCache(pixelRatio: ratio);
      _icons.clear();
      _hotelIcons.clear();
      _nowIcon = _flowIcon = _stayIcon = null;
    }
    _loadIcons();
    _runFlow();
  }

  @override
  void didUpdateWidget(DayRouteMap old) {
    super.didUpdateWidget(old);
    _moveDot(old);
    _runFlow();
    _loadIcons();
    _move(cameraMoveFor(old, widget));
  }

  @override
  void dispose() {
    _slide.dispose();
    _flowTimer?.cancel();
    _flow.dispose();
    _controller?.dispose();
    super.dispose();
  }

  bool get _still => MediaQuery.disableAnimationsOf(context);

  static LatLng? _target(DayRouteMap map) => switch (map.dot) {
    final dot? => pointAlong(dot.from, dot.to, dot.fraction),
    null => null,
  };

  static int _step(AnimationController c) =>
      (c.value * c.duration!.inMilliseconds / _frame.inMilliseconds).floor();

  /// 畫到第幾格的進度（0–1）
  static double _shown(AnimationController c) =>
      _step(c) * _frame.inMilliseconds / c.duration!.inMilliseconds;

  void _tick() {
    final now = (_step(_slide), _step(_flow));
    if (now != _drawn) setState(() => _drawn = now);
  }

  /// 紅點現在畫在哪裡
  LatLng? _dotNow(DayRouteMap map) {
    final target = _target(map);
    final from = _slideFrom;
    return target == null || from == null || !_slide.isAnimating
        ? target
        : pointAlong(from, target, _shown(_slide));
  }

  /// 位置改變就滑過去；換天或第一次出現直接到位
  void _moveDot(DayRouteMap old) {
    final target = _target(widget);
    if (_target(old) == target && old.dayKey == widget.dayKey) return;
    final from = old.dayKey == widget.dayKey ? _dotNow(old) : null;
    _slide.stop();
    _slideFrom = from;
    if (from != null && target != null && !_still) _slide.forward(from: 0);
  }

  void _runFlow() {
    final run = widget.flowing && widget.dot != null && !_still;
    if (run == _flowOn) return;
    _flowOn = run;
    _flowTimer?.cancel();
    run ? _flow.forward(from: 0) : _flow.reset();
  }

  bool _selected(RoutePin pin) => widget.focus.contains(pin.position);

  void _loadIcons() {
    final cache = _cache;
    if (cache == null) return;
    final dark = _dark;
    final scheme = Theme.of(context).colorScheme;
    void loadDot(
      double diameter,
      Color fill,
      void Function(BitmapDescriptor icon) use, {
      bool corner = false,
    }) => cache
        .dot(
          fill: fill,
          border: Colors.white,
          diameter: diameter,
          corner: corner,
        )
        .then((icon) {
          if (mounted && cache == _cache) setState(() => use(icon));
        });
    if (widget.dot != null && _nowIcon == null) {
      loadDot(22, Colors.red, (icon) => _nowIcon = icon);
      loadDot(22, Colors.red, (icon) => _stayIcon = icon, corner: true);
      loadDot(14, Colors.redAccent, (icon) => _flowIcon = icon);
    }
    if (widget.hotels.isNotEmpty && !_hotelIcons.containsKey(dark)) {
      cache
          .hotel(
            fill: dark ? Colors.teal.shade200 : Colors.teal.shade700,
            text: dark ? Colors.black : Colors.white,
          )
          .then((icon) {
            if (!mounted || cache != _cache) return;
            setState(() => _hotelIcons[dark] = icon);
          });
    }
    for (final pin in widget.pins) {
      final selected = _selected(pin);
      final key = (pin.label, selected, dark);
      if (_icons.containsKey(key)) continue;
      cache
          .of(
            pin.label,
            fill: selected
                ? scheme.primary
                : (dark ? Colors.orange : Colors.red.shade700),
            text: selected
                ? scheme.onPrimary
                : (dark ? Colors.black : Colors.white),
            selected: selected,
          )
          .then((icon) {
            // 元件已移除、或畫的時候像素比變了就丟掉
            if (!mounted || cache != _cache) return;
            setState(() => _icons[key] = icon);
          });
    }
  }

  void _move(CameraMove move) {
    final targets = switch (move) {
      CameraMove.none => const <LatLng>[],
      CameraMove.fit => fitTargets(widget),
      CameraMove.focus => widget.focus,
    };
    if (targets.isEmpty) return;
    _animate(targets, single: 15);
  }

  void _animate(List<LatLng> points, {required double single}) {
    final controller = _controller;
    if (controller == null) return;
    // 所有點都在同一處時，縮放到範圍會放到最大
    unawaited(
      controller.animateCamera(
        points.toSet().length == 1
            ? CameraUpdate.newLatLngZoom(points.first, single)
            : CameraUpdate.newLatLngBounds(boundsOf(points), _padding),
      ),
    );
  }

  Marker _pinMarker(RoutePin pin) {
    final selected = _selected(pin);
    final icon = _icons[(pin.label, selected, _dark)];
    return Marker(
      markerId: MarkerId('stop_${pin.id}'),
      position: pin.position,
      icon: icon ?? _defaultIcon,
      anchor: icon == null ? const Offset(0.5, 1) : const Offset(0.5, 0.5),
      zIndexInt: selected ? 3 : 2,
      consumeTapEvents: true,
      onTap: pin.onTap,
    );
  }

  Marker _hotelMarker(LoosePin hotel) {
    final icon = _hotelIcons[_dark];
    return Marker(
      markerId: MarkerId('hotel_${hotel.id}'),
      position: hotel.position,
      icon: icon ?? _defaultIcon,
      anchor: icon == null ? const Offset(0.5, 1) : const Offset(0.5, 0.5),
      zIndexInt: 2,
      consumeTapEvents: true,
      onTap: hotel.onTap,
    );
  }

  /// 停在站或飯店時疊在標記的右上角，點了等於點那裡；移動中在線上。
  Marker _nowMarker(LatLng position) {
    final onTap = [
      for (final p in widget.pins)
        if (p.position == position) p.onTap,
      for (final p in widget.hotels)
        if (p.position == position) p.onTap,
    ].firstOrNull;
    return Marker(
      markerId: const MarkerId('now'),
      position: position,
      icon: (onTap == null ? _nowIcon : _stayIcon) ?? _defaultIcon,
      anchor: const Offset(0.5, 0.5),
      zIndexInt: 5,
      consumeTapEvents: true,
      onTap: onTap,
    );
  }

  /// 往下一站的亮點，在站的標記底下，不擋住編號與點擊
  Marker _flowMarker(LatLng position) => Marker(
    markerId: const MarkerId('flow'),
    position: position,
    icon: _flowIcon ?? _defaultIcon,
    anchor: const Offset(0.5, 0.5),
    zIndexInt: 1,
    consumeTapEvents: true,
  );

  BitmapDescriptor get _defaultIcon => _dark ? _orangePin : _redPin;

  @override
  Widget build(BuildContext context) {
    final dot = _dotNow(widget);
    final flowing = dot != null && widget.flowing;
    return GoogleMap(
      initialCameraPosition: CameraPosition(
        target: fitTargets(widget).firstOrNull ?? const LatLng(0, 0),
        zoom: 13,
      ),
      style: _dark ? darkMapStyle : null,
      markers: {
        for (final pin in widget.pins) _pinMarker(pin),
        for (final p in widget.hotels) _hotelMarker(p),
        for (final p in widget.loose)
          Marker(
            markerId: MarkerId('loose_${p.id}'),
            position: p.position,
            icon: _defaultIcon,
            zIndexInt: 1,
            consumeTapEvents: true,
            onTap: p.onTap,
          ),
        if (dot != null) _nowMarker(dot),
        if (flowing && !_still && _flow.isAnimating)
          _flowMarker(pointAlong(dot, widget.dot!.to, _shown(_flow))),
        for (final p in widget.unscheduled)
          Marker(
            markerId: MarkerId('unscheduled_${p.id}'),
            position: p.position,
            icon: _bluePin,
            clusterManagerId: _clusterId,
            consumeTapEvents: true,
            onTap: p.onTap,
          ),
      },
      clusterManagers: {
        ClusterManager(
          clusterManagerId: _clusterId,
          onClusterTap: (cluster) => _animate([
            cluster.bounds.southwest,
            cluster.bounds.northeast,
          ], single: 17),
        ),
      },
      polylines: {
        if (widget.line.length >= 2)
          Polyline(
            polylineId: const PolylineId('day_order'),
            points: widget.line,
            color: _accent,
            width: 3,
            patterns: _dashes,
          ),
        // 系統關閉動畫時，用加粗的線代替亮點
        if (flowing && _still)
          Polyline(
            polylineId: const PolylineId('segment'),
            points: [dot, widget.dot!.to],
            color: _accent,
            width: 6,
          ),
      },
      onMapCreated: (controller) {
        if (!mounted) return;
        _controller = controller;
        _move(CameraMove.fit);
      },
      gestureRecognizers: {
        Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
      },
      myLocationButtonEnabled: false,
      zoomControlsEnabled: false,
      mapToolbarEnabled: false,
    );
  }
}

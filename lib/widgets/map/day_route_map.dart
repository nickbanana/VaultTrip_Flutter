import 'dart:async';

import 'package:flutter/foundation.dart' show Factory, setEquals;
import 'package:flutter/gestures.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:material_ui/material_ui.dart';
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

/// 內容改變時鏡頭要做什麼
enum CameraMove { none, fit, focus }

/// 縮放要包含的點：當天的點；一個都沒有才用還沒排的景點，再沒有就用 [DayRouteMap.fallback]
List<LatLng> fitTargets(DayRouteMap map) {
  final day = [
    for (final p in map.pins) p.position,
    for (final p in map.loose) p.position,
  ];
  if (day.isNotEmpty) return day;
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

  /// 還沒排進任何一天的景點，距離近的收成 cluster
  final List<LoosePin> unscheduled;

  /// 當天沒有點、也沒有還沒排的景點時，鏡頭看哪裡
  final List<LatLng> fallback;

  /// 選取的點；空的表示沒有選取。[focusToken] 改變時鏡頭對準它們
  final List<LatLng> focus;
  final int focusToken;

  const DayRouteMap({
    super.key,
    required this.dayKey,
    required this.pins,
    required this.line,
    this.loose = const [],
    this.unscheduled = const [],
    this.fallback = const [],
    this.focus = const [],
    this.focusToken = 0,
  });

  @override
  State<DayRouteMap> createState() => _DayRouteMapState();
}

class _DayRouteMapState extends State<DayRouteMap> {
  static const _clusterId = ClusterManagerId('unscheduled');
  static const _padding = 48.0;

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
    }
    _loadIcons();
  }

  @override
  void didUpdateWidget(DayRouteMap old) {
    super.didUpdateWidget(old);
    _loadIcons();
    _move(cameraMoveFor(old, widget));
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  bool _selected(RoutePin pin) => widget.focus.contains(pin.position);

  void _loadIcons() {
    final cache = _cache;
    if (cache == null) return;
    final dark = _dark;
    final scheme = Theme.of(context).colorScheme;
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

  BitmapDescriptor get _defaultIcon => BitmapDescriptor.defaultMarkerWithHue(
    _dark ? BitmapDescriptor.hueOrange : BitmapDescriptor.hueRed,
  );

  @override
  Widget build(BuildContext context) {
    return GoogleMap(
      initialCameraPosition: CameraPosition(
        target: fitTargets(widget).firstOrNull ?? const LatLng(0, 0),
        zoom: 13,
      ),
      style: _dark ? darkMapStyle : null,
      markers: {
        for (final pin in widget.pins) _pinMarker(pin),
        for (final p in widget.loose)
          Marker(
            markerId: MarkerId('loose_${p.id}'),
            position: p.position,
            icon: _defaultIcon,
            zIndexInt: 1,
            consumeTapEvents: true,
            onTap: p.onTap,
          ),
        for (final p in widget.unscheduled)
          Marker(
            markerId: MarkerId('unscheduled_${p.id}'),
            position: p.position,
            icon: BitmapDescriptor.defaultMarkerWithHue(
              BitmapDescriptor.hueAzure,
            ),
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
            patterns: [PatternItem.dash(16), PatternItem.gap(10)],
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

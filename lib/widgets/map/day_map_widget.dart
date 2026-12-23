import 'package:flutter/gestures.dart';
import 'package:flutter/foundation.dart' show Factory;
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/widgets/map/map_style.dart';

/// 單日頁的地圖上的一站：序號從 1 起，標記的氣泡標題是「序號 名稱」；
/// 點氣泡時呼叫 [onTap]（例如開景點詳情）
typedef DayMapStop = ({
  int number,
  String name,
  LatLng position,
  VoidCallback? onTap,
});

/// 地圖上的候選點：附近還沒排進任何一天的景點，標成藍色；
/// 點氣泡時呼叫 [onAdd]（加進當天）
typedef DayMapCandidate = ({String name, LatLng position, VoidCallback onAdd});

/// 當天景點的地圖：每個有座標的景點一個標記，視角包含所有標記。
/// 地圖放在可捲動、可左右滑動換天的頁面裡，所以地圖範圍內的手勢都交給地圖。
class DayMapWidget extends StatefulWidget {
  final List<DayMapStop> stops;
  final List<DayMapCandidate> candidates;
  final double height;

  const DayMapWidget({
    super.key,
    required this.stops,
    this.candidates = const [],
    this.height = 240,
  });

  @override
  State<DayMapWidget> createState() => _DayMapWidgetState();
}

class _DayMapWidgetState extends State<DayMapWidget> {
  GoogleMapController? _controller;

  Set<Marker> _markers(bool isDarkMode) => {
    for (final stop in widget.stops)
      Marker(
        markerId: MarkerId('stop_${stop.number}'),
        position: stop.position,
        infoWindow: InfoWindow(
          title: '${stop.number} ${stop.name}',
          snippet: stop.onTap == null ? null : '點這裡看詳情',
          onTap: stop.onTap,
        ),
        icon: BitmapDescriptor.defaultMarkerWithHue(
          isDarkMode ? BitmapDescriptor.hueOrange : BitmapDescriptor.hueRed,
        ),
      ),
    for (final (i, c) in widget.candidates.indexed)
      Marker(
        markerId: MarkerId('candidate_$i'),
        position: c.position,
        infoWindow: InfoWindow(
          title: c.name,
          snippet: '點這裡加入當天',
          onTap: c.onAdd,
        ),
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
      ),
  };

  /// 依當天順序連起來的虛線（直線，只表示順序，不是實際路線）
  Set<Polyline> _polylines(bool isDarkMode) => {
    if (widget.stops.length >= 2)
      Polyline(
        polylineId: const PolylineId('day_order'),
        points: [for (final s in widget.stops) s.position],
        color: isDarkMode ? Colors.orangeAccent : Colors.redAccent,
        width: 3,
        patterns: [PatternItem.dash(16), PatternItem.gap(10)],
      ),
  };

  void _fit() {
    final positions = [
      for (final s in widget.stops) s.position,
      for (final c in widget.candidates) c.position,
    ];
    if (positions.isEmpty) return;
    if (positions.length == 1) {
      _controller?.animateCamera(CameraUpdate.newLatLngZoom(positions[0], 15));
      return;
    }
    double low(Iterable<double> v) => v.reduce((a, b) => a < b ? a : b);
    double high(Iterable<double> v) => v.reduce((a, b) => a > b ? a : b);
    final lats = positions.map((p) => p.latitude);
    final lngs = positions.map((p) => p.longitude);
    _controller?.animateCamera(
      CameraUpdate.newLatLngBounds(
        LatLngBounds(
          southwest: LatLng(low(lats), low(lngs)),
          northeast: LatLng(high(lats), high(lngs)),
        ),
        48,
      ),
    );
  }

  @override
  void didUpdateWidget(DayMapWidget old) {
    super.didUpdateWidget(old);
    if (old.stops.length != widget.stops.length ||
        old.candidates.length != widget.candidates.length ||
        !_samePositions(old.stops, widget.stops)) {
      _fit();
    }
  }

  bool _samePositions(List<DayMapStop> a, List<DayMapStop> b) {
    for (var i = 0; i < a.length; i++) {
      if (a[i].position != b[i].position) return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    return SizedBox(
      height: widget.height,
      child: GoogleMap(
        initialCameraPosition: CameraPosition(
          target: widget.stops.first.position,
          zoom: 13,
        ),
        style: isDarkMode ? darkMapStyle : null,
        markers: _markers(isDarkMode),
        polylines: _polylines(isDarkMode),
        onMapCreated: (controller) {
          _controller = controller;
          _fit();
        },
        gestureRecognizers: {
          Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
        },
        myLocationButtonEnabled: false,
        zoomControlsEnabled: false,
      ),
    );
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }
}

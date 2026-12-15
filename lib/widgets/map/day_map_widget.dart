import 'package:flutter/gestures.dart';
import 'package:flutter/foundation.dart' show Factory;
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/widgets/map/map_style.dart';

/// 單日頁的地圖上的一站：序號從 1 起，標記的氣泡標題是「序號 名稱」
typedef DayMapStop = ({int number, String name, LatLng position});

/// 當天景點的地圖：每個有座標的景點一個標記，視角包含所有標記。
/// 地圖放在可捲動、可左右滑動換天的頁面裡，所以地圖範圍內的手勢都交給地圖。
class DayMapWidget extends StatefulWidget {
  final List<DayMapStop> stops;
  final double height;

  const DayMapWidget({super.key, required this.stops, this.height = 240});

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
        infoWindow: InfoWindow(title: '${stop.number} ${stop.name}'),
        icon: BitmapDescriptor.defaultMarkerWithHue(
          isDarkMode ? BitmapDescriptor.hueOrange : BitmapDescriptor.hueRed,
        ),
      ),
  };

  void _fit() {
    final positions = [for (final s in widget.stops) s.position];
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

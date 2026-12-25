import 'package:material_ui/material_ui.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:vault_trip/models/item_views.dart';
import 'package:vault_trip/services/wikilink/wikilink_resolver.dart';
import 'package:vault_trip/widgets/map/map_parts.dart';
import 'package:vault_trip/widgets/map/map_style.dart';

/// 景點的經緯度：優先用 schema 的座標角色，沒有時再從連結取得
LatLng? _latLngOf(PlaceItemView item) {
  final point = item.coordinates ?? item.coordinatesFromMapsUrl;
  return point == null ? null : LatLng(point.latitude, point.longitude);
}

double _markerHue(bool isDarkMode) =>
    isDarkMode ? BitmapDescriptor.hueOrange : BitmapDescriptor.hueRed;

/// 單一景點地圖 Widget
class LocationItemMapWidget extends StatefulWidget {
  final PlaceItemView item;
  final double height;

  const LocationItemMapWidget({
    super.key,
    required this.item,
    this.height = 250,
  });

  @override
  State<LocationItemMapWidget> createState() => _LocationItemMapWidgetState();
}

class _LocationItemMapWidgetState extends State<LocationItemMapWidget> {
  GoogleMapController? _mapController;
  LatLng? _coordinates;

  @override
  void initState() {
    super.initState();
    _coordinates = _latLngOf(widget.item);
  }

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    final coordinates = _coordinates;

    if (coordinates == null) {
      return MapPlaceholder(message: '無地圖資料', height: widget.height);
    }

    final name = widget.item.name ?? '景點位置';

    return SizedBox(
      height: widget.height,
      child: Stack(
        children: [
          GoogleMap(
            initialCameraPosition: CameraPosition(
              target: coordinates,
              zoom: 15,
            ),
            style: isDarkMode ? darkMapStyle : null,
            markers: {
              Marker(
                markerId: MarkerId(name),
                position: coordinates,
                infoWindow: InfoWindow(title: name),
                icon: BitmapDescriptor.defaultMarkerWithHue(
                  _markerHue(isDarkMode),
                ),
              ),
            },
            onMapCreated: (controller) => _mapController = controller,
            myLocationButtonEnabled: false,
            zoomControlsEnabled: false,
          ),
          Positioned(
            top: 10,
            right: 10,
            child: OpenMapButton(
              onOpen: () => openInMapsApp(
                latitude: coordinates.latitude,
                longitude: coordinates.longitude,
                label: widget.item.name,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _mapController?.dispose();
    super.dispose();
  }
}

/// 多個景點地圖 Widget (用於 LocationDetailScreen)
class LocationListMapWidget extends StatefulWidget {
  final List<PlaceItemView> items;
  final String regionName;
  final double height;

  /// 要對準的景點名稱（例如從景點連結進來）；找不到有座標的同名景點時，照常顯示全部
  final String? focusName;

  const LocationListMapWidget({
    super.key,
    required this.items,
    required this.regionName,
    this.height = 300,
    this.focusName,
  });

  @override
  State<LocationListMapWidget> createState() => _LocationListMapWidgetState();
}

class _LocationListMapWidgetState extends State<LocationListMapWidget> {
  GoogleMapController? _mapController;

  /// 有座標的景點（依清單順序）
  List<({PlaceItemView item, LatLng position})> get _places => [
    for (final item in widget.items)
      if (_latLngOf(item) case final position?)
        (item: item, position: position),
  ];

  Set<Marker> _markers(bool isDarkMode) {
    final places = _places;
    return {
      for (var i = 0; i < places.length; i++)
        Marker(
          markerId: MarkerId('marker_$i'),
          position: places[i].position,
          infoWindow: InfoWindow(title: places[i].item.name ?? '景點 ${i + 1}'),
          icon: BitmapDescriptor.defaultMarkerWithHue(_markerHue(isDarkMode)),
        ),
    };
  }

  /// [focusName] 對應的標記序號（對應 [_places]）；沒有則為 null
  int? get _focusIndex {
    final name = widget.focusName?.trim();
    if (name == null || name.isEmpty) return null;
    // 連結裡的名稱少了 `:`、`#` 這些符號，所以用標題的比對方式
    final index = _places.indexWhere(
      (p) => headingMatches(p.item.name ?? '', name),
    );
    return index < 0 ? null : index;
  }

  LatLng _center(List<LatLng> positions) {
    final lat = positions.map((p) => p.latitude).reduce((a, b) => a + b);
    final lng = positions.map((p) => p.longitude).reduce((a, b) => a + b);
    return LatLng(lat / positions.length, lng / positions.length);
  }

  /// 自動調整視角以顯示所有標記
  void _fitAllMarkers(List<LatLng> positions) {
    final focus = _focusIndex;
    if (focus != null) {
      _mapController?.animateCamera(
        CameraUpdate.newLatLngZoom(positions[focus], 16),
      );
      _mapController?.showMarkerInfoWindow(MarkerId('marker_$focus'));
      return;
    }
    if (positions.length < 2) return;
    final lats = positions.map((p) => p.latitude);
    final lngs = positions.map((p) => p.longitude);
    final bounds = LatLngBounds(
      southwest: LatLng(
        lats.reduce((a, b) => a < b ? a : b),
        lngs.reduce((a, b) => a < b ? a : b),
      ),
      northeast: LatLng(
        lats.reduce((a, b) => a > b ? a : b),
        lngs.reduce((a, b) => a > b ? a : b),
      ),
    );
    _mapController?.animateCamera(CameraUpdate.newLatLngBounds(bounds, 50));
  }

  @override
  Widget build(BuildContext context) {
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    final positions = [for (final place in _places) place.position];

    if (positions.isEmpty) {
      return MapPlaceholder(message: '此區域無地圖資料', height: widget.height);
    }
    final center = _center(positions);
    final focus = _focusIndex;

    return SizedBox(
      height: widget.height,
      child: Stack(
        children: [
          GoogleMap(
            initialCameraPosition: focus == null
                ? CameraPosition(target: center, zoom: 12)
                : CameraPosition(target: positions[focus], zoom: 16),
            style: isDarkMode ? darkMapStyle : null,
            markers: _markers(isDarkMode),
            onMapCreated: (controller) {
              _mapController = controller;
              _fitAllMarkers(positions);
            },
            myLocationButtonEnabled: false,
            zoomControlsEnabled: false,
          ),
          // 右上角：景點數量和開啟按鈕
          Positioned(
            top: 10,
            right: 10,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Material(
                  elevation: 4,
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surface,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${positions.length} 個景點',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                OpenMapButton(
                  onOpen: () => openInMapsApp(
                    latitude: center.latitude,
                    longitude: center.longitude,
                    label: widget.regionName,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _mapController?.dispose();
    super.dispose();
  }
}

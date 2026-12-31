import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/widgets/map/map_style.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 拖動地圖讓中央的圖釘對準位置，回傳中央座標（不用點地圖，所以點到 POI 圖示也不受影響）。
/// 沒有 [initial] 時從 [fallbackCenter]（沒有就是世界地圖）開始。
class MapPickerScreen extends StatefulWidget {
  final LatLng? initial;
  final LatLng? fallbackCenter;

  /// 正在替哪個地點選座標；有的話一直顯示在標題下方
  final String? placeName;

  const MapPickerScreen({
    super.key,
    this.initial,
    this.fallbackCenter,
    this.placeName,
  });

  @override
  State<MapPickerScreen> createState() => _MapPickerScreenState();
}

class _MapPickerScreenState extends State<MapPickerScreen> {
  /// 目前地圖中央；還沒有起點（世界地圖）時是 null，要拖動後才能確認
  late LatLng? _center = widget.initial ?? widget.fallbackCenter;

  CameraPosition get _camera {
    final start = widget.initial ?? widget.fallbackCenter;
    return start == null
        ? const CameraPosition(target: LatLng(20, 0), zoom: 1.5)
        : CameraPosition(target: start, zoom: widget.initial == null ? 12 : 16);
  }

  @override
  Widget build(BuildContext context) {
    final center = _center;
    final placeName = widget.placeName;
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(
        title: placeName == null
            ? Text(AppLocalizations.of(context).mapPickerTitle)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AppLocalizations.of(context).mapPickerTitle,
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                  Text(
                    placeName,
                    key: const Key('map-picker-place-name'),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
      ),
      body: Stack(
        children: [
          GoogleMap(
            initialCameraPosition: _camera,
            style: isDarkMode ? darkMapStyle : null,
            onCameraMove: (position) =>
                setState(() => _center = position.target),
            myLocationButtonEnabled: false,
            zoomControlsEnabled: false,
          ),
          // 中央的圖釘：尖端（圖示底部）對準地圖中央
          const IgnorePointer(
            child: Center(
              child: Padding(
                padding: EdgeInsets.only(bottom: 48),
                child: Icon(
                  Icons.location_on,
                  key: Key('map-picker-crosshair'),
                  size: 48,
                  color: Colors.red,
                ),
              ),
            ),
          ),
          Positioned(
            top: 12,
            left: 0,
            right: 0,
            child: Center(
              child: Card(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Text(AppLocalizations.of(context).mapPickerHint),
                ),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(
            onPressed: center == null
                ? null
                : () => Navigator.of(context).pop(center),
            child: Text(AppLocalizations.of(context).mapPickerUse),
          ),
        ),
      ),
    );
  }
}

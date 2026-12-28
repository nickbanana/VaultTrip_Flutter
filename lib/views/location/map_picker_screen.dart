import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/widgets/map/map_style.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 在地圖上點一下選位置，回傳座標。
/// 沒有 [initial] 時從 [fallbackCenter]（沒有就是世界地圖）開始。
class MapPickerScreen extends StatefulWidget {
  final LatLng? initial;
  final LatLng? fallbackCenter;

  const MapPickerScreen({super.key, this.initial, this.fallbackCenter});

  @override
  State<MapPickerScreen> createState() => _MapPickerScreenState();
}

class _MapPickerScreenState extends State<MapPickerScreen> {
  late LatLng? _picked = widget.initial;

  CameraPosition get _camera {
    final start = widget.initial ?? widget.fallbackCenter;
    return start == null
        ? const CameraPosition(target: LatLng(20, 0), zoom: 1.5)
        : CameraPosition(target: start, zoom: widget.initial == null ? 12 : 16);
  }

  @override
  Widget build(BuildContext context) {
    final picked = _picked;
    final isDarkMode = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(title: Text(AppLocalizations.of(context).mapPickerTitle)),
      body: Stack(
        children: [
          GoogleMap(
            initialCameraPosition: _camera,
            style: isDarkMode ? darkMapStyle : null,
            markers: {
              if (picked != null)
                Marker(markerId: const MarkerId('picked'), position: picked),
            },
            onTap: (position) => setState(() => _picked = position),
            myLocationButtonEnabled: false,
            zoomControlsEnabled: false,
          ),
          if (picked == null)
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
            onPressed: picked == null
                ? null
                : () => Navigator.of(context).pop(picked),
            child: Text(AppLocalizations.of(context).mapPickerUse),
          ),
        ),
      ),
    );
  }
}

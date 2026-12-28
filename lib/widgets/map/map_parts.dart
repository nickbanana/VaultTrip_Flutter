import 'dart:math';

import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:vault_trip/widgets/common/messages.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 在地圖 App 開啟指定座標；沒有地圖 App 時改開網頁版，都打不開時回傳 false。
///
/// 直接試著開，不先問 `canLaunchUrl`：Android 11 起沒在 manifest 宣告的一律回答不行。
Future<bool> openInMapsApp({
  required double latitude,
  required double longitude,
  String? label,
}) async {
  final coords = '$latitude,$longitude';
  final geoLabel = (label == null || label.isEmpty)
      ? ''
      : '(${Uri.encodeComponent(label)})';
  final geoUri = Uri.parse('geo:$coords?q=$coords$geoLabel');
  if (await openDirections(geoUri)) return true;
  return openDirections(
    Uri.parse('https://www.google.com/maps/search/?api=1&query=$coords'),
  );
}

/// 用外部 App 開啟地圖或導航連結；失敗時回傳 false。
Future<bool> openDirections(Uri uri) async {
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}

/// 同 [openDirections]，打不開時顯示提示
Future<void> openDirectionsOrTell(BuildContext context, Uri uri) async {
  final messenger = ScaffoldMessenger.of(context);
  final l10n = AppLocalizations.of(context);
  if (!await openDirections(uri)) {
    messenger.showMessage(l10n.mapOpenGoogleFailed);
  }
}

/// 包含 [points] 所有點的範圍（不可以是空的）
LatLngBounds boundsOf(List<LatLng> points) {
  final lats = points.map((p) => p.latitude);
  final lngs = points.map((p) => p.longitude);
  return LatLngBounds(
    southwest: LatLng(lats.reduce(min), lngs.reduce(min)),
    northeast: LatLng(lats.reduce(max), lngs.reduce(max)),
  );
}

/// 沒有座標時取代地圖的提示區塊
class MapPlaceholder extends StatelessWidget {
  final String message;
  final double height;

  const MapPlaceholder({
    super.key,
    required this.message,
    required this.height,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: Container(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.location_off, size: 48, color: Colors.grey),
              const SizedBox(height: 8),
              Text(message, style: const TextStyle(color: Colors.grey)),
            ],
          ),
        ),
      ),
    );
  }
}

/// 地圖右上角的「開啟地圖」按鈕
class OpenMapButton extends StatelessWidget {
  /// 開啟地圖，回傳有沒有成功；失敗時由按鈕提示
  final Future<bool> Function() onOpen;

  const OpenMapButton({super.key, required this.onOpen});

  Future<void> _open(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    if (await onOpen()) return;
    messenger.showMessage(l10n.mapOpenFailed);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      elevation: 4,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: () => _open(context),
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.map, size: 20, color: scheme.primary),
              const SizedBox(width: 4),
              Text(
                AppLocalizations.of(context).mapOpen,
                style: TextStyle(
                  color: scheme.primary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

/// 在地圖 App 開啟指定座標；沒有地圖 App 時改開網頁版。
Future<void> openInMapsApp({
  required double latitude,
  required double longitude,
  String? label,
}) async {
  final coords = '$latitude,$longitude';
  final geoLabel = (label == null || label.isEmpty)
      ? ''
      : '(${Uri.encodeComponent(label)})';
  final geoUri = Uri.parse('geo:$coords?q=$coords$geoLabel');
  if (await canLaunchUrl(geoUri)) {
    await launchUrl(geoUri, mode: LaunchMode.externalApplication);
    return;
  }
  final webUri = Uri.parse(
    'https://www.google.com/maps/search/?api=1&query=$coords',
  );
  if (await canLaunchUrl(webUri)) {
    await launchUrl(webUri, mode: LaunchMode.externalApplication);
  }
}

/// 用 Google 地圖開啟導航；失敗時回傳 false。
Future<bool> openDirections(Uri uri) async {
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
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
  final VoidCallback onTap;

  const OpenMapButton({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      elevation: 4,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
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
                '開啟地圖',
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

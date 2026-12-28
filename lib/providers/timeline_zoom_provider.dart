import 'package:flutter/foundation.dart';
import 'package:vault_trip/l10n/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 時間軸的縮放（每小時的高度）：小、中、大
final List<({String Function(AppLocalizations) label, double hourHeight})>
timelineZoomLevels = [
  (label: (l) => l.zoomSmall, hourHeight: 56),
  (label: (l) => l.zoomMedium, hourHeight: 80),
  (label: (l) => l.zoomLarge, hourHeight: 112),
];

/// 預設的縮放（中）
const int defaultTimelineZoom = 1;

const String _zoomKey = 'timeline_zoom';

int _clampZoom(int? value) =>
    value == null || value < 0 || value >= timelineZoomLevels.length
    ? defaultTimelineZoom
    : value;

/// 讀取儲存的縮放；沒有或讀取失敗時回傳預設（中）。
/// 在 `runApp` 之前呼叫，讓第一個畫面就是正確的大小。
Future<int> loadSavedTimelineZoom() async {
  try {
    return _clampZoom(await SharedPreferencesAsync().getInt(_zoomKey));
  } catch (e) {
    debugPrint('讀取時間軸大小失敗：$e');
    return defaultTimelineZoom;
  }
}

/// 啟動時讀到的縮放；由 `main()` 以 override 帶入，測試不帶入則為預設。
final initialTimelineZoomProvider = Provider<int>((ref) => defaultTimelineZoom);

class TimelineZoomNotifier extends Notifier<int> {
  @override
  int build() => _clampZoom(ref.read(initialTimelineZoomProvider));

  Future<void> select(int zoom) async {
    state = _clampZoom(zoom);
    try {
      await SharedPreferencesAsync().setInt(_zoomKey, state);
    } catch (e) {
      debugPrint('儲存時間軸大小失敗：$e');
    }
  }
}

/// 時間軸大小（索引對應 [timelineZoomLevels]），單日頁與設定頁共用，並記住上次的選擇
final timelineZoomProvider = NotifierProvider<TimelineZoomNotifier, int>(
  TimelineZoomNotifier.new,
);

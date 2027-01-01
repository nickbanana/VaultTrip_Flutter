import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 單日頁的檢視：清單、時間軸、地圖＋時間軸
enum DayViewMode { list, timeline, map }

const String _modeKey = 'day_view_mode';

/// 儲存的文字對到檢視；沒有或認不得就是時間軸
DayViewMode dayViewModeFrom(String? name) =>
    DayViewMode.values.where((m) => m.name == name).firstOrNull ??
    DayViewMode.timeline;

/// 讀取上次的檢視；讀取失敗時回傳預設。在 `runApp` 之前呼叫，第一個畫面就是對的。
Future<DayViewMode> loadSavedDayViewMode() async {
  try {
    return dayViewModeFrom(await SharedPreferencesAsync().getString(_modeKey));
  } catch (e) {
    debugPrint('讀取單日頁檢視失敗：$e');
    return DayViewMode.timeline;
  }
}

/// 啟動時讀到的檢視；由 `main()` 以 override 帶入，測試不帶入則為預設。
final initialDayViewModeProvider = Provider<DayViewMode>(
  (ref) => DayViewMode.timeline,
);

class DayViewModeNotifier extends Notifier<DayViewMode> {
  @override
  DayViewMode build() => ref.read(initialDayViewModeProvider);

  Future<void> select(DayViewMode mode) async {
    state = mode;
    try {
      await SharedPreferencesAsync().setString(_modeKey, mode.name);
    } catch (e) {
      debugPrint('儲存單日頁檢視失敗：$e');
    }
  }
}

/// 單日頁目前的檢視，所有天共用，並記住上次的選擇
final dayViewModeProvider = NotifierProvider<DayViewModeNotifier, DayViewMode>(
  DayViewModeNotifier.new,
);

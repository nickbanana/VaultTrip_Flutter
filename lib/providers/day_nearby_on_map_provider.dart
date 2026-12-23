import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 單日頁上「這附近還有」展開中的天（暫時的，只留在記憶體）。
/// 展開時，當天地圖會把附近還沒排的景點也標出來。
/// 值是各天的 key（`檔案路徑|區塊|序號`）。
class DayNearbyOnMapNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() => const {};

  void set(String key, bool shown) {
    if (state.contains(key) == shown) return;
    state = shown ? {...state, key} : ({...state}..remove(key));
  }
}

final dayNearbyOnMapProvider =
    NotifierProvider.autoDispose<DayNearbyOnMapNotifier, Set<String>>(
      DayNearbyOnMapNotifier.new,
    );

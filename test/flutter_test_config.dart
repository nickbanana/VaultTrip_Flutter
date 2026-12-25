import 'dart:async';

import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:vault_trip/utils/background.dart';

/// 每個測試檔載入前都先換成記憶體版的 SharedPreferencesAsync。
/// 測試環境沒有外掛註冊，沒設的話任何讀寫設定的程式會丟
/// 「SharedPreferencesAsyncPlatform instance must be set」。
/// 個別測試要預先放資料或模擬慢速時，仍可自行覆蓋 instance。
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  SharedPreferencesAsyncPlatform.instance =
      InMemorySharedPreferencesAsync.empty();
  debugRunBackgroundInline = true;
  await testMain();
}

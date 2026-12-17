import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';
import 'package:vault_trip/providers/day_export_options_provider.dart';
import 'package:vault_trip/services/export/export_options.dart';

/// 讀取很慢的偏好設定（模擬實機第一次讀 DataStore）
base class _SlowPrefs extends InMemorySharedPreferencesAsync {
  _SlowPrefs(super.data) : super.withData();

  @override
  Future<String?> getString(
    String key,
    SharedPreferencesOptions options,
  ) async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    return super.getString(key, options);
  }
}

void main() {
  test('讀取還沒回來時使用者先改了：改的不會被舊值蓋回去', () async {
    SharedPreferencesAsyncPlatform.instance = _SlowPrefs({
      'day_export_options': jsonEncode(
        DayExportOptions.family.copyWith(includeExpenses: true).toJson(),
      ),
    });
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(dayExportOptionsProvider);
    final notifier = container.read(dayExportOptionsProvider.notifier);
    await notifier.update(
      container.read(dayExportOptionsProvider).copyWith(includeTimes: false),
    );
    await Future<void>.delayed(const Duration(milliseconds: 500));
    final now = container.read(dayExportOptionsProvider);
    expect(now.includeTimes, isFalse);
  });

  test('連續關掉兩個欄位，兩個都維持關閉並且存下來', () async {
    SharedPreferencesAsyncPlatform.instance = _SlowPrefs({});
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(dayExportOptionsProvider);
    final notifier = container.read(dayExportOptionsProvider.notifier);
    await notifier.update(
      container.read(dayExportOptionsProvider).copyWith(includeTimes: false),
    );
    await notifier.update(
      container.read(dayExportOptionsProvider).copyWith(includeSections: false),
    );
    await Future<void>.delayed(const Duration(milliseconds: 500));
    final now = container.read(dayExportOptionsProvider);
    expect(now.includeTimes, isFalse);
    expect(now.includeSections, isFalse);

    // 重開 app：讀回來還是關閉
    final again = ProviderContainer();
    addTearDown(again.dispose);
    again.read(dayExportOptionsProvider);
    await Future<void>.delayed(const Duration(milliseconds: 500));
    final reloaded = again.read(dayExportOptionsProvider);
    expect(reloaded.includeTimes, isFalse);
    expect(reloaded.includeSections, isFalse);
  });
}

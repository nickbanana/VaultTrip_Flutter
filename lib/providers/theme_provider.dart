import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vault_trip/theme/app_theme.dart';

/// 外觀設定。啟動時先用預設（深色），讀到儲存的值後再更新；
/// 讀取期間使用者若已手動選擇，以使用者的選擇為準。
class ThemeNotifier extends Notifier<AppThemeMode> {
  static const String _key = 'theme_mode';
  bool _chosen = false;

  @override
  AppThemeMode build() {
    _load();
    return AppThemeMode.dark;
  }

  Future<void> _load() async {
    try {
      final saved = await SharedPreferencesAsync().getString(_key);
      if (!_chosen && saved != null) state = AppThemeMode.fromStorage(saved);
    } catch (e) {
      debugPrint('讀取外觀設定失敗：$e');
    }
  }

  Future<void> select(AppThemeMode mode) async {
    _chosen = true;
    state = mode;
    try {
      await SharedPreferencesAsync().setString(_key, mode.storageValue);
    } catch (e) {
      debugPrint('儲存外觀設定失敗：$e');
    }
  }
}

final themeProvider = NotifierProvider<ThemeNotifier, AppThemeMode>(
  ThemeNotifier.new,
);

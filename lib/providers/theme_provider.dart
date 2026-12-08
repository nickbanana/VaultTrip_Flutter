import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vault_trip/theme/app_theme.dart';

const String _themeModeKey = 'theme_mode';

/// 讀取儲存的外觀設定；沒有或讀取失敗時回傳「跟隨系統」。
/// 在 `runApp` 之前呼叫，讓第一個畫面就是正確的外觀，不會先閃一下預設值。
Future<AppThemeMode> loadSavedThemeMode() async {
  try {
    final saved = await SharedPreferencesAsync().getString(_themeModeKey);
    return AppThemeMode.fromStorage(saved);
  } catch (e) {
    debugPrint('讀取外觀設定失敗：$e');
    return AppThemeMode.system;
  }
}

/// 啟動時讀到的外觀；由 `main()` 以 override 帶入，測試不帶入則為「跟隨系統」。
final initialThemeModeProvider = Provider<AppThemeMode>(
  (ref) => AppThemeMode.system,
);

class ThemeNotifier extends Notifier<AppThemeMode> {
  @override
  AppThemeMode build() => ref.read(initialThemeModeProvider);

  Future<void> select(AppThemeMode mode) async {
    state = mode;
    try {
      await SharedPreferencesAsync().setString(
        _themeModeKey,
        mode.storageValue,
      );
    } catch (e) {
      debugPrint('儲存外觀設定失敗：$e');
    }
  }
}

final themeProvider = NotifierProvider<ThemeNotifier, AppThemeMode>(
  ThemeNotifier.new,
);

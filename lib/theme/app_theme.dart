import 'package:material_ui/material_ui.dart';

/// 使用者可選的外觀。
enum AppThemeMode {
  /// 跟隨系統的淺色／深色
  system('system', '跟隨系統'),

  /// 淺色
  light('light', '淺色'),

  /// 深色
  dark('dark', '深色'),

  /// 純黑背景的深色（AMOLED 螢幕省電）
  amoled('amoled', '純黑');

  /// 存進設定的值
  final String storageValue;

  /// 設定頁顯示的名稱
  final String label;
  const AppThemeMode(this.storageValue, this.label);

  static AppThemeMode fromStorage(String? value) {
    return AppThemeMode.values.firstWhere(
      (m) => m.storageValue == value,
      orElse: () => AppThemeMode.system,
    );
  }

  /// 交給 [MaterialApp.themeMode] 的值（純黑也是深色主題）
  ThemeMode get materialThemeMode => switch (this) {
    AppThemeMode.system => ThemeMode.system,
    AppThemeMode.light => ThemeMode.light,
    AppThemeMode.dark || AppThemeMode.amoled => ThemeMode.dark,
  };
}

/// 配色的種子色
const Color appSeedColor = Color(0xFF00796B);

ThemeData buildLightTheme() => ThemeData(
  useMaterial3: true,
  colorScheme: ColorScheme.fromSeed(seedColor: appSeedColor),
);

/// 深色主題。[amoled] 為 true 時背景用純黑；
/// 卡片、導覽列等 `surfaceContainer*` 保持原色，才有層次。
ThemeData buildDarkTheme({bool amoled = false}) {
  var scheme = ColorScheme.fromSeed(
    seedColor: appSeedColor,
    brightness: Brightness.dark,
  );
  if (amoled) scheme = scheme.copyWith(surface: Colors.black);
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: amoled ? Colors.black : null,
  );
}

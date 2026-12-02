import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault_trip/providers/theme_provider.dart';
import 'package:vault_trip/theme/app_theme.dart';

void main() {
  test('儲存值對照，未知或空值退回跟隨系統', () {
    for (final m in AppThemeMode.values) {
      expect(AppThemeMode.fromStorage(m.storageValue), m);
    }
    expect(AppThemeMode.fromStorage(null), AppThemeMode.system);
    expect(AppThemeMode.fromStorage('???'), AppThemeMode.system);
  });

  test('純黑與深色都使用 Material 的深色模式', () {
    expect(AppThemeMode.amoled.materialThemeMode, ThemeMode.dark);
    expect(AppThemeMode.dark.materialThemeMode, ThemeMode.dark);
    expect(AppThemeMode.light.materialThemeMode, ThemeMode.light);
    expect(AppThemeMode.system.materialThemeMode, ThemeMode.system);
  });

  test('純黑主題的背景是黑色，一般深色不是', () {
    final amoled = buildDarkTheme(amoled: true);
    expect(amoled.colorScheme.surface, Colors.black);
    expect(amoled.scaffoldBackgroundColor, Colors.black);
    expect(amoled.brightness, Brightness.dark);

    final dark = buildDarkTheme();
    expect(dark.colorScheme.surface, isNot(Colors.black));
    expect(dark.scaffoldBackgroundColor, isNot(Colors.black));
  });

  test('外觀的初始值由啟動時讀到的設定帶入', () {
    final container = ProviderContainer(
      overrides: [
        initialThemeModeProvider.overrideWithValue(AppThemeMode.amoled),
      ],
    );
    addTearDown(container.dispose);
    expect(container.read(themeProvider), AppThemeMode.amoled);
  });

  test('沒有帶入時預設跟隨系統', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(container.read(themeProvider), AppThemeMode.system);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/providers/locale_provider.dart';

void main() {
  test('儲存值對得回語言，不認得的跟隨系統', () {
    for (final l in AppLanguage.values) {
      expect(AppLanguage.fromStorage(l.storageValue), l);
    }
    expect(AppLanguage.fromStorage(null), AppLanguage.system);
    expect(AppLanguage.fromStorage('fr'), AppLanguage.system);
  });

  test('跟隨系統：英文用英文，其他退回繁體中文', () {
    const supported = [Locale('zh'), Locale('en')];
    Locale pick(List<Locale>? d) => resolveAppLocale(d, supported);
    expect(pick(const [Locale('en', 'US')]), const Locale('en'));
    expect(pick(const [Locale('ja'), Locale('en')]), const Locale('en'));
    expect(pick(const [Locale('zh', 'TW')]), const Locale('zh', 'TW'));
    expect(pick(const [Locale('ja')]), const Locale('zh', 'TW'));
    expect(pick(null), const Locale('zh', 'TW'));
  });
}

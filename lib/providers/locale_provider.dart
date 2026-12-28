import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

const String _languageKey = 'app_language';

/// 介面語言的選擇。只影響畫面文字，不影響筆記檔案裡的格式與 schema。
enum AppLanguage {
  /// 跟隨系統：系統是英文就用英文，其他一律繁體中文
  system('system'),
  zh('zh'),
  en('en');

  /// 存進設定的值
  final String storageValue;
  const AppLanguage(this.storageValue);

  static AppLanguage fromStorage(String? value) => AppLanguage.values
      .firstWhere((l) => l.storageValue == value, orElse: () => system);

  /// 交給 [MaterialApp.locale]；跟隨系統時是 null
  Locale? get locale => switch (this) {
    AppLanguage.system => null,
    AppLanguage.zh => const Locale('zh', 'TW'),
    AppLanguage.en => const Locale('en'),
  };
}

/// 目前不支援系統語言時退回繁體中文（原本就只有繁體中文）
Locale resolveAppLocale(List<Locale>? device, Iterable<Locale> supported) {
  for (final l in device ?? const <Locale>[]) {
    if (l.languageCode == 'en') return const Locale('en');
    if (l.languageCode == 'zh') return const Locale('zh', 'TW');
  }
  return const Locale('zh', 'TW');
}

/// 讀取儲存的語言；沒有或失敗時「跟隨系統」。在 `runApp` 之前呼叫。
Future<AppLanguage> loadSavedLanguage() async {
  try {
    final saved = await SharedPreferencesAsync().getString(_languageKey);
    return AppLanguage.fromStorage(saved);
  } catch (e) {
    debugPrint('讀取語言設定失敗：$e');
    return AppLanguage.system;
  }
}

final initialLanguageProvider = Provider<AppLanguage>(
  (ref) => AppLanguage.system,
);

class LanguageNotifier extends Notifier<AppLanguage> {
  @override
  AppLanguage build() => ref.read(initialLanguageProvider);

  Future<void> select(AppLanguage language) async {
    state = language;
    try {
      await SharedPreferencesAsync().setString(
        _languageKey,
        language.storageValue,
      );
    } catch (e) {
      debugPrint('儲存語言設定失敗：$e');
    }
  }
}

final languageProvider = NotifierProvider<LanguageNotifier, AppLanguage>(
  LanguageNotifier.new,
);

/// 目前介面語言的字串（沒有 `BuildContext` 的地方用，例如通知與桌面小工具）
AppLocalizations currentL10n(AppLanguage language) {
  final locale =
      language.locale ??
      resolveAppLocale(
        PlatformDispatcher.instance.locales,
        AppLocalizations.supportedLocales,
      );
  return lookupAppLocalizations(locale);
}

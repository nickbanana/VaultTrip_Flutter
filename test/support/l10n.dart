import 'package:flutter/foundation.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 測試用的在地化設定：App 文字用繁體中文，Material 內建元件維持英文標籤
/// （既有測試用 `Save`、返回鈕這些英文文字找元件）。
/// 要測真正的 App 在地化設定，直接用 `MyApp`。
const testLocale = Locale('zh', 'TW');

const testLocalizationsDelegates = <LocalizationsDelegate<dynamic>>[
  AppLocalizations.delegate,
  _EnglishMaterial(),
  _EnglishWidgets(),
  _EnglishCupertino(),
];

class _EnglishMaterial extends LocalizationsDelegate<MaterialLocalizations> {
  const _EnglishMaterial();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<MaterialLocalizations> load(Locale locale) =>
      SynchronousFuture(const DefaultMaterialLocalizations());

  @override
  bool shouldReload(covariant LocalizationsDelegate<MaterialLocalizations> o) =>
      false;
}

class _EnglishWidgets extends LocalizationsDelegate<WidgetsLocalizations> {
  const _EnglishWidgets();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<WidgetsLocalizations> load(Locale locale) =>
      SynchronousFuture(const DefaultWidgetsLocalizations());

  @override
  bool shouldReload(covariant LocalizationsDelegate<WidgetsLocalizations> o) =>
      false;
}

class _EnglishCupertino extends LocalizationsDelegate<CupertinoLocalizations> {
  const _EnglishCupertino();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<CupertinoLocalizations> load(Locale locale) =>
      SynchronousFuture(const DefaultCupertinoLocalizations());

  @override
  bool shouldReload(
    covariant LocalizationsDelegate<CupertinoLocalizations> o,
  ) => false;
}

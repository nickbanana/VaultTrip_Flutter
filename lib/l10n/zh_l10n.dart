import 'package:flutter/widgets.dart';
import 'package:vault_trip/l10n/app_localizations.dart';

/// 沒指定語言時（測試、沒有畫面的程式）用的繁體中文字串
AppLocalizations get zhL10n => lookupAppLocalizations(const Locale('zh', 'TW'));

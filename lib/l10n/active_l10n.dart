import 'package:vault_trip/l10n/app_localizations.dart';
import 'package:vault_trip/l10n/zh_l10n.dart';

/// 目前畫面使用的語言字串，給沒有 `BuildContext` 的程式用（例外訊息這類
/// 最後會顯示給使用者看的文字）。由 `MyApp` 在建構時更新；測試與背景預設繁體中文。
AppLocalizations activeL10n = zhL10n;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('zh'),
  ];

  /// No description provided for @testBuildBanner.
  ///
  /// In zh, this message translates to:
  /// **'測試版'**
  String get testBuildBanner;

  /// No description provided for @navHome.
  ///
  /// In zh, this message translates to:
  /// **'首頁'**
  String get navHome;

  /// No description provided for @navItinerary.
  ///
  /// In zh, this message translates to:
  /// **'行程導覽'**
  String get navItinerary;

  /// No description provided for @navPlaces.
  ///
  /// In zh, this message translates to:
  /// **'景點導覽'**
  String get navPlaces;

  /// No description provided for @navShopping.
  ///
  /// In zh, this message translates to:
  /// **'代購清單'**
  String get navShopping;

  /// No description provided for @navSettings.
  ///
  /// In zh, this message translates to:
  /// **'設定'**
  String get navSettings;

  /// No description provided for @languageHeading.
  ///
  /// In zh, this message translates to:
  /// **'語言'**
  String get languageHeading;

  /// No description provided for @languageHelp.
  ///
  /// In zh, this message translates to:
  /// **'只改畫面上的文字。筆記裡的欄位名稱（例如「出發：」）和 schema 不受影響。'**
  String get languageHelp;

  /// No description provided for @languageSystem.
  ///
  /// In zh, this message translates to:
  /// **'跟隨系統'**
  String get languageSystem;

  /// No description provided for @languageZh.
  ///
  /// In zh, this message translates to:
  /// **'繁體中文'**
  String get languageZh;

  /// No description provided for @languageEn.
  ///
  /// In zh, this message translates to:
  /// **'English'**
  String get languageEn;

  /// No description provided for @homeTitle.
  ///
  /// In zh, this message translates to:
  /// **'首頁'**
  String get homeTitle;

  /// No description provided for @homeError.
  ///
  /// In zh, this message translates to:
  /// **'發生錯誤：{error}'**
  String homeError(Object error);

  /// No description provided for @homeFirstDay.
  ///
  /// In zh, this message translates to:
  /// **'第一天 {date}（{weekday}）'**
  String homeFirstDay(String date, String weekday);

  /// No description provided for @homeToday.
  ///
  /// In zh, this message translates to:
  /// **'今天'**
  String get homeToday;

  /// No description provided for @homeTomorrow.
  ///
  /// In zh, this message translates to:
  /// **'明天'**
  String get homeTomorrow;

  /// No description provided for @homeUnreadableTitle.
  ///
  /// In zh, this message translates to:
  /// **'{count} 份筆記讀不出來，沒有顯示'**
  String homeUnreadableTitle(int count);

  /// No description provided for @homeUnreadableBody.
  ///
  /// In zh, this message translates to:
  /// **'{paths}\n請確認檔案是 UTF-8 編碼。'**
  String homeUnreadableBody(String paths);

  /// No description provided for @homeNoNotes.
  ///
  /// In zh, this message translates to:
  /// **'沒有找到行程筆記'**
  String get homeNoNotes;

  /// No description provided for @homeNotStarted.
  ///
  /// In zh, this message translates to:
  /// **'{which}還沒出發，距離第一天（{first}）還有 {left} 天'**
  String homeNotStarted(String which, String first, int left);

  /// No description provided for @homeTripEnded.
  ///
  /// In zh, this message translates to:
  /// **'行程已結束（最後一天是 {last}）'**
  String homeTripEnded(String last);

  /// No description provided for @homeNothingPlanned.
  ///
  /// In zh, this message translates to:
  /// **'{which}沒有安排行程'**
  String homeNothingPlanned(String which);

  /// No description provided for @homeTodayInSentence.
  ///
  /// In zh, this message translates to:
  /// **'今天'**
  String get homeTodayInSentence;

  /// No description provided for @homeTomorrowInSentence.
  ///
  /// In zh, this message translates to:
  /// **'明天'**
  String get homeTomorrowInSentence;

  /// No description provided for @weekdayShort.
  ///
  /// In zh, this message translates to:
  /// **'{day, select, 1{一} 2{二} 3{三} 4{四} 5{五} 6{六} other{日}}'**
  String weekdayShort(String day);

  /// No description provided for @welcomeTitle.
  ///
  /// In zh, this message translates to:
  /// **'歡迎使用 Vault Trip'**
  String get welcomeTitle;

  /// No description provided for @welcomeBody.
  ///
  /// In zh, this message translates to:
  /// **'先選一個旅途資料夾：可以是你的 Obsidian 旅途資料夾，也可以選一個空資料夾，填好日期就幫你建好新的旅途。'**
  String get welcomeBody;

  /// No description provided for @welcomePickFolder.
  ///
  /// In zh, this message translates to:
  /// **'選擇旅途資料夾'**
  String get welcomePickFolder;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}

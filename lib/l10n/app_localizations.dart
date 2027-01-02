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

  /// No description provided for @reminderTitle.
  ///
  /// In zh, this message translates to:
  /// **'待辦提醒'**
  String get reminderTitle;

  /// No description provided for @reminderBody.
  ///
  /// In zh, this message translates to:
  /// **'待辦寫了 ⏰ 時間，就在那個時間跳出通知。沒標 JST 的提醒依手機目前的時區計算，換時區會自動重排；在 Obsidian 改了待辦，要打開 app 才會更新通知。'**
  String get reminderBody;

  /// No description provided for @reminderNoPermission.
  ///
  /// In zh, this message translates to:
  /// **'沒有通知權限，無法開啟提醒。請到系統設定允許通知。'**
  String get reminderNoPermission;

  /// No description provided for @reminderExactOffTitle.
  ///
  /// In zh, this message translates to:
  /// **'精確提醒未開啟'**
  String get reminderExactOffTitle;

  /// No description provided for @reminderExactOffBody.
  ///
  /// In zh, this message translates to:
  /// **'目前提醒可能會晚，螢幕關著時可能晚更久。允許「鬧鐘與提醒」後會準時，狀態列會多一個鬧鐘圖示。'**
  String get reminderExactOffBody;

  /// No description provided for @reminderGoEnable.
  ///
  /// In zh, this message translates to:
  /// **'前往開啟'**
  String get reminderGoEnable;

  /// No description provided for @reminderBatteryTitle.
  ///
  /// In zh, this message translates to:
  /// **'電池最佳化'**
  String get reminderBatteryTitle;

  /// No description provided for @reminderBatteryBody.
  ///
  /// In zh, this message translates to:
  /// **'部分手機的省電機制會延後或清掉提醒。把本 app 設成「不限制」比較可靠。'**
  String get reminderBatteryBody;

  /// No description provided for @reminderGoSettings.
  ///
  /// In zh, this message translates to:
  /// **'前往設定'**
  String get reminderGoSettings;

  /// No description provided for @diagLogBody.
  ///
  /// In zh, this message translates to:
  /// **'記錄全部 log（含效能），出問題時用'**
  String get diagLogBody;

  /// No description provided for @diagPerfTitle.
  ///
  /// In zh, this message translates to:
  /// **'效能'**
  String get diagPerfTitle;

  /// No description provided for @diagPerfBody.
  ///
  /// In zh, this message translates to:
  /// **'只記效能相關紀錄，例如重新解析旅途資料夾花多久'**
  String get diagPerfBody;

  /// No description provided for @diagNote.
  ///
  /// In zh, this message translates to:
  /// **'錯誤不用開開關，一律會記下來。紀錄存在 App 內部，不會寫進旅途資料夾；超過約 1 MB 會捨棄最舊的。'**
  String get diagNote;

  /// No description provided for @diagShare.
  ///
  /// In zh, this message translates to:
  /// **'分享紀錄'**
  String get diagShare;

  /// No description provided for @diagEmpty.
  ///
  /// In zh, this message translates to:
  /// **'目前沒有紀錄'**
  String get diagEmpty;

  /// No description provided for @diagClear.
  ///
  /// In zh, this message translates to:
  /// **'清除紀錄'**
  String get diagClear;

  /// No description provided for @diagCleared.
  ///
  /// In zh, this message translates to:
  /// **'已清除紀錄'**
  String get diagCleared;

  /// No description provided for @schemaCreated.
  ///
  /// In zh, this message translates to:
  /// **'已建立 schema.yml'**
  String get schemaCreated;

  /// No description provided for @schemaExists.
  ///
  /// In zh, this message translates to:
  /// **'資料夾內已有 schema.yml，未覆蓋'**
  String get schemaExists;

  /// No description provided for @schemaCreateFailed.
  ///
  /// In zh, this message translates to:
  /// **'無法建立 schema.yml：{error}'**
  String schemaCreateFailed(Object error);

  /// No description provided for @addFieldsTitle.
  ///
  /// In zh, this message translates to:
  /// **'加入缺少的欄位'**
  String get addFieldsTitle;

  /// No description provided for @addFieldsBody.
  ///
  /// In zh, this message translates to:
  /// **'會在 schema.yml 的景點欄位加入：\n{fields}\n\n只新增、放在「備註」之前，不動你改過的內容；加入前會先備份 schema.yml，既有的景點筆記不用改。'**
  String addFieldsBody(String fields);

  /// No description provided for @commonCancel.
  ///
  /// In zh, this message translates to:
  /// **'取消'**
  String get commonCancel;

  /// No description provided for @commonAdd.
  ///
  /// In zh, this message translates to:
  /// **'加入'**
  String get commonAdd;

  /// No description provided for @addFieldsNone.
  ///
  /// In zh, this message translates to:
  /// **'沒有需要加入的欄位'**
  String get addFieldsNone;

  /// No description provided for @addFieldsDone.
  ///
  /// In zh, this message translates to:
  /// **'已加入，原檔備份在 {backup}'**
  String addFieldsDone(String backup);

  /// No description provided for @addFieldsFailed.
  ///
  /// In zh, this message translates to:
  /// **'無法加入欄位：{error}'**
  String addFieldsFailed(Object error);

  /// No description provided for @settingsTitle.
  ///
  /// In zh, this message translates to:
  /// **'設定'**
  String get settingsTitle;

  /// No description provided for @settingsTripData.
  ///
  /// In zh, this message translates to:
  /// **'旅途資料'**
  String get settingsTripData;

  /// No description provided for @settingsVaultFolder.
  ///
  /// In zh, this message translates to:
  /// **'旅途資料夾'**
  String get settingsVaultFolder;

  /// No description provided for @accessLost.
  ///
  /// In zh, this message translates to:
  /// **'資料夾的存取授權已失效（被撤銷，或資料夾被刪除、移走）。請重新選擇資料夾。'**
  String get accessLost;

  /// No description provided for @accessLegacy.
  ///
  /// In zh, this message translates to:
  /// **'這是舊版設定的檔案路徑，新版不再要求「所有檔案存取」權限，請重新選擇資料夾。'**
  String get accessLegacy;

  /// No description provided for @settingsClearPath.
  ///
  /// In zh, this message translates to:
  /// **'清除路徑設定'**
  String get settingsClearPath;

  /// No description provided for @settingsSchemaHeading.
  ///
  /// In zh, this message translates to:
  /// **'旅途 schema'**
  String get settingsSchemaHeading;

  /// No description provided for @settingsSchemaLoadFailed.
  ///
  /// In zh, this message translates to:
  /// **'無法載入 schema：{error}'**
  String settingsSchemaLoadFailed(Object error);

  /// No description provided for @settingsDisplay.
  ///
  /// In zh, this message translates to:
  /// **'顯示'**
  String get settingsDisplay;

  /// No description provided for @settingsAppearance.
  ///
  /// In zh, this message translates to:
  /// **'外觀'**
  String get settingsAppearance;

  /// No description provided for @settingsTimelineSize.
  ///
  /// In zh, this message translates to:
  /// **'時間軸大小'**
  String get settingsTimelineSize;

  /// No description provided for @settingsTimelineBody.
  ///
  /// In zh, this message translates to:
  /// **'單日頁時間軸每小時的高度，會記住上次的選擇。單日頁右上角的「⋮」也能切換。'**
  String get settingsTimelineBody;

  /// No description provided for @settingsReminders.
  ///
  /// In zh, this message translates to:
  /// **'提醒'**
  String get settingsReminders;

  /// No description provided for @settingsUpdate.
  ///
  /// In zh, this message translates to:
  /// **'App 更新'**
  String get settingsUpdate;

  /// No description provided for @settingsUpdateBody.
  ///
  /// In zh, this message translates to:
  /// **'啟動時會自動檢查 Google Play 有沒有新版。只有從 Google Play 安裝的版本才能更新。'**
  String get settingsUpdateBody;

  /// No description provided for @settingsCheckUpdate.
  ///
  /// In zh, this message translates to:
  /// **'檢查更新'**
  String get settingsCheckUpdate;

  /// No description provided for @settingsAi.
  ///
  /// In zh, this message translates to:
  /// **'AI 協作'**
  String get settingsAi;

  /// No description provided for @settingsAdvanced.
  ///
  /// In zh, this message translates to:
  /// **'進階'**
  String get settingsAdvanced;

  /// No description provided for @settingsBrowseNotes.
  ///
  /// In zh, this message translates to:
  /// **'筆記瀏覽'**
  String get settingsBrowseNotes;

  /// No description provided for @settingsBrowseNotesBody.
  ///
  /// In zh, this message translates to:
  /// **'瀏覽旅途資料夾裡的檔案，查看或複製原始 Markdown'**
  String get settingsBrowseNotesBody;

  /// No description provided for @aiGuideTitle.
  ///
  /// In zh, this message translates to:
  /// **'給 AI 的規則'**
  String get aiGuideTitle;

  /// No description provided for @aiGuideFirst.
  ///
  /// In zh, this message translates to:
  /// **'貼進 AI 專案的指示，設定一次就好'**
  String get aiGuideFirst;

  /// No description provided for @aiGuideOutdated.
  ///
  /// In zh, this message translates to:
  /// **'規則有更新，請重新複製'**
  String get aiGuideOutdated;

  /// No description provided for @aiGuideCurrent.
  ///
  /// In zh, this message translates to:
  /// **'已複製過，目前是最新的'**
  String get aiGuideCurrent;

  /// No description provided for @aiIndexTitle.
  ///
  /// In zh, this message translates to:
  /// **'提供旅途總覽'**
  String get aiIndexTitle;

  /// No description provided for @aiIndexBody.
  ///
  /// In zh, this message translates to:
  /// **'有哪些天、清單與待選行程，附上連結讓 AI 自己選'**
  String get aiIndexBody;

  /// No description provided for @aiPasteTitle.
  ///
  /// In zh, this message translates to:
  /// **'貼上 AI 的修改'**
  String get aiPasteTitle;

  /// No description provided for @aiPasteBody.
  ///
  /// In zh, this message translates to:
  /// **'先在 AI 的對話裡複製回覆，看過差異再套用。用分享的也可以'**
  String get aiPasteBody;

  /// No description provided for @themeSystem.
  ///
  /// In zh, this message translates to:
  /// **'跟隨系統'**
  String get themeSystem;

  /// No description provided for @themeLight.
  ///
  /// In zh, this message translates to:
  /// **'淺色'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In zh, this message translates to:
  /// **'深色'**
  String get themeDark;

  /// No description provided for @themeAmoled.
  ///
  /// In zh, this message translates to:
  /// **'純黑'**
  String get themeAmoled;

  /// No description provided for @updateUnsupportedPlatform.
  ///
  /// In zh, this message translates to:
  /// **'這個平台不支援 App 內更新'**
  String get updateUnsupportedPlatform;

  /// No description provided for @updateCheckFailed.
  ///
  /// In zh, this message translates to:
  /// **'無法檢查更新。只有從 Google Play 安裝的版本才能用 App 內更新。'**
  String get updateCheckFailed;

  /// No description provided for @updateUpToDate.
  ///
  /// In zh, this message translates to:
  /// **'已經是最新版'**
  String get updateUpToDate;

  /// No description provided for @updateAvailable.
  ///
  /// In zh, this message translates to:
  /// **'有新版本可以更新'**
  String get updateAvailable;

  /// No description provided for @updateAction.
  ///
  /// In zh, this message translates to:
  /// **'更新'**
  String get updateAction;

  /// No description provided for @updateFailed.
  ///
  /// In zh, this message translates to:
  /// **'更新失敗，請稍後再試'**
  String get updateFailed;

  /// No description provided for @updateDownloaded.
  ///
  /// In zh, this message translates to:
  /// **'新版本已下載完成'**
  String get updateDownloaded;

  /// No description provided for @updateRestart.
  ///
  /// In zh, this message translates to:
  /// **'重新啟動'**
  String get updateRestart;

  /// No description provided for @updateInstallFailed.
  ///
  /// In zh, this message translates to:
  /// **'安裝更新失敗，請稍後再試'**
  String get updateInstallFailed;

  /// No description provided for @searchHint.
  ///
  /// In zh, this message translates to:
  /// **'搜尋行程、景點、待辦、筆記'**
  String get searchHint;

  /// No description provided for @searchClear.
  ///
  /// In zh, this message translates to:
  /// **'清除'**
  String get searchClear;

  /// No description provided for @searchPrompt.
  ///
  /// In zh, this message translates to:
  /// **'輸入關鍵字，多個關鍵字用空白分開'**
  String get searchPrompt;

  /// No description provided for @searchNoResults.
  ///
  /// In zh, this message translates to:
  /// **'沒有找到符合的內容'**
  String get searchNoResults;

  /// No description provided for @searchCollapse.
  ///
  /// In zh, this message translates to:
  /// **'收合'**
  String get searchCollapse;

  /// No description provided for @shareNoCoordinates.
  ///
  /// In zh, this message translates to:
  /// **'取不到座標，請手動補上'**
  String get shareNoCoordinates;

  /// No description provided for @shareAddPlace.
  ///
  /// In zh, this message translates to:
  /// **'加入景點'**
  String get shareAddPlace;

  /// No description provided for @shareUnsupported.
  ///
  /// In zh, this message translates to:
  /// **'只支援 Google 地圖與 Tabelog 的分享'**
  String get shareUnsupported;

  /// No description provided for @shareChooseFolderFirst.
  ///
  /// In zh, this message translates to:
  /// **'請先選擇旅途資料夾'**
  String get shareChooseFolderFirst;

  /// No description provided for @shareParsing.
  ///
  /// In zh, this message translates to:
  /// **'解析中…'**
  String get shareParsing;

  /// No description provided for @shareNoPlaceList.
  ///
  /// In zh, this message translates to:
  /// **'還沒有景點清單，先建立一份'**
  String get shareNoPlaceList;

  /// No description provided for @shareThisPlace.
  ///
  /// In zh, this message translates to:
  /// **'這個地點'**
  String get shareThisPlace;

  /// No description provided for @shareCreateList.
  ///
  /// In zh, this message translates to:
  /// **'建立新清單'**
  String get shareCreateList;

  /// No description provided for @shareListNotFound.
  ///
  /// In zh, this message translates to:
  /// **'找不到剛建立的清單'**
  String get shareListNotFound;

  /// No description provided for @shareListName.
  ///
  /// In zh, this message translates to:
  /// **'清單名稱'**
  String get shareListName;

  /// No description provided for @shareWhichFolder.
  ///
  /// In zh, this message translates to:
  /// **'放在哪個資料夾'**
  String get shareWhichFolder;

  /// No description provided for @shareRootFolder.
  ///
  /// In zh, this message translates to:
  /// **'（根目錄）'**
  String get shareRootFolder;

  /// No description provided for @commonCreate.
  ///
  /// In zh, this message translates to:
  /// **'建立'**
  String get commonCreate;

  /// No description provided for @newTripDates.
  ///
  /// In zh, this message translates to:
  /// **'出發日與回程日'**
  String get newTripDates;

  /// No description provided for @newTripRateNotFound.
  ///
  /// In zh, this message translates to:
  /// **'查不到匯率。可以自己填，或先留空，之後在設定裡再填'**
  String get newTripRateNotFound;

  /// No description provided for @newTripNumberAboveZero.
  ///
  /// In zh, this message translates to:
  /// **'請輸入大於 0 的數字'**
  String get newTripNumberAboveZero;

  /// No description provided for @newTripPickDates.
  ///
  /// In zh, this message translates to:
  /// **'先選日期'**
  String get newTripPickDates;

  /// No description provided for @newTripAreaBadName.
  ///
  /// In zh, this message translates to:
  /// **'區域的名稱不能當檔名'**
  String get newTripAreaBadName;

  /// No description provided for @newTripCurrencyMissing.
  ///
  /// In zh, this message translates to:
  /// **'幣別還沒填'**
  String get newTripCurrencyMissing;

  /// No description provided for @newTripRateInvalid.
  ///
  /// In zh, this message translates to:
  /// **'匯率不是有效的數字'**
  String get newTripRateInvalid;

  /// No description provided for @newTripNameMissing.
  ///
  /// In zh, this message translates to:
  /// **'旅途名稱還沒填'**
  String get newTripNameMissing;

  /// No description provided for @newTripNameBadName.
  ///
  /// In zh, this message translates to:
  /// **'旅途名稱不能當檔名'**
  String get newTripNameBadName;

  /// No description provided for @newTripCreate.
  ///
  /// In zh, this message translates to:
  /// **'建立旅途'**
  String get newTripCreate;

  /// No description provided for @newTripIntro.
  ///
  /// In zh, this message translates to:
  /// **'這是空的資料夾。填好之後會幫你建立筆記，也可以在 Obsidian 裡改。'**
  String get newTripIntro;

  /// No description provided for @newTripDate.
  ///
  /// In zh, this message translates to:
  /// **'日期'**
  String get newTripDate;

  /// No description provided for @newTripPickRange.
  ///
  /// In zh, this message translates to:
  /// **'選出發日與回程日'**
  String get newTripPickRange;

  /// No description provided for @newTripAreas.
  ///
  /// In zh, this message translates to:
  /// **'要去的區域（可不填）'**
  String get newTripAreas;

  /// No description provided for @newTripAreasHelp.
  ///
  /// In zh, this message translates to:
  /// **'一區一份景點清單，之後也可以再加'**
  String get newTripAreasHelp;

  /// No description provided for @newTripExpenseCurrency.
  ///
  /// In zh, this message translates to:
  /// **'花費的幣別'**
  String get newTripExpenseCurrency;

  /// No description provided for @newTripConvertTo.
  ///
  /// In zh, this message translates to:
  /// **'換算成（和花費相同就不換算）'**
  String get newTripConvertTo;

  /// No description provided for @newTripItineraryNotes.
  ///
  /// In zh, this message translates to:
  /// **'行程筆記'**
  String get newTripItineraryNotes;

  /// No description provided for @newTripOnePerDay.
  ///
  /// In zh, this message translates to:
  /// **'一天一份'**
  String get newTripOnePerDay;

  /// No description provided for @newTripOnePerDayHelp.
  ///
  /// In zh, this message translates to:
  /// **'手機和電腦改不同天，不會互相衝突'**
  String get newTripOnePerDayHelp;

  /// No description provided for @newTripOneForTrip.
  ///
  /// In zh, this message translates to:
  /// **'整趟一份'**
  String get newTripOneForTrip;

  /// No description provided for @newTripOneForTripHelp.
  ///
  /// In zh, this message translates to:
  /// **'在 Obsidian 可以一次看完'**
  String get newTripOneForTripHelp;

  /// No description provided for @newTripName.
  ///
  /// In zh, this message translates to:
  /// **'旅途名稱（當檔名）'**
  String get newTripName;

  /// No description provided for @newTripWillCreate.
  ///
  /// In zh, this message translates to:
  /// **'會建立'**
  String get newTripWillCreate;

  /// No description provided for @newTripLoading.
  ///
  /// In zh, this message translates to:
  /// **'載入中…'**
  String get newTripLoading;

  /// No description provided for @newTripSeeSample.
  ///
  /// In zh, this message translates to:
  /// **'看看範例'**
  String get newTripSeeSample;

  /// No description provided for @newTripRetry.
  ///
  /// In zh, this message translates to:
  /// **'再試一次'**
  String get newTripRetry;

  /// No description provided for @newTripUpdating.
  ///
  /// In zh, this message translates to:
  /// **'更新中…'**
  String get newTripUpdating;

  /// No description provided for @newTripFetchLatest.
  ///
  /// In zh, this message translates to:
  /// **'抓最新'**
  String get newTripFetchLatest;

  /// No description provided for @newTripOther.
  ///
  /// In zh, this message translates to:
  /// **'其他'**
  String get newTripOther;

  /// No description provided for @newTripCurrencyHint.
  ///
  /// In zh, this message translates to:
  /// **'幣別（例如 英鎊，或代碼 GBP）'**
  String get newTripCurrencyHint;

  /// No description provided for @searchShowAll.
  ///
  /// In zh, this message translates to:
  /// **'顯示全部 {count} 筆'**
  String searchShowAll(int count);

  /// No description provided for @shareReadFailed.
  ///
  /// In zh, this message translates to:
  /// **'無法讀取筆記：{error}'**
  String shareReadFailed(Object error);

  /// No description provided for @shareWhichList.
  ///
  /// In zh, this message translates to:
  /// **'要把「{place}」加到哪一份清單？'**
  String shareWhichList(String place);

  /// No description provided for @shareNearest.
  ///
  /// In zh, this message translates to:
  /// **'最近 · {distance}'**
  String shareNearest(String distance);

  /// No description provided for @shareCreateListFailed.
  ///
  /// In zh, this message translates to:
  /// **'無法建立清單：{error}'**
  String shareCreateListFailed(Object error);

  /// No description provided for @distanceMeters.
  ///
  /// In zh, this message translates to:
  /// **'{meters} 公尺'**
  String distanceMeters(int meters);

  /// No description provided for @distanceKm.
  ///
  /// In zh, this message translates to:
  /// **'{km} 公里'**
  String distanceKm(String km);

  /// No description provided for @newTripMaxDays.
  ///
  /// In zh, this message translates to:
  /// **'最多 {days} 天'**
  String newTripMaxDays(int days);

  /// No description provided for @newTripDayCount.
  ///
  /// In zh, this message translates to:
  /// **'（{count} 天）'**
  String newTripDayCount(int count);

  /// No description provided for @newTripWillCreateFiles.
  ///
  /// In zh, this message translates to:
  /// **'會建立 {count} 個檔案'**
  String newTripWillCreateFiles(int count);

  /// No description provided for @newTripRetryNote.
  ///
  /// In zh, this message translates to:
  /// **'{error}\n再試一次會從沒建立的繼續，已經有的不會覆蓋。'**
  String newTripRetryNote(String error);

  /// No description provided for @newTripCreating.
  ///
  /// In zh, this message translates to:
  /// **'建立中 {done}／{total}'**
  String newTripCreating(int done, String total);

  /// No description provided for @newTripRateLabel.
  ///
  /// In zh, this message translates to:
  /// **'1 {from} = 幾 {to}（空白先不換算）'**
  String newTripRateLabel(String from, String to);

  /// No description provided for @countdownBefore.
  ///
  /// In zh, this message translates to:
  /// **'距離出發還有'**
  String get countdownBefore;

  /// No description provided for @countdownDays.
  ///
  /// In zh, this message translates to:
  /// **'天'**
  String get countdownDays;

  /// No description provided for @expenseAdd.
  ///
  /// In zh, this message translates to:
  /// **'記一筆'**
  String get expenseAdd;

  /// No description provided for @expensePickDate.
  ///
  /// In zh, this message translates to:
  /// **'選日期'**
  String get expensePickDate;

  /// No description provided for @todoWhichItinerary.
  ///
  /// In zh, this message translates to:
  /// **'新增到哪一份行程？'**
  String get todoWhichItinerary;

  /// No description provided for @todoSectionTitle.
  ///
  /// In zh, this message translates to:
  /// **'待辦事項'**
  String get todoSectionTitle;

  /// No description provided for @todoEmpty.
  ///
  /// In zh, this message translates to:
  /// **'還沒有待辦事項。'**
  String get todoEmpty;

  /// No description provided for @todoAdd.
  ///
  /// In zh, this message translates to:
  /// **'新增待辦'**
  String get todoAdd;

  /// No description provided for @discardTitle.
  ///
  /// In zh, this message translates to:
  /// **'放棄修改？'**
  String get discardTitle;

  /// No description provided for @discardKeepEditing.
  ///
  /// In zh, this message translates to:
  /// **'繼續編輯'**
  String get discardKeepEditing;

  /// No description provided for @discardConfirm.
  ///
  /// In zh, this message translates to:
  /// **'放棄'**
  String get discardConfirm;

  /// No description provided for @exportMenuTooltip.
  ///
  /// In zh, this message translates to:
  /// **'匯出或提供給 AI'**
  String get exportMenuTooltip;

  /// No description provided for @exportMenuAi.
  ///
  /// In zh, this message translates to:
  /// **'提供給 AI'**
  String get exportMenuAi;

  /// No description provided for @searchFabLabel.
  ///
  /// In zh, this message translates to:
  /// **'搜尋'**
  String get searchFabLabel;

  /// No description provided for @moreActions.
  ///
  /// In zh, this message translates to:
  /// **'更多動作'**
  String get moreActions;

  /// No description provided for @viewSource.
  ///
  /// In zh, this message translates to:
  /// **'查看原始檔'**
  String get viewSource;

  /// No description provided for @pathNotChosen.
  ///
  /// In zh, this message translates to:
  /// **'未選擇'**
  String get pathNotChosen;

  /// No description provided for @folderNoSchemaTitle.
  ///
  /// In zh, this message translates to:
  /// **'沒有找到 schema.yml'**
  String get folderNoSchemaTitle;

  /// No description provided for @folderCreateSchema.
  ///
  /// In zh, this message translates to:
  /// **'建立 schema.yml'**
  String get folderCreateSchema;

  /// No description provided for @folderNotNow.
  ///
  /// In zh, this message translates to:
  /// **'先不要'**
  String get folderNotNow;

  /// No description provided for @schemaStatusNoFolder.
  ///
  /// In zh, this message translates to:
  /// **'尚未選擇旅途資料夾，目前使用內建 schema。'**
  String get schemaStatusNoFolder;

  /// No description provided for @schemaStatusMissing.
  ///
  /// In zh, this message translates to:
  /// **'資料夾內沒有 schema.yml，目前使用內建 schema。'**
  String get schemaStatusMissing;

  /// No description provided for @schemaStatusCreate.
  ///
  /// In zh, this message translates to:
  /// **'在資料夾建立 schema.yml'**
  String get schemaStatusCreate;

  /// No description provided for @schemaEdit.
  ///
  /// In zh, this message translates to:
  /// **'編輯 schema'**
  String get schemaEdit;

  /// No description provided for @timeTidyTitle.
  ///
  /// In zh, this message translates to:
  /// **'整理時間寫法'**
  String get timeTidyTitle;

  /// No description provided for @selectAllNone.
  ///
  /// In zh, this message translates to:
  /// **'全選／全不選'**
  String get selectAllNone;

  /// No description provided for @placesEmpty.
  ///
  /// In zh, this message translates to:
  /// **'沒有找到景點筆記。\n請確保您的筆記符合景點清單模板的結構。'**
  String get placesEmpty;

  /// No description provided for @placesAll.
  ///
  /// In zh, this message translates to:
  /// **'全部'**
  String get placesAll;

  /// No description provided for @placesFillCoordinates.
  ///
  /// In zh, this message translates to:
  /// **'逐個補座標'**
  String get placesFillCoordinates;

  /// No description provided for @missingCoordsTitle.
  ///
  /// In zh, this message translates to:
  /// **'補上缺的座標'**
  String get missingCoordsTitle;

  /// No description provided for @missingCoordsNoFields.
  ///
  /// In zh, this message translates to:
  /// **'這份 schema 的景點沒有經緯度欄位，無法補座標。'**
  String get missingCoordsNoFields;

  /// No description provided for @missingCoordsAllDone.
  ///
  /// In zh, this message translates to:
  /// **'所有景點都有座標了。'**
  String get missingCoordsAllDone;

  /// No description provided for @coordsPlaceChanged.
  ///
  /// In zh, this message translates to:
  /// **'這個景點剛被改過，請回清單重新整理後再試'**
  String get coordsPlaceChanged;

  /// No description provided for @coordsFileChanged.
  ///
  /// In zh, this message translates to:
  /// **'檔案剛被修改，請再試一次'**
  String get coordsFileChanged;

  /// No description provided for @mapPickerTitle.
  ///
  /// In zh, this message translates to:
  /// **'在地圖上選位置'**
  String get mapPickerTitle;

  /// No description provided for @mapPickerHint.
  ///
  /// In zh, this message translates to:
  /// **'拖動地圖，讓中央的圖釘對準位置'**
  String get mapPickerHint;

  /// No description provided for @mapPickerUse.
  ///
  /// In zh, this message translates to:
  /// **'使用這個位置'**
  String get mapPickerUse;

  /// No description provided for @mapTapForDetails.
  ///
  /// In zh, this message translates to:
  /// **'點這裡看詳情'**
  String get mapTapForDetails;

  /// No description provided for @mapTapToAddToDay.
  ///
  /// In zh, this message translates to:
  /// **'點這裡加入當天'**
  String get mapTapToAddToDay;

  /// No description provided for @mapNoData.
  ///
  /// In zh, this message translates to:
  /// **'無地圖資料'**
  String get mapNoData;

  /// No description provided for @mapPlaceLocation.
  ///
  /// In zh, this message translates to:
  /// **'景點位置'**
  String get mapPlaceLocation;

  /// No description provided for @mapNoDataHere.
  ///
  /// In zh, this message translates to:
  /// **'此區域無地圖資料'**
  String get mapNoDataHere;

  /// No description provided for @mapOpenGoogleFailed.
  ///
  /// In zh, this message translates to:
  /// **'無法開啟 Google 地圖'**
  String get mapOpenGoogleFailed;

  /// No description provided for @mapOpenFailed.
  ///
  /// In zh, this message translates to:
  /// **'無法開啟地圖'**
  String get mapOpenFailed;

  /// No description provided for @mapOpen.
  ///
  /// In zh, this message translates to:
  /// **'開啟地圖'**
  String get mapOpen;

  /// No description provided for @viewerCopied.
  ///
  /// In zh, this message translates to:
  /// **'已複製 Markdown'**
  String get viewerCopied;

  /// No description provided for @viewerShare.
  ///
  /// In zh, this message translates to:
  /// **'分享'**
  String get viewerShare;

  /// No description provided for @viewerCopyMarkdown.
  ///
  /// In zh, this message translates to:
  /// **'複製 Markdown'**
  String get viewerCopyMarkdown;

  /// No description provided for @viewerShareText.
  ///
  /// In zh, this message translates to:
  /// **'分享 Markdown 文字'**
  String get viewerShareText;

  /// No description provided for @viewerShareFile.
  ///
  /// In zh, this message translates to:
  /// **'分享 .md 檔'**
  String get viewerShareFile;

  /// No description provided for @markdownImage.
  ///
  /// In zh, this message translates to:
  /// **'圖片'**
  String get markdownImage;

  /// No description provided for @saveFailed.
  ///
  /// In zh, this message translates to:
  /// **'儲存失敗'**
  String get saveFailed;

  /// No description provided for @todoAddFailed.
  ///
  /// In zh, this message translates to:
  /// **'新增待辦失敗'**
  String get todoAddFailed;

  /// No description provided for @leaveReminderNeedsTime.
  ///
  /// In zh, this message translates to:
  /// **'出門提醒需要項目有開始時間，這一天也要有日期'**
  String get leaveReminderNeedsTime;

  /// No description provided for @leaveReminderAddFailed.
  ///
  /// In zh, this message translates to:
  /// **'新增出門提醒失敗'**
  String get leaveReminderAddFailed;

  /// No description provided for @addFailed.
  ///
  /// In zh, this message translates to:
  /// **'加入失敗'**
  String get addFailed;

  /// No description provided for @dayGone.
  ///
  /// In zh, this message translates to:
  /// **'這一天已經不存在。'**
  String get dayGone;

  /// No description provided for @dayPrevious.
  ///
  /// In zh, this message translates to:
  /// **'前一天'**
  String get dayPrevious;

  /// No description provided for @dayNext.
  ///
  /// In zh, this message translates to:
  /// **'後一天'**
  String get dayNext;

  /// No description provided for @showModeTitle.
  ///
  /// In zh, this message translates to:
  /// **'出示模式'**
  String get showModeTitle;

  /// No description provided for @dayExport.
  ///
  /// In zh, this message translates to:
  /// **'匯出這一天'**
  String get dayExport;

  /// No description provided for @commonMore.
  ///
  /// In zh, this message translates to:
  /// **'更多'**
  String get commonMore;

  /// No description provided for @dayPostpone.
  ///
  /// In zh, this message translates to:
  /// **'順延後面的行程'**
  String get dayPostpone;

  /// No description provided for @dayWholeNote.
  ///
  /// In zh, this message translates to:
  /// **'整份筆記'**
  String get dayWholeNote;

  /// No description provided for @itemAdd.
  ///
  /// In zh, this message translates to:
  /// **'新增項目'**
  String get itemAdd;

  /// No description provided for @dayNoItems.
  ///
  /// In zh, this message translates to:
  /// **'這一天還沒有項目。'**
  String get dayNoItems;

  /// No description provided for @commonDelete.
  ///
  /// In zh, this message translates to:
  /// **'刪除'**
  String get commonDelete;

  /// No description provided for @editBlockMode.
  ///
  /// In zh, this message translates to:
  /// **'區塊編輯'**
  String get editBlockMode;

  /// No description provided for @editShowSource.
  ///
  /// In zh, this message translates to:
  /// **'顯示原文'**
  String get editShowSource;

  /// No description provided for @commonSave.
  ///
  /// In zh, this message translates to:
  /// **'儲存'**
  String get commonSave;

  /// No description provided for @editCitePlace.
  ///
  /// In zh, this message translates to:
  /// **'引用景點'**
  String get editCitePlace;

  /// No description provided for @editSortByTime.
  ///
  /// In zh, this message translates to:
  /// **'依時間排序'**
  String get editSortByTime;

  /// No description provided for @editDayMarkdown.
  ///
  /// In zh, this message translates to:
  /// **'這一天的行程（Markdown）'**
  String get editDayMarkdown;

  /// No description provided for @editBlockMarkdown.
  ///
  /// In zh, this message translates to:
  /// **'這個區塊的內容（Markdown）'**
  String get editBlockMarkdown;

  /// No description provided for @thisDay.
  ///
  /// In zh, this message translates to:
  /// **'這一天'**
  String get thisDay;

  /// No description provided for @thisBlock.
  ///
  /// In zh, this message translates to:
  /// **'這個區塊'**
  String get thisBlock;

  /// No description provided for @editSetTime.
  ///
  /// In zh, this message translates to:
  /// **'設定時間'**
  String get editSetTime;

  /// No description provided for @editTimeOverlap.
  ///
  /// In zh, this message translates to:
  /// **'與其他項目的時間重疊'**
  String get editTimeOverlap;

  /// No description provided for @editMoveUp.
  ///
  /// In zh, this message translates to:
  /// **'上移'**
  String get editMoveUp;

  /// No description provided for @editMoveDown.
  ///
  /// In zh, this message translates to:
  /// **'下移'**
  String get editMoveDown;

  /// No description provided for @editIndent.
  ///
  /// In zh, this message translates to:
  /// **'縮排'**
  String get editIndent;

  /// No description provided for @editOutdent.
  ///
  /// In zh, this message translates to:
  /// **'取消縮排'**
  String get editOutdent;

  /// No description provided for @editChangePlace.
  ///
  /// In zh, this message translates to:
  /// **'換景點'**
  String get editChangePlace;

  /// No description provided for @editItem.
  ///
  /// In zh, this message translates to:
  /// **'項目'**
  String get editItem;

  /// No description provided for @editKeptAsIs.
  ///
  /// In zh, this message translates to:
  /// **'已原樣保留'**
  String get editKeptAsIs;

  /// No description provided for @editBlockDuplicated.
  ///
  /// In zh, this message translates to:
  /// **'這個區塊在檔案裡出現多次，請到 Obsidian 修改'**
  String get editBlockDuplicated;

  /// No description provided for @itemEdit.
  ///
  /// In zh, this message translates to:
  /// **'編輯項目'**
  String get itemEdit;

  /// No description provided for @itemChoosePlace.
  ///
  /// In zh, this message translates to:
  /// **'選擇景點（選填）'**
  String get itemChoosePlace;

  /// No description provided for @itemClearPlace.
  ///
  /// In zh, this message translates to:
  /// **'清除景點'**
  String get itemClearPlace;

  /// No description provided for @itemTitle.
  ///
  /// In zh, this message translates to:
  /// **'標題'**
  String get itemTitle;

  /// No description provided for @itemTitleOptional.
  ///
  /// In zh, this message translates to:
  /// **'標題（選填，留空就用景點名）'**
  String get itemTitleOptional;

  /// No description provided for @itemAllDay.
  ///
  /// In zh, this message translates to:
  /// **'全日'**
  String get itemAllDay;

  /// No description provided for @itemNoTime.
  ///
  /// In zh, this message translates to:
  /// **'不設定時間'**
  String get itemNoTime;

  /// No description provided for @itemNoEndTime.
  ///
  /// In zh, this message translates to:
  /// **'結束時間未設定'**
  String get itemNoEndTime;

  /// No description provided for @itemNotes.
  ///
  /// In zh, this message translates to:
  /// **'說明'**
  String get itemNotes;

  /// No description provided for @itemNotesHelp.
  ///
  /// In zh, this message translates to:
  /// **'一行一點；行首多打空白就是下一層；景點用「引用景點」插入'**
  String get itemNotesHelp;

  /// No description provided for @itemAddExpense.
  ///
  /// In zh, this message translates to:
  /// **'記一筆花費'**
  String get itemAddExpense;

  /// No description provided for @itemDelete.
  ///
  /// In zh, this message translates to:
  /// **'刪除這個項目'**
  String get itemDelete;

  /// No description provided for @tripExportAll.
  ///
  /// In zh, this message translates to:
  /// **'匯出整份行程'**
  String get tripExportAll;

  /// No description provided for @todoEnableTitle.
  ///
  /// In zh, this message translates to:
  /// **'啟用待辦事項'**
  String get todoEnableTitle;

  /// No description provided for @todoEnableBody.
  ///
  /// In zh, this message translates to:
  /// **'旅途資料夾的 schema.yml 還沒有待辦區塊'**
  String get todoEnableBody;

  /// No description provided for @commonEnable.
  ///
  /// In zh, this message translates to:
  /// **'啟用'**
  String get commonEnable;

  /// No description provided for @enableFailed.
  ///
  /// In zh, this message translates to:
  /// **'啟用失敗'**
  String get enableFailed;

  /// No description provided for @dayNew.
  ///
  /// In zh, this message translates to:
  /// **'新增一天'**
  String get dayNew;

  /// No description provided for @dayDelete.
  ///
  /// In zh, this message translates to:
  /// **'刪除這一天'**
  String get dayDelete;

  /// No description provided for @dayNewWhich.
  ///
  /// In zh, this message translates to:
  /// **'新增哪一天？'**
  String get dayNewWhich;

  /// No description provided for @dayAddFailed.
  ///
  /// In zh, this message translates to:
  /// **'無法新增'**
  String get dayAddFailed;

  /// No description provided for @dayEmpty.
  ///
  /// In zh, this message translates to:
  /// **'這一天沒有內容。'**
  String get dayEmpty;

  /// No description provided for @dayDeleteFailed.
  ///
  /// In zh, this message translates to:
  /// **'無法刪除'**
  String get dayDeleteFailed;

  /// No description provided for @wishlistTitle.
  ///
  /// In zh, this message translates to:
  /// **'待選行程'**
  String get wishlistTitle;

  /// No description provided for @itineraryExport.
  ///
  /// In zh, this message translates to:
  /// **'匯出行程'**
  String get itineraryExport;

  /// No description provided for @listModeList.
  ///
  /// In zh, this message translates to:
  /// **'清單模式'**
  String get listModeList;

  /// No description provided for @listModeCalendar.
  ///
  /// In zh, this message translates to:
  /// **'月曆模式'**
  String get listModeCalendar;

  /// No description provided for @itineraryEmpty.
  ///
  /// In zh, this message translates to:
  /// **'沒有找到行程筆記。\n可以新增第一天，或確認筆記符合行程模板的結構。'**
  String get itineraryEmpty;

  /// No description provided for @itineraryUndated.
  ///
  /// In zh, this message translates to:
  /// **'認不出日期的行程'**
  String get itineraryUndated;

  /// No description provided for @itineraryWhole.
  ///
  /// In zh, this message translates to:
  /// **'整份'**
  String get itineraryWhole;

  /// No description provided for @itineraryNoItems.
  ///
  /// In zh, this message translates to:
  /// **'還沒有項目'**
  String get itineraryNoItems;

  /// No description provided for @wishNew.
  ///
  /// In zh, this message translates to:
  /// **'新增待選行程'**
  String get wishNew;

  /// No description provided for @commonSaving.
  ///
  /// In zh, this message translates to:
  /// **'儲存中…'**
  String get commonSaving;

  /// No description provided for @wishName.
  ///
  /// In zh, this message translates to:
  /// **'名稱'**
  String get wishName;

  /// No description provided for @wishArea.
  ///
  /// In zh, this message translates to:
  /// **'區域（可不填）'**
  String get wishArea;

  /// No description provided for @wishAreaHelp.
  ///
  /// In zh, this message translates to:
  /// **'有選景點時，會依景點所在的清單分區'**
  String get wishAreaHelp;

  /// No description provided for @wishNotes.
  ///
  /// In zh, this message translates to:
  /// **'說明（可不填）'**
  String get wishNotes;

  /// No description provided for @wishPlaces.
  ///
  /// In zh, this message translates to:
  /// **'要去的點'**
  String get wishPlaces;

  /// No description provided for @commonRemove.
  ///
  /// In zh, this message translates to:
  /// **'移除'**
  String get commonRemove;

  /// No description provided for @wishTypePlace.
  ///
  /// In zh, this message translates to:
  /// **'還沒建景點的直接打字'**
  String get wishTypePlace;

  /// No description provided for @wishPickFromList.
  ///
  /// In zh, this message translates to:
  /// **'從景點清單選'**
  String get wishPickFromList;

  /// No description provided for @rescheduleLeaveKept.
  ///
  /// In zh, this message translates to:
  /// **'，有出門提醒沒有刪掉，請自己確認'**
  String get rescheduleLeaveKept;

  /// No description provided for @wishPickDayFailed.
  ///
  /// In zh, this message translates to:
  /// **'就選這天失敗'**
  String get wishPickDayFailed;

  /// No description provided for @rescheduleOriginalDay.
  ///
  /// In zh, this message translates to:
  /// **'原本那天'**
  String get rescheduleOriginalDay;

  /// No description provided for @rescheduleLeaveNotMoved.
  ///
  /// In zh, this message translates to:
  /// **'，出門提醒沒有跟著改，請自己確認'**
  String get rescheduleLeaveNotMoved;

  /// No description provided for @moveDayFailed.
  ///
  /// In zh, this message translates to:
  /// **'移到別天失敗'**
  String get moveDayFailed;

  /// No description provided for @returnToWishlistFailed.
  ///
  /// In zh, this message translates to:
  /// **'退回待選失敗'**
  String get returnToWishlistFailed;

  /// No description provided for @postponeNoUpcoming.
  ///
  /// In zh, this message translates to:
  /// **'今天沒有還沒開始的項目'**
  String get postponeNoUpcoming;

  /// No description provided for @postponeNoTimed.
  ///
  /// In zh, this message translates to:
  /// **'這一天沒有寫時間的項目'**
  String get postponeNoTimed;

  /// No description provided for @rescheduleLeaveNotChanged.
  ///
  /// In zh, this message translates to:
  /// **'，有出門提醒沒有跟著改，請自己確認'**
  String get rescheduleLeaveNotChanged;

  /// No description provided for @postponeFailed.
  ///
  /// In zh, this message translates to:
  /// **'順延失敗'**
  String get postponeFailed;

  /// No description provided for @shoppingCreateNoteFailed.
  ///
  /// In zh, this message translates to:
  /// **'建立代購清單筆記失敗'**
  String get shoppingCreateNoteFailed;

  /// No description provided for @shoppingNothingToMove.
  ///
  /// In zh, this message translates to:
  /// **'行程筆記裡沒有可以搬的代購項目'**
  String get shoppingNothingToMove;

  /// No description provided for @moveFailed.
  ///
  /// In zh, this message translates to:
  /// **'搬移失敗'**
  String get moveFailed;

  /// No description provided for @shoppingMoveFromItinerary.
  ///
  /// In zh, this message translates to:
  /// **'把行程筆記裡的代購搬進代購清單筆記'**
  String get shoppingMoveFromItinerary;

  /// No description provided for @commonNew.
  ///
  /// In zh, this message translates to:
  /// **'新增'**
  String get commonNew;

  /// No description provided for @shoppingByClient.
  ///
  /// In zh, this message translates to:
  /// **'委託人'**
  String get shoppingByClient;

  /// No description provided for @shoppingByPlace.
  ///
  /// In zh, this message translates to:
  /// **'地點'**
  String get shoppingByPlace;

  /// No description provided for @shoppingByDate.
  ///
  /// In zh, this message translates to:
  /// **'日期'**
  String get shoppingByDate;

  /// No description provided for @shoppingUnboughtFirst.
  ///
  /// In zh, this message translates to:
  /// **'未買優先'**
  String get shoppingUnboughtFirst;

  /// No description provided for @commonAll.
  ///
  /// In zh, this message translates to:
  /// **'全部'**
  String get commonAll;

  /// No description provided for @shoppingUnbought.
  ///
  /// In zh, this message translates to:
  /// **'未買'**
  String get shoppingUnbought;

  /// No description provided for @shoppingBought.
  ///
  /// In zh, this message translates to:
  /// **'已買'**
  String get shoppingBought;

  /// No description provided for @shoppingUnreceived.
  ///
  /// In zh, this message translates to:
  /// **'未收款'**
  String get shoppingUnreceived;

  /// No description provided for @shoppingNoSection.
  ///
  /// In zh, this message translates to:
  /// **'這個 schema 沒有代購區塊。'**
  String get shoppingNoSection;

  /// No description provided for @shoppingNoMatches.
  ///
  /// In zh, this message translates to:
  /// **'沒有符合的代購項目。'**
  String get shoppingNoMatches;

  /// No description provided for @shoppingSettle.
  ///
  /// In zh, this message translates to:
  /// **'結算'**
  String get shoppingSettle;

  /// No description provided for @shoppingReceivedUndo.
  ///
  /// In zh, this message translates to:
  /// **'已收款（點一下改回未收）'**
  String get shoppingReceivedUndo;

  /// No description provided for @shoppingUnreceivedMark.
  ///
  /// In zh, this message translates to:
  /// **'未收款（點一下標記已收）'**
  String get shoppingUnreceivedMark;

  /// No description provided for @shoppingPickCandidate.
  ///
  /// In zh, this message translates to:
  /// **'選一個候選景點開啟'**
  String get shoppingPickCandidate;

  /// No description provided for @settleRateUpdateFailed.
  ///
  /// In zh, this message translates to:
  /// **'更新失敗，沿用原本的匯率'**
  String get settleRateUpdateFailed;

  /// No description provided for @settleMarkTitle.
  ///
  /// In zh, this message translates to:
  /// **'標為已收款？'**
  String get settleMarkTitle;

  /// No description provided for @settleMark.
  ///
  /// In zh, this message translates to:
  /// **'標為已收款'**
  String get settleMark;

  /// No description provided for @settleMarked.
  ///
  /// In zh, this message translates to:
  /// **'已標為已收款'**
  String get settleMarked;

  /// No description provided for @settleNoBought.
  ///
  /// In zh, this message translates to:
  /// **'沒有已買的項目。'**
  String get settleNoBought;

  /// No description provided for @settleFee.
  ///
  /// In zh, this message translates to:
  /// **'手續費（%）'**
  String get settleFee;

  /// No description provided for @settleEnterNumber.
  ///
  /// In zh, this message translates to:
  /// **'請輸入數字'**
  String get settleEnterNumber;

  /// No description provided for @settleShowRates.
  ///
  /// In zh, this message translates to:
  /// **'列出匯率與手續費'**
  String get settleShowRates;

  /// No description provided for @settleShowRatesHelp.
  ///
  /// In zh, this message translates to:
  /// **'關掉就只給合計與應付金額'**
  String get settleShowRatesHelp;

  /// No description provided for @settleShareContent.
  ///
  /// In zh, this message translates to:
  /// **'分享的內容'**
  String get settleShareContent;

  /// No description provided for @settleNoneSelected.
  ///
  /// In zh, this message translates to:
  /// **'還沒有勾選的項目。'**
  String get settleNoneSelected;

  /// No description provided for @settleInvalidNumbers.
  ///
  /// In zh, this message translates to:
  /// **'匯率或手續費不是有效的數字。'**
  String get settleInvalidNumbers;

  /// No description provided for @settleReceivedMark.
  ///
  /// In zh, this message translates to:
  /// **'收到錢了，把勾選的標為已收款'**
  String get settleReceivedMark;

  /// No description provided for @commonCopy.
  ///
  /// In zh, this message translates to:
  /// **'複製'**
  String get commonCopy;

  /// No description provided for @commonCopied.
  ///
  /// In zh, this message translates to:
  /// **'已複製'**
  String get commonCopied;

  /// No description provided for @settleNoActual.
  ///
  /// In zh, this message translates to:
  /// **'沒填實付，不算進金額。點一下補上'**
  String get settleNoActual;

  /// No description provided for @settleReceived.
  ///
  /// In zh, this message translates to:
  /// **'已收款'**
  String get settleReceived;

  /// No description provided for @showModeEmpty.
  ///
  /// In zh, this message translates to:
  /// **'這一天沒有可出示的資料。\n住宿、交通、引用的景點與航班會出現在這裡。'**
  String get showModeEmpty;

  /// No description provided for @showModeFlights.
  ///
  /// In zh, this message translates to:
  /// **'航班'**
  String get showModeFlights;

  /// No description provided for @showModeTapToZoom.
  ///
  /// In zh, this message translates to:
  /// **'點一行可全螢幕放大'**
  String get showModeTapToZoom;

  /// No description provided for @todoNothingToMigrate.
  ///
  /// In zh, this message translates to:
  /// **'沒有可以搬入的核取項目'**
  String get todoNothingToMigrate;

  /// No description provided for @moveInFailed.
  ///
  /// In zh, this message translates to:
  /// **'搬入失敗'**
  String get moveInFailed;

  /// No description provided for @leaveTimePassed.
  ///
  /// In zh, this message translates to:
  /// **'這個出門時間已經過了，沒有加提醒'**
  String get leaveTimePassed;

  /// No description provided for @leaveReminderAdded.
  ///
  /// In zh, this message translates to:
  /// **'已加入出門提醒待辦'**
  String get leaveReminderAdded;

  /// No description provided for @wishChooseFolder.
  ///
  /// In zh, this message translates to:
  /// **'選資料夾'**
  String get wishChooseFolder;

  /// No description provided for @wishOnlyUnscheduled.
  ///
  /// In zh, this message translates to:
  /// **'只看還沒排的'**
  String get wishOnlyUnscheduled;

  /// No description provided for @wishAllScheduled.
  ///
  /// In zh, this message translates to:
  /// **'待選行程都排進日子了。'**
  String get wishAllScheduled;

  /// No description provided for @wishScheduleToDay.
  ///
  /// In zh, this message translates to:
  /// **'排進某天'**
  String get wishScheduleToDay;

  /// No description provided for @expenseNoItem.
  ///
  /// In zh, this message translates to:
  /// **'（未填品項）'**
  String get expenseNoItem;

  /// No description provided for @expenseTotal.
  ///
  /// In zh, this message translates to:
  /// **'合計'**
  String get expenseTotal;

  /// No description provided for @mapDayRoute.
  ///
  /// In zh, this message translates to:
  /// **'整天路線'**
  String get mapDayRoute;

  /// No description provided for @mapWalking.
  ///
  /// In zh, this message translates to:
  /// **'步行'**
  String get mapWalking;

  /// No description provided for @mapDriving.
  ///
  /// In zh, this message translates to:
  /// **'開車'**
  String get mapDriving;

  /// No description provided for @mapOpenDayRoute.
  ///
  /// In zh, this message translates to:
  /// **'用 Google 地圖開整天路線'**
  String get mapOpenDayRoute;

  /// No description provided for @mapNextStopTransit.
  ///
  /// In zh, this message translates to:
  /// **'到下一站（大眾運輸）'**
  String get mapNextStopTransit;

  /// No description provided for @mapHotelTransit.
  ///
  /// In zh, this message translates to:
  /// **'回今晚的飯店（大眾運輸）'**
  String get mapHotelTransit;

  /// No description provided for @placeNoCoords.
  ///
  /// In zh, this message translates to:
  /// **'沒有座標'**
  String get placeNoCoords;

  /// No description provided for @mapPickPoint.
  ///
  /// In zh, this message translates to:
  /// **'選點'**
  String get mapPickPoint;

  /// No description provided for @nearbyHelp.
  ///
  /// In zh, this message translates to:
  /// **'還沒排進任何一天的景點，展開後也標在當天地圖上'**
  String get nearbyHelp;

  /// No description provided for @pickDayNone.
  ///
  /// In zh, this message translates to:
  /// **'還沒有可以加的日子（行程要有日期）'**
  String get pickDayNone;

  /// No description provided for @plansAdopt.
  ///
  /// In zh, this message translates to:
  /// **'採用'**
  String get plansAdopt;

  /// No description provided for @dayOtherInfo.
  ///
  /// In zh, this message translates to:
  /// **'其他資訊'**
  String get dayOtherInfo;

  /// No description provided for @dayStayTonight.
  ///
  /// In zh, this message translates to:
  /// **'今晚住宿'**
  String get dayStayTonight;

  /// No description provided for @dayStayPast.
  ///
  /// In zh, this message translates to:
  /// **'（已過）'**
  String get dayStayPast;

  /// No description provided for @timelineList.
  ///
  /// In zh, this message translates to:
  /// **'清單'**
  String get timelineList;

  /// No description provided for @timelineTimeline.
  ///
  /// In zh, this message translates to:
  /// **'時間軸'**
  String get timelineTimeline;

  /// No description provided for @commonEdit.
  ///
  /// In zh, this message translates to:
  /// **'編輯'**
  String get commonEdit;

  /// No description provided for @moreOperations.
  ///
  /// In zh, this message translates to:
  /// **'更多操作'**
  String get moreOperations;

  /// No description provided for @moveToOtherDay.
  ///
  /// In zh, this message translates to:
  /// **'移到別天'**
  String get moveToOtherDay;

  /// No description provided for @returnToWishlist.
  ///
  /// In zh, this message translates to:
  /// **'退回待選'**
  String get returnToWishlist;

  /// No description provided for @postponeFromHere.
  ///
  /// In zh, this message translates to:
  /// **'從這一項開始順延'**
  String get postponeFromHere;

  /// No description provided for @pickThisDay.
  ///
  /// In zh, this message translates to:
  /// **'就選這天，拿掉其他天的'**
  String get pickThisDay;

  /// No description provided for @navigateTransit.
  ///
  /// In zh, this message translates to:
  /// **'導航（大眾運輸）'**
  String get navigateTransit;

  /// No description provided for @plansBackup.
  ///
  /// In zh, this message translates to:
  /// **'備案'**
  String get plansBackup;

  /// No description provided for @leaveReminder.
  ///
  /// In zh, this message translates to:
  /// **'出門提醒'**
  String get leaveReminder;

  /// No description provided for @commonClose.
  ///
  /// In zh, this message translates to:
  /// **'關閉'**
  String get commonClose;

  /// No description provided for @plansSwitchTo.
  ///
  /// In zh, this message translates to:
  /// **'改用'**
  String get plansSwitchTo;

  /// No description provided for @todoShort.
  ///
  /// In zh, this message translates to:
  /// **'待辦'**
  String get todoShort;

  /// No description provided for @transportToday.
  ///
  /// In zh, this message translates to:
  /// **'今天的交通'**
  String get transportToday;

  /// No description provided for @transportDeparture.
  ///
  /// In zh, this message translates to:
  /// **'出發'**
  String get transportDeparture;

  /// No description provided for @transportArrival.
  ///
  /// In zh, this message translates to:
  /// **'抵達'**
  String get transportArrival;

  /// No description provided for @leadSheetTitle.
  ///
  /// In zh, this message translates to:
  /// **'出門前多久提醒？'**
  String get leadSheetTitle;

  /// No description provided for @expenseAmount.
  ///
  /// In zh, this message translates to:
  /// **'金額'**
  String get expenseAmount;

  /// No description provided for @expenseItemOptional.
  ///
  /// In zh, this message translates to:
  /// **'品項（選填）'**
  String get expenseItemOptional;

  /// No description provided for @calendarPrevMonth.
  ///
  /// In zh, this message translates to:
  /// **'上個月'**
  String get calendarPrevMonth;

  /// No description provided for @calendarToday.
  ///
  /// In zh, this message translates to:
  /// **'回到今天'**
  String get calendarToday;

  /// No description provided for @calendarNextMonth.
  ///
  /// In zh, this message translates to:
  /// **'下個月'**
  String get calendarNextMonth;

  /// No description provided for @calendarTapHint.
  ///
  /// In zh, this message translates to:
  /// **'點選日期查看當天行程'**
  String get calendarTapHint;

  /// No description provided for @calendarNoItinerary.
  ///
  /// In zh, this message translates to:
  /// **'這天沒有行程'**
  String get calendarNoItinerary;

  /// No description provided for @moveDayLeaveDeleted.
  ///
  /// In zh, this message translates to:
  /// **'出門提醒會刪除'**
  String get moveDayLeaveDeleted;

  /// No description provided for @newDayCreateFile.
  ///
  /// In zh, this message translates to:
  /// **'建立新檔案'**
  String get newDayCreateFile;

  /// No description provided for @pickOneRemoveFrom.
  ///
  /// In zh, this message translates to:
  /// **'從其他天拿掉：'**
  String get pickOneRemoveFrom;

  /// No description provided for @pickOneLeaveDeleted.
  ///
  /// In zh, this message translates to:
  /// **'出門提醒會一起刪除'**
  String get pickOneLeaveDeleted;

  /// No description provided for @pickOneNothingToRemove.
  ///
  /// In zh, this message translates to:
  /// **'沒有要拿掉的'**
  String get pickOneNothingToRemove;

  /// No description provided for @placePickerSearch.
  ///
  /// In zh, this message translates to:
  /// **'搜尋景點、區塊或清單'**
  String get placePickerSearch;

  /// No description provided for @placePickerNone.
  ///
  /// In zh, this message translates to:
  /// **'旅途裡還沒有景點可以引用'**
  String get placePickerNone;

  /// No description provided for @placePickerNoMatch.
  ///
  /// In zh, this message translates to:
  /// **'沒有符合的景點'**
  String get placePickerNoMatch;

  /// No description provided for @placePickerListHint.
  ///
  /// In zh, this message translates to:
  /// **'行程經過這份清單的任何景點都會提醒'**
  String get placePickerListHint;

  /// No description provided for @postponePreselect.
  ///
  /// In zh, this message translates to:
  /// **'寫了「時間暫定」的會先勾好，其他請自己勾'**
  String get postponePreselect;

  /// No description provided for @postponeCustom.
  ///
  /// In zh, this message translates to:
  /// **'自訂'**
  String get postponeCustom;

  /// No description provided for @postponeNoneSelected.
  ///
  /// In zh, this message translates to:
  /// **'沒有勾選要順延的'**
  String get postponeNoneSelected;

  /// No description provided for @postponeHasBackup.
  ///
  /// In zh, this message translates to:
  /// **'有備案'**
  String get postponeHasBackup;

  /// No description provided for @shopEditNoPlaceList.
  ///
  /// In zh, this message translates to:
  /// **'旅途裡還沒有景點清單，沒辦法新增景點'**
  String get shopEditNoPlaceList;

  /// No description provided for @shopEditWhichPlaceList.
  ///
  /// In zh, this message translates to:
  /// **'加進哪一份景點清單？'**
  String get shopEditWhichPlaceList;

  /// No description provided for @shopEditWithNotes.
  ///
  /// In zh, this message translates to:
  /// **'，連同底下的說明'**
  String get shopEditWithNotes;

  /// No description provided for @shopEditDeleteTitle.
  ///
  /// In zh, this message translates to:
  /// **'刪除這筆代購？'**
  String get shopEditDeleteTitle;

  /// No description provided for @shopEditTitle.
  ///
  /// In zh, this message translates to:
  /// **'編輯代購'**
  String get shopEditTitle;

  /// No description provided for @shopAddTitle.
  ///
  /// In zh, this message translates to:
  /// **'新增代購'**
  String get shopAddTitle;

  /// No description provided for @shopItemName.
  ///
  /// In zh, this message translates to:
  /// **'品名'**
  String get shopItemName;

  /// No description provided for @shopClientHint.
  ///
  /// In zh, this message translates to:
  /// **'委託人（沒寫就是自己的）'**
  String get shopClientHint;

  /// No description provided for @shopQuantity.
  ///
  /// In zh, this message translates to:
  /// **'數量'**
  String get shopQuantity;

  /// No description provided for @shopBudget.
  ///
  /// In zh, this message translates to:
  /// **'單項預算'**
  String get shopBudget;

  /// No description provided for @shopActual.
  ///
  /// In zh, this message translates to:
  /// **'單項實付'**
  String get shopActual;

  /// No description provided for @shopPlaceMulti.
  ///
  /// In zh, this message translates to:
  /// **'地點（可加多個候選景點）'**
  String get shopPlaceMulti;

  /// No description provided for @shopPickPlace.
  ///
  /// In zh, this message translates to:
  /// **'選景點'**
  String get shopPickPlace;

  /// No description provided for @placeAdd.
  ///
  /// In zh, this message translates to:
  /// **'新增景點'**
  String get placeAdd;

  /// No description provided for @shopPlannedDate.
  ///
  /// In zh, this message translates to:
  /// **'預計購買日'**
  String get shopPlannedDate;

  /// No description provided for @shopDateUndecided.
  ///
  /// In zh, this message translates to:
  /// **'還沒定哪天'**
  String get shopDateUndecided;

  /// No description provided for @shopClearDate.
  ///
  /// In zh, this message translates to:
  /// **'清除日期'**
  String get shopClearDate;

  /// No description provided for @shopUrls.
  ///
  /// In zh, this message translates to:
  /// **'參考網址（一行一個）'**
  String get shopUrls;

  /// No description provided for @shopNote.
  ///
  /// In zh, this message translates to:
  /// **'備註'**
  String get shopNote;

  /// No description provided for @shopImages.
  ///
  /// In zh, this message translates to:
  /// **'圖片'**
  String get shopImages;

  /// No description provided for @shopImageGallery.
  ///
  /// In zh, this message translates to:
  /// **'從相簿選'**
  String get shopImageGallery;

  /// No description provided for @shopImageCamera.
  ///
  /// In zh, this message translates to:
  /// **'拍照'**
  String get shopImageCamera;

  /// No description provided for @shopImageRemove.
  ///
  /// In zh, this message translates to:
  /// **'移除圖片'**
  String get shopImageRemove;

  /// No description provided for @shopImageFailed.
  ///
  /// In zh, this message translates to:
  /// **'{count} 張圖片讀不出來，沒有加入'**
  String shopImageFailed(int count);

  /// No description provided for @shopImagePickFailed.
  ///
  /// In zh, this message translates to:
  /// **'無法開啟相簿或相機'**
  String get shopImagePickFailed;

  /// No description provided for @shopImageSaveFailed.
  ///
  /// In zh, this message translates to:
  /// **'圖片沒有存成功，代購項目沒有變更'**
  String get shopImageSaveFailed;

  /// No description provided for @commonSelectAll.
  ///
  /// In zh, this message translates to:
  /// **'全選'**
  String get commonSelectAll;

  /// No description provided for @commonNoContent.
  ///
  /// In zh, this message translates to:
  /// **'（沒有內容）'**
  String get commonNoContent;

  /// No description provided for @shopMigrateOldStyle.
  ///
  /// In zh, this message translates to:
  /// **'舊寫法（沒有核取方塊）'**
  String get shopMigrateOldStyle;

  /// No description provided for @timeStart.
  ///
  /// In zh, this message translates to:
  /// **'開始'**
  String get timeStart;

  /// No description provided for @timeEnd.
  ///
  /// In zh, this message translates to:
  /// **'結束'**
  String get timeEnd;

  /// No description provided for @timeNotSet.
  ///
  /// In zh, this message translates to:
  /// **'未設定'**
  String get timeNotSet;

  /// No description provided for @timeClearEnd.
  ///
  /// In zh, this message translates to:
  /// **'清除結束時間'**
  String get timeClearEnd;

  /// No description provided for @timeEndNextDay.
  ///
  /// In zh, this message translates to:
  /// **'結束比開始早，會視為隔天結束'**
  String get timeEndNextDay;

  /// No description provided for @commonDone.
  ///
  /// In zh, this message translates to:
  /// **'完成'**
  String get commonDone;

  /// No description provided for @todoPhoneZone.
  ///
  /// In zh, this message translates to:
  /// **'手機時區'**
  String get todoPhoneZone;

  /// No description provided for @todoAddPhoneAlarm.
  ///
  /// In zh, this message translates to:
  /// **'加到手機鬧鐘'**
  String get todoAddPhoneAlarm;

  /// No description provided for @alarmWithin24h.
  ///
  /// In zh, this message translates to:
  /// **'鬧鐘只能設 24 小時內的時間'**
  String get alarmWithin24h;

  /// No description provided for @todoReminderNone.
  ///
  /// In zh, this message translates to:
  /// **'提醒：沒有'**
  String get todoReminderNone;

  /// No description provided for @todoClearReminder.
  ///
  /// In zh, this message translates to:
  /// **'清除提醒'**
  String get todoClearReminder;

  /// No description provided for @todoContent.
  ///
  /// In zh, this message translates to:
  /// **'待辦內容'**
  String get todoContent;

  /// No description provided for @todoStartDate.
  ///
  /// In zh, this message translates to:
  /// **'開始日'**
  String get todoStartDate;

  /// No description provided for @todoDueDate.
  ///
  /// In zh, this message translates to:
  /// **'截止日'**
  String get todoDueDate;

  /// No description provided for @todoStartAfterDue.
  ///
  /// In zh, this message translates to:
  /// **'開始日晚於截止日'**
  String get todoStartAfterDue;

  /// No description provided for @todoMigrateDueNone.
  ///
  /// In zh, this message translates to:
  /// **'替沒有日期的加上截止日：不加'**
  String get todoMigrateDueNone;

  /// No description provided for @todoMigrateNoDue.
  ///
  /// In zh, this message translates to:
  /// **'不加截止日'**
  String get todoMigrateNoDue;

  /// No description provided for @expenseByCategory.
  ///
  /// In zh, this message translates to:
  /// **'依分類'**
  String get expenseByCategory;

  /// No description provided for @wishFolderTitle.
  ///
  /// In zh, this message translates to:
  /// **'選待選行程的資料夾'**
  String get wishFolderTitle;

  /// No description provided for @wishFolderHelp.
  ///
  /// In zh, this message translates to:
  /// **'一個檔案就是一個待選行程'**
  String get wishFolderHelp;

  /// No description provided for @wishFolderNone.
  ///
  /// In zh, this message translates to:
  /// **'旅途裡沒有資料夾'**
  String get wishFolderNone;

  /// No description provided for @wishChangeFolder.
  ///
  /// In zh, this message translates to:
  /// **'換資料夾'**
  String get wishChangeFolder;

  /// No description provided for @wishReturnLeaveDeleted.
  ///
  /// In zh, this message translates to:
  /// **'會一併刪除出門提醒'**
  String get wishReturnLeaveDeleted;

  /// No description provided for @wishScheduleHelp.
  ///
  /// In zh, this message translates to:
  /// **'原本的檔案不會改，那天只多一行連回它的連結'**
  String get wishScheduleHelp;

  /// No description provided for @wishPickDay.
  ///
  /// In zh, this message translates to:
  /// **'選一天'**
  String get wishPickDay;

  /// No description provided for @wishWhichPlaces.
  ///
  /// In zh, this message translates to:
  /// **'要帶哪些點（有景點連結的，當天地圖與代購提醒才抓得到）'**
  String get wishWhichPlaces;

  /// No description provided for @wishScheduleThisDay.
  ///
  /// In zh, this message translates to:
  /// **'排進這一天'**
  String get wishScheduleThisDay;

  /// No description provided for @placeBadCoords.
  ///
  /// In zh, this message translates to:
  /// **'認不出座標'**
  String get placeBadCoords;

  /// No description provided for @placeDuplicate.
  ///
  /// In zh, this message translates to:
  /// **'清單裡已經有這個地點'**
  String get placeDuplicate;

  /// No description provided for @placeAddAnyway.
  ///
  /// In zh, this message translates to:
  /// **'仍要新增'**
  String get placeAddAnyway;

  /// No description provided for @placeSaveAgain.
  ///
  /// In zh, this message translates to:
  /// **'檔案剛被修改，請再按一次儲存'**
  String get placeSaveAgain;

  /// No description provided for @placeCoordsOrUrl.
  ///
  /// In zh, this message translates to:
  /// **'座標或含座標的網址'**
  String get placeCoordsOrUrl;

  /// No description provided for @placeEdit.
  ///
  /// In zh, this message translates to:
  /// **'編輯景點'**
  String get placeEdit;

  /// No description provided for @placeSection.
  ///
  /// In zh, this message translates to:
  /// **'區塊'**
  String get placeSection;

  /// No description provided for @placeNameRequired.
  ///
  /// In zh, this message translates to:
  /// **'名稱（必填）'**
  String get placeNameRequired;

  /// No description provided for @placeNoUrl.
  ///
  /// In zh, this message translates to:
  /// **'沒有提供網址'**
  String get placeNoUrl;

  /// No description provided for @placeNoName.
  ///
  /// In zh, this message translates to:
  /// **'無名稱'**
  String get placeNoName;

  /// No description provided for @placeOpenUrl.
  ///
  /// In zh, this message translates to:
  /// **'開啟網址'**
  String get placeOpenUrl;

  /// No description provided for @blockEmpty.
  ///
  /// In zh, this message translates to:
  /// **'此區塊沒有內容。'**
  String get blockEmpty;

  /// No description provided for @cantRead.
  ///
  /// In zh, this message translates to:
  /// **'無法讀取'**
  String get cantRead;

  /// No description provided for @aiApplyClipboardEmpty.
  ///
  /// In zh, this message translates to:
  /// **'剪貼簿是空的。先在 AI 的對話裡複製回覆，再回來貼上。'**
  String get aiApplyClipboardEmpty;

  /// No description provided for @aiApplyAllRemoved.
  ///
  /// In zh, this message translates to:
  /// **'都移除了，沒有要套用的。'**
  String get aiApplyAllRemoved;

  /// No description provided for @aiApplyWriting.
  ///
  /// In zh, this message translates to:
  /// **'寫入中…'**
  String get aiApplyWriting;

  /// No description provided for @aiApplyNoneSelected.
  ///
  /// In zh, this message translates to:
  /// **'沒有勾選要套用的'**
  String get aiApplyNoneSelected;

  /// No description provided for @aiApplyTitle.
  ///
  /// In zh, this message translates to:
  /// **'套用 AI 的修改'**
  String get aiApplyTitle;

  /// No description provided for @aiApplyRemoveFromList.
  ///
  /// In zh, this message translates to:
  /// **'從清單移除（不會刪筆記）'**
  String get aiApplyRemoveFromList;

  /// No description provided for @aiApplyNoChange.
  ///
  /// In zh, this message translates to:
  /// **'沒有變動'**
  String get aiApplyNoChange;

  /// No description provided for @aiApplyPutIn.
  ///
  /// In zh, this message translates to:
  /// **'放進'**
  String get aiApplyPutIn;

  /// No description provided for @aiApplyCategory.
  ///
  /// In zh, this message translates to:
  /// **'類別'**
  String get aiApplyCategory;

  /// No description provided for @aiApplyCreateNote.
  ///
  /// In zh, this message translates to:
  /// **'建立新筆記'**
  String get aiApplyCreateNote;

  /// No description provided for @aiApplyNewFileName.
  ///
  /// In zh, this message translates to:
  /// **'新筆記的檔名'**
  String get aiApplyNewFileName;

  /// No description provided for @aiApplyUndoAll.
  ///
  /// In zh, this message translates to:
  /// **'全部復原'**
  String get aiApplyUndoAll;

  /// No description provided for @aiApplyUndo.
  ///
  /// In zh, this message translates to:
  /// **'復原'**
  String get aiApplyUndo;

  /// No description provided for @aiApplyChangedRecheck.
  ///
  /// In zh, this message translates to:
  /// **'筆記剛被修改，什麼都還沒寫入。下面是最新的差異，請重新看一次。'**
  String get aiApplyChangedRecheck;

  /// No description provided for @aiProvideLoading.
  ///
  /// In zh, this message translates to:
  /// **'讀取中…'**
  String get aiProvideLoading;

  /// No description provided for @aiProvideStayFlightTransport.
  ///
  /// In zh, this message translates to:
  /// **'附上當天的住宿、航班與交通'**
  String get aiProvideStayFlightTransport;

  /// No description provided for @aiProvidePlaceDetails.
  ///
  /// In zh, this message translates to:
  /// **'附上引用景點的地址與備註'**
  String get aiProvidePlaceDetails;

  /// No description provided for @aiProvideHideCodesNote.
  ///
  /// In zh, this message translates to:
  /// **'只會隱藏有寫欄位名稱的代碼，寫在其他文字裡的不會，送出前請看一下。送出後由對方的 app 處理。'**
  String get aiProvideHideCodesNote;

  /// No description provided for @aiProvideLongUseFile.
  ///
  /// In zh, this message translates to:
  /// **'內容較長，建議用「分享檔案」或「下載檔案」'**
  String get aiProvideLongUseFile;

  /// No description provided for @aiProvideCopiedPaste.
  ///
  /// In zh, this message translates to:
  /// **'已複製，回到 AI 貼上'**
  String get aiProvideCopiedPaste;

  /// No description provided for @aiProvideShareFile.
  ///
  /// In zh, this message translates to:
  /// **'分享檔案'**
  String get aiProvideShareFile;

  /// No description provided for @commonSelectNone.
  ///
  /// In zh, this message translates to:
  /// **'全不選'**
  String get commonSelectNone;

  /// No description provided for @exportOnlyThisTrip.
  ///
  /// In zh, this message translates to:
  /// **'只這份行程'**
  String get exportOnlyThisTrip;

  /// No description provided for @exportRestoreDefaults.
  ///
  /// In zh, this message translates to:
  /// **'還原預設'**
  String get exportRestoreDefaults;

  /// No description provided for @exportTime.
  ///
  /// In zh, this message translates to:
  /// **'時間'**
  String get exportTime;

  /// No description provided for @exportBackupFlights.
  ///
  /// In zh, this message translates to:
  /// **'備案班次'**
  String get exportBackupFlights;

  /// No description provided for @exportOtherBlocks.
  ///
  /// In zh, this message translates to:
  /// **'其他區塊'**
  String get exportOtherBlocks;

  /// No description provided for @exportOtherBlocksHelp.
  ///
  /// In zh, this message translates to:
  /// **'航班、交通、住宿、備註中寫到這一天的部分'**
  String get exportOtherBlocksHelp;

  /// No description provided for @exportConfirmCodes.
  ///
  /// In zh, this message translates to:
  /// **'訂房代碼等確認碼'**
  String get exportConfirmCodes;

  /// No description provided for @exportExpenses.
  ///
  /// In zh, this message translates to:
  /// **'花費'**
  String get exportExpenses;

  /// No description provided for @exportAllItemsAtEnd.
  ///
  /// In zh, this message translates to:
  /// **'全部項目放在最後'**
  String get exportAllItemsAtEnd;

  /// No description provided for @exportItemsPlannedToday.
  ///
  /// In zh, this message translates to:
  /// **'預計這天買的項目'**
  String get exportItemsPlannedToday;

  /// No description provided for @exportShoppingAmounts.
  ///
  /// In zh, this message translates to:
  /// **'代購金額（預算、實付）'**
  String get exportShoppingAmounts;

  /// No description provided for @exportPlaceAddress.
  ///
  /// In zh, this message translates to:
  /// **'景點附地址與地圖連結'**
  String get exportPlaceAddress;

  /// No description provided for @exportAllPlans.
  ///
  /// In zh, this message translates to:
  /// **'列出全部方案'**
  String get exportAllPlans;

  /// No description provided for @exportAllPlansHelp.
  ///
  /// In zh, this message translates to:
  /// **'關閉時，已採用方案以外的方案不輸出'**
  String get exportAllPlansHelp;

  /// No description provided for @exportPickOneDay.
  ///
  /// In zh, this message translates to:
  /// **'請至少選一天。'**
  String get exportPickOneDay;

  /// No description provided for @schemaEditorChanged.
  ///
  /// In zh, this message translates to:
  /// **'schema.yml 剛被其他程式改過，請回上一頁重新進入再試'**
  String get schemaEditorChanged;

  /// No description provided for @schemaEditSectionTitle.
  ///
  /// In zh, this message translates to:
  /// **'區塊標題'**
  String get schemaEditSectionTitle;

  /// No description provided for @schemaEditTitleBlank.
  ///
  /// In zh, this message translates to:
  /// **'標題不可以空白'**
  String get schemaEditTitleBlank;

  /// No description provided for @schemaEditSectionDup.
  ///
  /// In zh, this message translates to:
  /// **'已經有同名的區塊'**
  String get schemaEditSectionDup;

  /// No description provided for @schemaEditRenameSectionHelp.
  ///
  /// In zh, this message translates to:
  /// **'改名後，既有筆記裡的標題可以一起改。'**
  String get schemaEditRenameSectionHelp;

  /// No description provided for @schemaEditFieldLabel.
  ///
  /// In zh, this message translates to:
  /// **'欄位標籤'**
  String get schemaEditFieldLabel;

  /// No description provided for @schemaEditFieldDup.
  ///
  /// In zh, this message translates to:
  /// **'已經有同名的欄位'**
  String get schemaEditFieldDup;

  /// No description provided for @schemaEditRenameFieldHelp.
  ///
  /// In zh, this message translates to:
  /// **'只改標籤；改名後，既有筆記裡的欄位行可以一起改。'**
  String get schemaEditRenameFieldHelp;

  /// No description provided for @schemaEditorNone.
  ///
  /// In zh, this message translates to:
  /// **'目前沒有可以編輯的 schema.yml。請先在設定頁建立，或修正檔案內容。'**
  String get schemaEditorNone;

  /// No description provided for @schemaEditDayItems.
  ///
  /// In zh, this message translates to:
  /// **'單日項目'**
  String get schemaEditDayItems;

  /// No description provided for @schemaEditTimeSeparator.
  ///
  /// In zh, this message translates to:
  /// **'行首時間的分隔符號'**
  String get schemaEditTimeSeparator;

  /// No description provided for @schemaEditTidyTitle.
  ///
  /// In zh, this message translates to:
  /// **'整理既有行程的時間寫法'**
  String get schemaEditTidyTitle;

  /// No description provided for @schemaEditRate.
  ///
  /// In zh, this message translates to:
  /// **'花費的匯率'**
  String get schemaEditRate;

  /// No description provided for @schemaEditNoRate.
  ///
  /// In zh, this message translates to:
  /// **'沒有設定匯率，不換算'**
  String get schemaEditNoRate;

  /// No description provided for @schemaEditNewNoteLocation.
  ///
  /// In zh, this message translates to:
  /// **'新筆記的位置'**
  String get schemaEditNewNoteLocation;

  /// No description provided for @schemaEditNoLocation.
  ///
  /// In zh, this message translates to:
  /// **'沒有設定，依現有的筆記判斷'**
  String get schemaEditNoLocation;

  /// No description provided for @schemaEditTopLevel.
  ///
  /// In zh, this message translates to:
  /// **'最上層'**
  String get schemaEditTopLevel;

  /// No description provided for @schemaEditItinerarySections.
  ///
  /// In zh, this message translates to:
  /// **'行程筆記的區塊'**
  String get schemaEditItinerarySections;

  /// No description provided for @schemaEditPlaceSections.
  ///
  /// In zh, this message translates to:
  /// **'景點清單的區塊'**
  String get schemaEditPlaceSections;

  /// No description provided for @schemaEditPlaceFields.
  ///
  /// In zh, this message translates to:
  /// **'景點項目的欄位'**
  String get schemaEditPlaceFields;

  /// No description provided for @schemaEditorIntro.
  ///
  /// In zh, this message translates to:
  /// **'區塊標題與欄位標籤可以改名（點一下）；其他設定目前只能查看，之後會陸續開放編輯。'**
  String get schemaEditorIntro;

  /// No description provided for @schemaTypeItemList.
  ///
  /// In zh, this message translates to:
  /// **'項目清單'**
  String get schemaTypeItemList;

  /// No description provided for @schemaTypeFreeText.
  ///
  /// In zh, this message translates to:
  /// **'自由文字'**
  String get schemaTypeFreeText;

  /// No description provided for @schemaEditFolder.
  ///
  /// In zh, this message translates to:
  /// **'資料夾'**
  String get schemaEditFolder;

  /// No description provided for @schemaEditFolderCreated.
  ///
  /// In zh, this message translates to:
  /// **'還不存在的，第一次新增時會建立'**
  String get schemaEditFolderCreated;

  /// No description provided for @schemaEditFolderBlank.
  ///
  /// In zh, this message translates to:
  /// **'空白是最上層；還不存在的，第一次新增時會建立'**
  String get schemaEditFolderBlank;

  /// No description provided for @schemaEditAffectsNew.
  ///
  /// In zh, this message translates to:
  /// **'只影響之後新增的，現有的筆記不會搬動。'**
  String get schemaEditAffectsNew;

  /// No description provided for @schemaEditUpdateFromNet.
  ///
  /// In zh, this message translates to:
  /// **'從網路更新'**
  String get schemaEditUpdateFromNet;

  /// No description provided for @schemaEditCurrencyCode.
  ///
  /// In zh, this message translates to:
  /// **'幣別代碼'**
  String get schemaEditCurrencyCode;

  /// No description provided for @schemaEditConvertTo.
  ///
  /// In zh, this message translates to:
  /// **'換算成'**
  String get schemaEditConvertTo;

  /// No description provided for @schemaEditUpdateRate.
  ///
  /// In zh, this message translates to:
  /// **'更新匯率'**
  String get schemaEditUpdateRate;

  /// No description provided for @schemaEditCustomKeepSpaces.
  ///
  /// In zh, this message translates to:
  /// **'自訂（前後空白會保留）'**
  String get schemaEditCustomKeepSpaces;

  /// No description provided for @schemaEditAffectsNewTimes.
  ///
  /// In zh, this message translates to:
  /// **'只影響之後新寫入的時間；已有的時間不會被改動。'**
  String get schemaEditAffectsNewTimes;

  /// No description provided for @migrateCheckFailed.
  ///
  /// In zh, this message translates to:
  /// **'schema 已更新，但無法檢查既有筆記'**
  String get migrateCheckFailed;

  /// No description provided for @migrateFailed.
  ///
  /// In zh, this message translates to:
  /// **'遷移失敗'**
  String get migrateFailed;

  /// No description provided for @migrateTitle.
  ///
  /// In zh, this message translates to:
  /// **'讓既有筆記跟上新的 schema？'**
  String get migrateTitle;

  /// No description provided for @migrateAffects.
  ///
  /// In zh, this message translates to:
  /// **'schema 的改動會影響既有筆記'**
  String get migrateAffects;

  /// No description provided for @migrateBody.
  ///
  /// In zh, this message translates to:
  /// **'筆記裡還是舊的寫法，不改的話 App 會認不得。要一起改成：'**
  String get migrateBody;

  /// No description provided for @migrateOnlyLabels.
  ///
  /// In zh, this message translates to:
  /// **'只改標題或標籤那幾個字；改之前會先備份原檔。'**
  String get migrateOnlyLabels;

  /// No description provided for @migrateManual.
  ///
  /// In zh, this message translates to:
  /// **'需要自己處理：'**
  String get migrateManual;

  /// No description provided for @commonLater.
  ///
  /// In zh, this message translates to:
  /// **'稍後'**
  String get commonLater;

  /// No description provided for @commonGotIt.
  ///
  /// In zh, this message translates to:
  /// **'知道了'**
  String get commonGotIt;

  /// No description provided for @migrateAction.
  ///
  /// In zh, this message translates to:
  /// **'遷移'**
  String get migrateAction;

  /// No description provided for @timeTidyFailed.
  ///
  /// In zh, this message translates to:
  /// **'整理失敗'**
  String get timeTidyFailed;

  /// No description provided for @timeTidyAskTitle.
  ///
  /// In zh, this message translates to:
  /// **'整理既有行程的時間？'**
  String get timeTidyAskTitle;

  /// No description provided for @timeTidyPreview.
  ///
  /// In zh, this message translates to:
  /// **'預覽並整理'**
  String get timeTidyPreview;

  /// No description provided for @homeExpenseToday.
  ///
  /// In zh, this message translates to:
  /// **'今天 {amount}'**
  String homeExpenseToday(String amount);

  /// No description provided for @homeExpenseTrip.
  ///
  /// In zh, this message translates to:
  /// **'旅途合計 {amount}'**
  String homeExpenseTrip(String amount);

  /// No description provided for @homeShoppingAllBought.
  ///
  /// In zh, this message translates to:
  /// **'全部買好了（{count} 項）'**
  String homeShoppingAllBought(int count);

  /// No description provided for @homeShoppingLeft.
  ///
  /// In zh, this message translates to:
  /// **'還剩 {left} 項沒買，已買 {bought}／{total}'**
  String homeShoppingLeft(int left, int bought, int total);

  /// No description provided for @todoDoneCount.
  ///
  /// In zh, this message translates to:
  /// **'已完成（{count}）'**
  String todoDoneCount(int count);

  /// No description provided for @homeTodoShowRecent.
  ///
  /// In zh, this message translates to:
  /// **'只顯示最近 {count} 筆'**
  String homeTodoShowRecent(int count);

  /// No description provided for @homeTodoMoreShowAll.
  ///
  /// In zh, this message translates to:
  /// **'還有 {count} 筆，顯示全部'**
  String homeTodoMoreShowAll(int count);

  /// No description provided for @dayTimelineZoom.
  ///
  /// In zh, this message translates to:
  /// **'時間軸：{level}'**
  String dayTimelineZoom(String level);

  /// No description provided for @editOverlapCount.
  ///
  /// In zh, this message translates to:
  /// **'有 {count} 組時間重疊'**
  String editOverlapCount(int count);

  /// No description provided for @cantReadWithError.
  ///
  /// In zh, this message translates to:
  /// **'無法讀取：{error}'**
  String cantReadWithError(Object error);

  /// No description provided for @editDeleteWithChildren.
  ///
  /// In zh, this message translates to:
  /// **'刪除這個項目與它的 {count} 個子項目？'**
  String editDeleteWithChildren(int count);

  /// No description provided for @shoppingBoughtOf.
  ///
  /// In zh, this message translates to:
  /// **'已買 {bought}／{total}'**
  String shoppingBoughtOf(int bought, int total);

  /// No description provided for @todoMoveInCount.
  ///
  /// In zh, this message translates to:
  /// **'從其他區塊搬入（{count}）'**
  String todoMoveInCount(int count);

  /// No description provided for @todoEnabledBackup.
  ///
  /// In zh, this message translates to:
  /// **'已啟用待辦事項，原檔備份在 {backup}'**
  String todoEnabledBackup(String backup);

  /// No description provided for @dayDeleted.
  ///
  /// In zh, this message translates to:
  /// **'已刪除「{title}」'**
  String dayDeleted(String title);

  /// No description provided for @dayDeleteQuestion.
  ///
  /// In zh, this message translates to:
  /// **'刪除「{title}」？'**
  String dayDeleteQuestion(String title);

  /// No description provided for @dayDeleteLines.
  ///
  /// In zh, this message translates to:
  /// **'會一併刪除底下 {count} 行內容，無法復原。'**
  String dayDeleteLines(int count);

  /// No description provided for @itineraryDayCount.
  ///
  /// In zh, this message translates to:
  /// **'共 {count} 天行程'**
  String itineraryDayCount(int count);

  /// No description provided for @dayAlreadyExists.
  ///
  /// In zh, this message translates to:
  /// **'已經有 {date} 了'**
  String dayAlreadyExists(String date);

  /// No description provided for @wishSaveFailed.
  ///
  /// In zh, this message translates to:
  /// **'沒有存成：{error}'**
  String wishSaveFailed(Object error);

  /// No description provided for @shoppingMoved.
  ///
  /// In zh, this message translates to:
  /// **'已搬 {count} 項到 {target}，原檔備份在 {backup}'**
  String shoppingMoved(int count, String target, String backup);

  /// No description provided for @todoMoved.
  ///
  /// In zh, this message translates to:
  /// **'已搬入 {count} 項待辦，原檔備份在 {backup}'**
  String todoMoved(int count, String backup);

  /// No description provided for @postponed.
  ///
  /// In zh, this message translates to:
  /// **'已把 {count} 項延後 {minutes} 分鐘{suffix}'**
  String postponed(int count, int minutes, String suffix);

  /// No description provided for @movedTo.
  ///
  /// In zh, this message translates to:
  /// **'已移到 {to}{suffix}'**
  String movedTo(String to, String suffix);

  /// No description provided for @movedCopyKept.
  ///
  /// In zh, this message translates to:
  /// **'已加進 {to}，但 {from} 的那一份沒拿掉，現在兩天都有'**
  String movedCopyKept(String to, String from);

  /// No description provided for @wishCopyKept.
  ///
  /// In zh, this message translates to:
  /// **'已加進 {to}，但 {from} 的那一份沒拿掉，現在兩邊都有'**
  String wishCopyKept(String to, String from);

  /// No description provided for @pickOneRemoved.
  ///
  /// In zh, this message translates to:
  /// **'已從 {days} 拿掉{suffix}'**
  String pickOneRemoved(String days, String suffix);

  /// No description provided for @pickOneNoMatch.
  ///
  /// In zh, this message translates to:
  /// **'別天沒有同樣寫了「{mark}」的這一項'**
  String pickOneNoMatch(String mark);

  /// No description provided for @shoppingBudgetAmount.
  ///
  /// In zh, this message translates to:
  /// **'預算 {amount}'**
  String shoppingBudgetAmount(String amount);

  /// No description provided for @shoppingReceivableAmount.
  ///
  /// In zh, this message translates to:
  /// **'應收 {amount}'**
  String shoppingReceivableAmount(String amount);

  /// No description provided for @shoppingCollectedAmount.
  ///
  /// In zh, this message translates to:
  /// **'已收 {amount}'**
  String shoppingCollectedAmount(String amount);

  /// No description provided for @shoppingPaidAmount.
  ///
  /// In zh, this message translates to:
  /// **'實付 {amount}'**
  String shoppingPaidAmount(String amount);

  /// No description provided for @shoppingOpenPlace.
  ///
  /// In zh, this message translates to:
  /// **'開啟景點：{name}'**
  String shoppingOpenPlace(String name);

  /// No description provided for @settleTitle.
  ///
  /// In zh, this message translates to:
  /// **'和{client}結算'**
  String settleTitle(String client);

  /// No description provided for @settleNotBought.
  ///
  /// In zh, this message translates to:
  /// **'還有 {count} 項沒買，不列入。'**
  String settleNotBought(int count);

  /// No description provided for @settleShareTitle.
  ///
  /// In zh, this message translates to:
  /// **'{client}的代購'**
  String settleShareTitle(String client);

  /// No description provided for @settleMarkBody.
  ///
  /// In zh, this message translates to:
  /// **'勾選的 {count} 項會在筆記裡寫上「已收款：是」。'**
  String settleMarkBody(int count);

  /// No description provided for @wishChangeFailed.
  ///
  /// In zh, this message translates to:
  /// **'沒有換成：{error}'**
  String wishChangeFailed(Object error);

  /// No description provided for @wishAdded.
  ///
  /// In zh, this message translates to:
  /// **'已新增 {path}'**
  String wishAdded(String path);

  /// No description provided for @wishScheduled.
  ///
  /// In zh, this message translates to:
  /// **'已把「{title}」排進 {date}'**
  String wishScheduled(String title, String date);

  /// No description provided for @wishPointCount.
  ///
  /// In zh, this message translates to:
  /// **'{count} 個點'**
  String wishPointCount(int count);

  /// No description provided for @wishScheduledOn.
  ///
  /// In zh, this message translates to:
  /// **'已排 {dates}'**
  String wishScheduledOn(String dates);

  /// No description provided for @placeAdded.
  ///
  /// In zh, this message translates to:
  /// **'已新增「{name}」'**
  String placeAdded(String name);

  /// No description provided for @cantSave.
  ///
  /// In zh, this message translates to:
  /// **'無法儲存：{error}'**
  String cantSave(Object error);

  /// No description provided for @placeOpenUrlFailed.
  ///
  /// In zh, this message translates to:
  /// **'無法開啟網址: {url}'**
  String placeOpenUrlFailed(String url);

  /// No description provided for @placeDeleteQuestion.
  ///
  /// In zh, this message translates to:
  /// **'刪除「{name}」？'**
  String placeDeleteQuestion(String name);

  /// No description provided for @placesNoCoordsCount.
  ///
  /// In zh, this message translates to:
  /// **'沒座標 ({count})'**
  String placesNoCoordsCount(int count);

  /// No description provided for @placesTotalCount.
  ///
  /// In zh, this message translates to:
  /// **'共 {count} 個景點'**
  String placesTotalCount(int count);

  /// No description provided for @coordsSaved.
  ///
  /// In zh, this message translates to:
  /// **'已把座標寫進「{name}」'**
  String coordsSaved(String name);

  /// No description provided for @coordsSaveFailed.
  ///
  /// In zh, this message translates to:
  /// **'無法寫入座標：{error}'**
  String coordsSaveFailed(Object error);

  /// No description provided for @shareFailed.
  ///
  /// In zh, this message translates to:
  /// **'分享失敗：{error}'**
  String shareFailed(Object error);

  /// No description provided for @folderReadFailed.
  ///
  /// In zh, this message translates to:
  /// **'無法讀取資料夾：{error}'**
  String folderReadFailed(Object error);

  /// No description provided for @aiProvideCharCount.
  ///
  /// In zh, this message translates to:
  /// **'{count} 字'**
  String aiProvideCharCount(int count);

  /// No description provided for @aiProvideHideCodes.
  ///
  /// In zh, this message translates to:
  /// **'隱藏訂房代碼（{count} 處）'**
  String aiProvideHideCodes(int count);

  /// No description provided for @aiProvideHideClients.
  ///
  /// In zh, this message translates to:
  /// **'隱藏委託人（{count} 處）'**
  String aiProvideHideClients(int count);

  /// No description provided for @aiApplyWarned.
  ///
  /// In zh, this message translates to:
  /// **'勾選的有 {count} 段有警告，套用前請先看過'**
  String aiApplyWarned(int count);

  /// No description provided for @aiApplyCount.
  ///
  /// In zh, this message translates to:
  /// **'套用 {count} 段'**
  String aiApplyCount(int count);

  /// No description provided for @aiApplied.
  ///
  /// In zh, this message translates to:
  /// **'已套用 {count} 段'**
  String aiApplied(int count);

  /// No description provided for @aiRemovedCount.
  ///
  /// In zh, this message translates to:
  /// **'已移除 {count} 段'**
  String aiRemovedCount(int count);

  /// No description provided for @aiRemovedTitle.
  ///
  /// In zh, this message translates to:
  /// **'已從清單移除「{title}」'**
  String aiRemovedTitle(String title);

  /// No description provided for @aiUnchangedLines.
  ///
  /// In zh, this message translates to:
  /// **'…{count} 行沒有變動'**
  String aiUnchangedLines(int count);

  /// No description provided for @aiNotWritten.
  ///
  /// In zh, this message translates to:
  /// **'沒有寫入：{error}'**
  String aiNotWritten(Object error);

  /// No description provided for @exportPickDates.
  ///
  /// In zh, this message translates to:
  /// **'選擇日期（{picked} / {total} 天）'**
  String exportPickDates(int picked, int total);

  /// No description provided for @exportPdfFailed.
  ///
  /// In zh, this message translates to:
  /// **'產生 PDF 失敗：{error}'**
  String exportPdfFailed(Object error);

  /// No description provided for @schemaUpdatedBackup.
  ///
  /// In zh, this message translates to:
  /// **'已更新 schema.yml，原檔備份在 {backup}'**
  String schemaUpdatedBackup(String backup);

  /// No description provided for @schemaWriteFailed.
  ///
  /// In zh, this message translates to:
  /// **'無法寫入 schema.yml：{error}'**
  String schemaWriteFailed(Object error);

  /// No description provided for @schemaRateLabel.
  ///
  /// In zh, this message translates to:
  /// **'1 {from} = 幾 {to}'**
  String schemaRateLabel(String from, String to);

  /// No description provided for @migrateWillChange.
  ///
  /// In zh, this message translates to:
  /// **'會修改 {count} 份筆記：'**
  String migrateWillChange(int count);

  /// No description provided for @timeTidyNothing.
  ///
  /// In zh, this message translates to:
  /// **'沒有需要整理的時間：都已是 {standard}'**
  String timeTidyNothing(String standard);

  /// No description provided for @timeTidyAskBody.
  ///
  /// In zh, this message translates to:
  /// **'既有行程有 {count} 行時間的寫法和標準格式不同。要現在預覽並整理嗎？（可以略過，之後從編輯器也能整理）'**
  String timeTidyAskBody(int count);

  /// No description provided for @expenseAddKeyword.
  ///
  /// In zh, this message translates to:
  /// **'記一筆{keyword}'**
  String expenseAddKeyword(String keyword);

  /// No description provided for @expenseTodayKeyword.
  ///
  /// In zh, this message translates to:
  /// **'今日{keyword}'**
  String expenseTodayKeyword(String keyword);

  /// No description provided for @tripExpenseTotal.
  ///
  /// In zh, this message translates to:
  /// **'旅途{keyword}合計'**
  String tripExpenseTotal(String keyword);

  /// No description provided for @mapMissingCount.
  ///
  /// In zh, this message translates to:
  /// **'{count} 個景點沒有座標'**
  String mapMissingCount(int count);

  /// No description provided for @mapDayMap.
  ///
  /// In zh, this message translates to:
  /// **'當天地圖（{count} 個景點）'**
  String mapDayMap(int count);

  /// No description provided for @mapStopsRange.
  ///
  /// In zh, this message translates to:
  /// **'第 {from}–{to} 站'**
  String mapStopsRange(int from, int to);

  /// No description provided for @mapTransitLegs.
  ///
  /// In zh, this message translates to:
  /// **'一段一段看大眾運輸（{count} 段）'**
  String mapTransitLegs(int count);

  /// No description provided for @nearbyTitle.
  ///
  /// In zh, this message translates to:
  /// **'這附近還有（{count}）'**
  String nearbyTitle(int count);

  /// No description provided for @nearbyFrom.
  ///
  /// In zh, this message translates to:
  /// **'離{name}{distance}'**
  String nearbyFrom(String name, String distance);

  /// No description provided for @plansItemCount.
  ///
  /// In zh, this message translates to:
  /// **'{count} 項'**
  String plansItemCount(int count);

  /// No description provided for @dayShoppingPassBy.
  ///
  /// In zh, this message translates to:
  /// **'這天會經過、有要買的（{count}）'**
  String dayShoppingPassBy(int count);

  /// No description provided for @stayCheckIn.
  ///
  /// In zh, this message translates to:
  /// **'入住 {when}'**
  String stayCheckIn(String when);

  /// No description provided for @stayCheckOut.
  ///
  /// In zh, this message translates to:
  /// **'退房 {when}'**
  String stayCheckOut(String when);

  /// No description provided for @stayConfirmation.
  ///
  /// In zh, this message translates to:
  /// **'訂房代碼 {code}'**
  String stayConfirmation(String code);

  /// No description provided for @transportConfirmation.
  ///
  /// In zh, this message translates to:
  /// **'訂位代號 {code}'**
  String transportConfirmation(String code);

  /// No description provided for @transportSeat.
  ///
  /// In zh, this message translates to:
  /// **'座位 {seat}'**
  String transportSeat(String seat);

  /// No description provided for @transportLuggage.
  ///
  /// In zh, this message translates to:
  /// **'行李 {luggage}'**
  String transportLuggage(String luggage);

  /// No description provided for @plansCount.
  ///
  /// In zh, this message translates to:
  /// **'{count} 個方案'**
  String plansCount(int count);

  /// No description provided for @planAdopted.
  ///
  /// In zh, this message translates to:
  /// **'Plan {id} 已採用'**
  String planAdopted(String id);

  /// No description provided for @timelinePlaceLabel.
  ///
  /// In zh, this message translates to:
  /// **'景點：{name}'**
  String timelinePlaceLabel(String name);

  /// No description provided for @newDayTitle.
  ///
  /// In zh, this message translates to:
  /// **'新增 {date}'**
  String newDayTitle(String date);

  /// No description provided for @newDayAddTo.
  ///
  /// In zh, this message translates to:
  /// **'加進 {title}'**
  String newDayAddTo(String title);

  /// No description provided for @pickOneTitle.
  ///
  /// In zh, this message translates to:
  /// **'就選這天：{title}'**
  String pickOneTitle(String title);

  /// No description provided for @summaryDetailLines.
  ///
  /// In zh, this message translates to:
  /// **'說明 {count} 行'**
  String summaryDetailLines(int count);

  /// No description provided for @pickOneExpenses.
  ///
  /// In zh, this message translates to:
  /// **'有 {count} 筆花費，拿掉後不算進旅途合計'**
  String pickOneExpenses(int count);

  /// No description provided for @pickOneRemoveCount.
  ///
  /// In zh, this message translates to:
  /// **'拿掉其他天的 {count} 項'**
  String pickOneRemoveCount(int count);

  /// No description provided for @placePickerLoadFailed.
  ///
  /// In zh, this message translates to:
  /// **'讀取景點失敗：{error}'**
  String placePickerLoadFailed(Object error);

  /// No description provided for @placePickerWholeArea.
  ///
  /// In zh, this message translates to:
  /// **'整個區域：{name}'**
  String placePickerWholeArea(String name);

  /// No description provided for @postponeTitle.
  ///
  /// In zh, this message translates to:
  /// **'順延 {date}'**
  String postponeTitle(String date);

  /// No description provided for @postponeMinutesShort.
  ///
  /// In zh, this message translates to:
  /// **'{minutes} 分'**
  String postponeMinutesShort(int minutes);

  /// No description provided for @postponeLess.
  ///
  /// In zh, this message translates to:
  /// **'少 {minutes} 分鐘'**
  String postponeLess(int minutes);

  /// No description provided for @postponeMore.
  ///
  /// In zh, this message translates to:
  /// **'多 {minutes} 分鐘'**
  String postponeMore(int minutes);

  /// No description provided for @postponeCount.
  ///
  /// In zh, this message translates to:
  /// **'順延 {count} 項'**
  String postponeCount(int count);

  /// No description provided for @shopEditSaveClient.
  ///
  /// In zh, this message translates to:
  /// **'把「{name}」存進委託人名單'**
  String shopEditSaveClient(String name);

  /// No description provided for @shopMigrateInto.
  ///
  /// In zh, this message translates to:
  /// **'搬進「{target}」'**
  String shopMigrateInto(String target);

  /// No description provided for @moveInCount.
  ///
  /// In zh, this message translates to:
  /// **'搬入（{count}）'**
  String moveInCount(int count);

  /// No description provided for @moveFrom.
  ///
  /// In zh, this message translates to:
  /// **'從 {title}'**
  String moveFrom(String title);

  /// No description provided for @todoMigrateInto.
  ///
  /// In zh, this message translates to:
  /// **'搬入「{heading}」'**
  String todoMigrateInto(String heading);

  /// No description provided for @todoWithChildren.
  ///
  /// In zh, this message translates to:
  /// **'含 {count} 個子項目'**
  String todoWithChildren(int count);

  /// No description provided for @todoReminderAt.
  ///
  /// In zh, this message translates to:
  /// **'提醒：{when}'**
  String todoReminderAt(String when);

  /// No description provided for @todoDeleteWithChildren.
  ///
  /// In zh, this message translates to:
  /// **'刪除這個待辦與它的 {count} 個子項目？'**
  String todoDeleteWithChildren(int count);

  /// No description provided for @wishReturnTitle.
  ///
  /// In zh, this message translates to:
  /// **'退回待選：{title}'**
  String wishReturnTitle(String title);

  /// No description provided for @wishReturnExisting.
  ///
  /// In zh, this message translates to:
  /// **'已經有：{path}'**
  String wishReturnExisting(String path);

  /// No description provided for @wishReturnNewFile.
  ///
  /// In zh, this message translates to:
  /// **'建立新檔案：{path}'**
  String wishReturnNewFile(String path);

  /// No description provided for @wishReturnAppendNotes.
  ///
  /// In zh, this message translates to:
  /// **'把說明補到檔案最後（{count} 行）'**
  String wishReturnAppendNotes(int count);

  /// No description provided for @wishReturnNotesDeleted.
  ///
  /// In zh, this message translates to:
  /// **'這 {count} 行會跟著刪掉（原檔有備份）'**
  String wishReturnNotesDeleted(int count);

  /// No description provided for @wishReturnExpenses.
  ///
  /// In zh, this message translates to:
  /// **'有 {count} 筆花費，退回後不算進旅途合計'**
  String wishReturnExpenses(int count);

  /// No description provided for @wishScheduleTitle.
  ///
  /// In zh, this message translates to:
  /// **'排進某天：{title}'**
  String wishScheduleTitle(String title);

  /// No description provided for @moveDayTitle.
  ///
  /// In zh, this message translates to:
  /// **'移到別天：{title}'**
  String moveDayTitle(String title);

  /// No description provided for @moveDayKeepTime.
  ///
  /// In zh, this message translates to:
  /// **'保留時間 {time}'**
  String moveDayKeepTime(String time);

  /// No description provided for @summaryExpenseCount.
  ///
  /// In zh, this message translates to:
  /// **'花費 {count} 筆'**
  String summaryExpenseCount(int count);

  /// No description provided for @placeShoppingTitle.
  ///
  /// In zh, this message translates to:
  /// **'要買的代購（{count}）'**
  String placeShoppingTitle(int count);

  /// No description provided for @placesCountShort.
  ///
  /// In zh, this message translates to:
  /// **'{count} 個景點'**
  String placesCountShort(int count);

  /// No description provided for @mapPlaceN.
  ///
  /// In zh, this message translates to:
  /// **'景點 {n}'**
  String mapPlaceN(int n);

  /// No description provided for @wikiNoteNotFound.
  ///
  /// In zh, this message translates to:
  /// **'找不到筆記：{name}'**
  String wikiNoteNotFound(String name);

  /// No description provided for @wikiPlaceNotFound.
  ///
  /// In zh, this message translates to:
  /// **'找不到「{name}」的景點資料'**
  String wikiPlaceNotFound(String name);

  /// No description provided for @imageLoadFailed.
  ///
  /// In zh, this message translates to:
  /// **'{name}（載入失敗）'**
  String imageLoadFailed(String name);

  /// No description provided for @imageTapToLoad.
  ///
  /// In zh, this message translates to:
  /// **'{name}（點一下從 {host} 載入）'**
  String imageTapToLoad(String name, String host);

  /// No description provided for @imageNotFound.
  ///
  /// In zh, this message translates to:
  /// **'找不到圖片：{name}'**
  String imageNotFound(String name);

  /// No description provided for @imageOpenFull.
  ///
  /// In zh, this message translates to:
  /// **'放大圖片'**
  String get imageOpenFull;

  /// No description provided for @imageViewerCount.
  ///
  /// In zh, this message translates to:
  /// **'{index}／{total}'**
  String imageViewerCount(int index, int total);

  /// No description provided for @openFailed.
  ///
  /// In zh, this message translates to:
  /// **'無法開啟：{url}'**
  String openFailed(String url);

  /// No description provided for @folderTripCreated.
  ///
  /// In zh, this message translates to:
  /// **'旅途建好了，共 {count} 個檔案'**
  String folderTripCreated(int count);

  /// No description provided for @folderCreateFilesFailed.
  ///
  /// In zh, this message translates to:
  /// **'無法建立檔案：{error}'**
  String folderCreateFilesFailed(Object error);

  /// No description provided for @folderFilesCreated.
  ///
  /// In zh, this message translates to:
  /// **'已建立 {count} 個檔案'**
  String folderFilesCreated(int count);

  /// No description provided for @timeTidyCount.
  ///
  /// In zh, this message translates to:
  /// **'整理（{count} 行）'**
  String timeTidyCount(int count);

  /// No description provided for @dateWithWeekday.
  ///
  /// In zh, this message translates to:
  /// **'{date}（{weekday}）'**
  String dateWithWeekday(String date, String weekday);

  /// No description provided for @closedOn.
  ///
  /// In zh, this message translates to:
  /// **'{name}週{weekday}公休'**
  String closedOn(String name, String weekday);

  /// No description provided for @stayCancelDeadline.
  ///
  /// In zh, this message translates to:
  /// **'住宿取消期限：{name}'**
  String stayCancelDeadline(String name);

  /// No description provided for @notifyChannelDescription.
  ///
  /// In zh, this message translates to:
  /// **'行程待辦事項的提醒'**
  String get notifyChannelDescription;

  /// No description provided for @widgetExpiredHeader.
  ///
  /// In zh, this message translates to:
  /// **'行程已過期'**
  String get widgetExpiredHeader;

  /// No description provided for @widgetExpiredTitle.
  ///
  /// In zh, this message translates to:
  /// **'開啟 app 更新行程'**
  String get widgetExpiredTitle;

  /// No description provided for @widgetTodayLabel.
  ///
  /// In zh, this message translates to:
  /// **'今天 {date}'**
  String widgetTodayLabel(String date);

  /// No description provided for @widgetNothingPlanned.
  ///
  /// In zh, this message translates to:
  /// **'今天沒有安排行程'**
  String get widgetNothingPlanned;

  /// No description provided for @widgetNothingMore.
  ///
  /// In zh, this message translates to:
  /// **'今天沒有更多行程'**
  String get widgetNothingMore;

  /// No description provided for @widgetNext.
  ///
  /// In zh, this message translates to:
  /// **'下一個'**
  String get widgetNext;

  /// No description provided for @widgetOngoing.
  ///
  /// In zh, this message translates to:
  /// **'進行中'**
  String get widgetOngoing;

  /// No description provided for @errRateNotFound.
  ///
  /// In zh, this message translates to:
  /// **'查不到 {from} → {to} 的匯率，請確認幣別代碼'**
  String errRateNotFound(String from, String to);

  /// No description provided for @errRateBadStatus.
  ///
  /// In zh, this message translates to:
  /// **'匯率服務回應異常（{code}）'**
  String errRateBadStatus(int code);

  /// No description provided for @errRateUnreadable.
  ///
  /// In zh, this message translates to:
  /// **'看不懂匯率服務的回應'**
  String get errRateUnreadable;

  /// No description provided for @errRateTimeout.
  ///
  /// In zh, this message translates to:
  /// **'連線逾時，沿用原本的匯率'**
  String get errRateTimeout;

  /// No description provided for @errRateOffline.
  ///
  /// In zh, this message translates to:
  /// **'連不上匯率服務（可能沒有網路），沿用原本的匯率'**
  String get errRateOffline;

  /// No description provided for @errRateUnreachable.
  ///
  /// In zh, this message translates to:
  /// **'連不上匯率服務，沿用原本的匯率'**
  String get errRateUnreachable;

  /// No description provided for @errListNameRequired.
  ///
  /// In zh, this message translates to:
  /// **'清單名稱必填'**
  String get errListNameRequired;

  /// No description provided for @errListNameChars.
  ///
  /// In zh, this message translates to:
  /// **'清單名稱不可包含 \\ / : * ? \" < > | 或換行'**
  String get errListNameChars;

  /// No description provided for @errNoteExists.
  ///
  /// In zh, this message translates to:
  /// **'已經有「{title}」這份筆記'**
  String errNoteExists(String title);

  /// No description provided for @errNotPlaceSection.
  ///
  /// In zh, this message translates to:
  /// **'「{heading}」不是放景點的區塊'**
  String errNotPlaceSection(String heading);

  /// No description provided for @errSectionNotFound.
  ///
  /// In zh, this message translates to:
  /// **'找不到區塊「{heading}」'**
  String errSectionNotFound(String heading);

  /// No description provided for @errUnfinishedSave.
  ///
  /// In zh, this message translates to:
  /// **'這個檔案上次沒有存完，請再試一次'**
  String get errUnfinishedSave;

  /// No description provided for @errPrepareSave.
  ///
  /// In zh, this message translates to:
  /// **'無法準備存檔：{error}'**
  String errPrepareSave(String error);

  /// No description provided for @errNotUtf8.
  ///
  /// In zh, this message translates to:
  /// **'不是有效的 UTF-8 文字檔：{error}'**
  String errNotUtf8(String error);

  /// No description provided for @errNotesHaveHeadings.
  ///
  /// In zh, this message translates to:
  /// **'說明裡有單日或景點的標題，會被認成行程或景點清單'**
  String get errNotesHaveHeadings;

  /// No description provided for @errRatePositive.
  ///
  /// In zh, this message translates to:
  /// **'匯率必須是大於 0 的數字'**
  String get errRatePositive;

  /// No description provided for @errTextControlChars.
  ///
  /// In zh, this message translates to:
  /// **'文字不可以包含換行或控制字元'**
  String get errTextControlChars;

  /// No description provided for @errSchemaReloadFailed.
  ///
  /// In zh, this message translates to:
  /// **'改完的 schema.yml 無法載入：{error}'**
  String errSchemaReloadFailed(String error);

  /// No description provided for @errSchemaLoadFailed.
  ///
  /// In zh, this message translates to:
  /// **'schema.yml 無法載入：{error}'**
  String errSchemaLoadFailed(String error);

  /// No description provided for @errNoSchemaFile.
  ///
  /// In zh, this message translates to:
  /// **'旅途資料夾沒有 schema.yml'**
  String get errNoSchemaFile;

  /// No description provided for @errSchemaChangedElsewhere.
  ///
  /// In zh, this message translates to:
  /// **'schema.yml 已經被其他程式改過，請確認後再改一次'**
  String get errSchemaChangedElsewhere;

  /// No description provided for @errSchemaHasTodo.
  ///
  /// In zh, this message translates to:
  /// **'schema.yml 已經有待辦區塊'**
  String get errSchemaHasTodo;

  /// No description provided for @originalLabel.
  ///
  /// In zh, this message translates to:
  /// **'原本：{value}'**
  String originalLabel(String value);

  /// No description provided for @aiApplyNothingFound.
  ///
  /// In zh, this message translates to:
  /// **'找不到 AI 的修改。\n請複製「{mark}」開頭到「{mark} end」的內容，複製整則回覆也可以。'**
  String aiApplyNothingFound(String mark);

  /// No description provided for @aiApplySemantic.
  ///
  /// In zh, this message translates to:
  /// **'套用 {title}'**
  String aiApplySemantic(String title);

  /// No description provided for @aiApplyNewList.
  ///
  /// In zh, this message translates to:
  /// **'建立新清單：{name}'**
  String aiApplyNewList(String name);

  /// No description provided for @commonNone.
  ///
  /// In zh, this message translates to:
  /// **'沒有'**
  String get commonNone;

  /// No description provided for @listSeparator.
  ///
  /// In zh, this message translates to:
  /// **'、'**
  String get listSeparator;

  /// No description provided for @aiApplyInterrupted.
  ///
  /// In zh, this message translates to:
  /// **'寫到一半失敗：{error}\n已寫入：{written}\n還沒寫入：{remaining}'**
  String aiApplyInterrupted(String error, String written, String remaining);

  /// No description provided for @aiApplyBackupAt.
  ///
  /// In zh, this message translates to:
  /// **'原檔備份在 {path}'**
  String aiApplyBackupAt(String path);

  /// No description provided for @aiLinkUnknown.
  ///
  /// In zh, this message translates to:
  /// **'看不懂：{value}'**
  String aiLinkUnknown(String value);

  /// No description provided for @aiLinkMissing.
  ///
  /// In zh, this message translates to:
  /// **'找不到：{value}'**
  String aiLinkMissing(String value);

  /// No description provided for @aiShareSubject.
  ///
  /// In zh, this message translates to:
  /// **'旅途資料'**
  String get aiShareSubject;

  /// No description provided for @exportShareSubject.
  ///
  /// In zh, this message translates to:
  /// **'行程'**
  String get exportShareSubject;

  /// No description provided for @errFileJustChanged.
  ///
  /// In zh, this message translates to:
  /// **'檔案剛被修改，請再試一次'**
  String get errFileJustChanged;

  /// No description provided for @errWithReason.
  ///
  /// In zh, this message translates to:
  /// **'{what}：{error}'**
  String errWithReason(String what, String error);

  /// No description provided for @errStaleReloaded.
  ///
  /// In zh, this message translates to:
  /// **'內容剛在別處改過，已重新載入，請再試一次。還是不行就到 Obsidian 修改'**
  String get errStaleReloaded;

  /// No description provided for @errSectionNotEditable.
  ///
  /// In zh, this message translates to:
  /// **'這個區塊無法在此修改：內容已變更。請回行程頁下拉重新整理，或到 Obsidian 修改'**
  String get errSectionNotEditable;

  /// No description provided for @errDayNotEditable.
  ///
  /// In zh, this message translates to:
  /// **'這一天無法在此修改：內容已變更。請回行程頁下拉重新整理，或到 Obsidian 修改'**
  String get errDayNotEditable;

  /// No description provided for @errPlaceNotEditable.
  ///
  /// In zh, this message translates to:
  /// **'這個景點無法在此修改：內容已變更，或由兩段合併顯示。請回清單重新整理，或到 Obsidian 修改'**
  String get errPlaceNotEditable;

  /// No description provided for @errNoDayDate.
  ///
  /// In zh, this message translates to:
  /// **'單日標題沒有年月日欄位，無法使用月曆與新增單日。可在 schema.yml 的 day_item.roles.date 指定'**
  String get errNoDayDate;

  /// No description provided for @editEmpty.
  ///
  /// In zh, this message translates to:
  /// **'{what}還沒有內容。\n按「新增項目」或「引用景點」開始。'**
  String editEmpty(String what);

  /// No description provided for @itemDeleteTitle.
  ///
  /// In zh, this message translates to:
  /// **'刪除這個項目？'**
  String get itemDeleteTitle;

  /// No description provided for @itemDeleteWithChildren.
  ///
  /// In zh, this message translates to:
  /// **'刪除這個項目與它的 {n} 個子項目？'**
  String itemDeleteWithChildren(int n);

  /// No description provided for @editNamed.
  ///
  /// In zh, this message translates to:
  /// **'編輯 {name}'**
  String editNamed(String name);

  /// No description provided for @moreNamed.
  ///
  /// In zh, this message translates to:
  /// **'更多 {name}'**
  String moreNamed(String name);

  /// No description provided for @dayPageNamed.
  ///
  /// In zh, this message translates to:
  /// **'單日頁 {name}'**
  String dayPageNamed(String name);

  /// No description provided for @boughtOfFull.
  ///
  /// In zh, this message translates to:
  /// **'已買 {bought}／{total}'**
  String boughtOfFull(int bought, int total);

  /// No description provided for @todoEnableMessage.
  ///
  /// In zh, this message translates to:
  /// **'會在旅途資料夾的 schema.yml 加入「✅ 待辦事項」區塊（只加兩行，其餘不動）。修改前會先把原檔備份到 .vault_trip/backups/ 底下。'**
  String get todoEnableMessage;

  /// No description provided for @timesUnsorted.
  ///
  /// In zh, this message translates to:
  /// **'時間沒有依順序排列'**
  String get timesUnsorted;

  /// No description provided for @timesOverlap.
  ///
  /// In zh, this message translates to:
  /// **'{n} 組時間重疊'**
  String timesOverlap(int n);

  /// No description provided for @wishNameHint.
  ///
  /// In zh, this message translates to:
  /// **'川越一日'**
  String get wishNameHint;

  /// No description provided for @willSaveAs.
  ///
  /// In zh, this message translates to:
  /// **'存成 {path}'**
  String willSaveAs(String path);

  /// No description provided for @pickOnePartly.
  ///
  /// In zh, this message translates to:
  /// **'已從 {done} 拿掉，但 {left} 還在，請再試一次'**
  String pickOnePartly(String done, String left);

  /// No description provided for @returnedToWishlist.
  ///
  /// In zh, this message translates to:
  /// **'已退回待選：{name}'**
  String returnedToWishlist(String name);

  /// No description provided for @errSaveFailed.
  ///
  /// In zh, this message translates to:
  /// **'儲存失敗'**
  String get errSaveFailed;

  /// No description provided for @errRosterFailed.
  ///
  /// In zh, this message translates to:
  /// **'存進名單失敗'**
  String get errRosterFailed;

  /// No description provided for @shoppingGroupMoney.
  ///
  /// In zh, this message translates to:
  /// **'應收 {receivable}　已收 {collected}'**
  String shoppingGroupMoney(String receivable, String collected);

  /// No description provided for @rateLatest.
  ///
  /// In zh, this message translates to:
  /// **'最新'**
  String get rateLatest;

  /// No description provided for @settleRateFetched.
  ///
  /// In zh, this message translates to:
  /// **'{date} 的匯率，只用在這次結算'**
  String settleRateFetched(String date);

  /// No description provided for @settleRateLabel.
  ///
  /// In zh, this message translates to:
  /// **'1 {from} = 幾 {to}（空白不換算）'**
  String settleRateLabel(String from, String to);

  /// No description provided for @settleFixedFee.
  ///
  /// In zh, this message translates to:
  /// **'固定手續費（{unit}）'**
  String settleFixedFee(String unit);

  /// No description provided for @phoneAlarmAdded.
  ///
  /// In zh, this message translates to:
  /// **'已送給手機的時鐘 app，請在時鐘確認鬧鐘'**
  String get phoneAlarmAdded;

  /// No description provided for @phoneAlarmOutOfRange.
  ///
  /// In zh, this message translates to:
  /// **'鬧鐘只能設 24 小時內的時間'**
  String get phoneAlarmOutOfRange;

  /// No description provided for @phoneAlarmUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'找不到可以設鬧鐘的時鐘 app'**
  String get phoneAlarmUnavailable;

  /// No description provided for @wishNoFolder.
  ///
  /// In zh, this message translates to:
  /// **'還沒有待選行程的資料夾。\n可以直接新增，會建立「{folder}」；\n或選一個現有的資料夾，一個檔案就是一個待選行程。'**
  String wishNoFolder(String folder);

  /// No description provided for @wishFolderEmpty.
  ///
  /// In zh, this message translates to:
  /// **'「{folder}」裡沒有待選行程。\n可以直接新增，或換一個資料夾。'**
  String wishFolderEmpty(String folder);

  /// No description provided for @placeSaved.
  ///
  /// In zh, this message translates to:
  /// **'已儲存「{name}」'**
  String placeSaved(String name);

  /// No description provided for @placeRenameTitle.
  ///
  /// In zh, this message translates to:
  /// **'把「{from}」改名為「{to}」？'**
  String placeRenameTitle(String from, String to);

  /// No description provided for @placeRenameAsk.
  ///
  /// In zh, this message translates to:
  /// **'會一起更新 {files} 份筆記裡的 {links} 個連結，原檔會先備份。'**
  String placeRenameAsk(int files, int links);

  /// No description provided for @placeRenameConfirm.
  ///
  /// In zh, this message translates to:
  /// **'改名並更新連結'**
  String get placeRenameConfirm;

  /// No description provided for @placeRenameFailedTitle.
  ///
  /// In zh, this message translates to:
  /// **'有些連結沒有更新'**
  String get placeRenameFailedTitle;

  /// No description provided for @placeRenameFailed.
  ///
  /// In zh, this message translates to:
  /// **'景點已經改名，但這些筆記沒有改成，裡面的連結要自己改：\n{paths}'**
  String placeRenameFailed(String paths);

  /// No description provided for @errPlaceRenameTaken.
  ///
  /// In zh, this message translates to:
  /// **'清單裡已經有「{name}」，連結會分不出是哪一個，請換個名稱'**
  String errPlaceRenameTaken(String name);

  /// No description provided for @filterAll.
  ///
  /// In zh, this message translates to:
  /// **'全部'**
  String get filterAll;

  /// No description provided for @filterReserved.
  ///
  /// In zh, this message translates to:
  /// **'已預約'**
  String get filterReserved;

  /// No description provided for @filterUnreserved.
  ///
  /// In zh, this message translates to:
  /// **'未預約'**
  String get filterUnreserved;

  /// No description provided for @filterNoCoordinates.
  ///
  /// In zh, this message translates to:
  /// **'沒座標'**
  String get filterNoCoordinates;

  /// No description provided for @budgetOf.
  ///
  /// In zh, this message translates to:
  /// **'預算 {amount}'**
  String budgetOf(String amount);

  /// No description provided for @budgetTotal.
  ///
  /// In zh, this message translates to:
  /// **'預算合計 {total}（已預約 {reserved}，未預約 {unreserved}）'**
  String budgetTotal(String total, String reserved, String unreserved);

  /// No description provided for @missingCoordsIntro.
  ///
  /// In zh, this message translates to:
  /// **'{n} 個景點沒有座標。點一個，在地圖上點選位置，座標會寫進筆記。'**
  String missingCoordsIntro(int n);

  /// No description provided for @errNoLatLngField.
  ///
  /// In zh, this message translates to:
  /// **'這份 schema 沒有經緯度欄位，無法寫入座標'**
  String get errNoLatLngField;

  /// No description provided for @newTripRateOf.
  ///
  /// In zh, this message translates to:
  /// **'{date} 的匯率'**
  String newTripRateOf(String date);

  /// No description provided for @newTripAreasHint.
  ///
  /// In zh, this message translates to:
  /// **'東京、箱根'**
  String get newTripAreasHint;

  /// No description provided for @newTripNameHint.
  ///
  /// In zh, this message translates to:
  /// **'東京冬遊'**
  String get newTripNameHint;

  /// No description provided for @newTripFileNames.
  ///
  /// In zh, this message translates to:
  /// **'{first} … {last}（{n} 份）'**
  String newTripFileNames(String first, String last, int n);

  /// No description provided for @schemaEditIntro.
  ///
  /// In zh, this message translates to:
  /// **'修改只會動 schema.yml 裡對應的那個值，註解與排版不變；存檔前會先把原檔備份在 .vault_trip/backups/。'**
  String get schemaEditIntro;

  /// No description provided for @schemaEditTimeExample.
  ///
  /// In zh, this message translates to:
  /// **'新寫入的時間範圍：{range}'**
  String schemaEditTimeExample(String range);

  /// No description provided for @schemaEditTidyBody.
  ///
  /// In zh, this message translates to:
  /// **'統一成 HH:mm（24 小時制），範圍用「{separator}」；先預覽、逐行勾選，修改前備份原檔'**
  String schemaEditTidyBody(String separator);

  /// No description provided for @schemaEditRateValue.
  ///
  /// In zh, this message translates to:
  /// **'{rate}（固定匯率，只求大概）'**
  String schemaEditRateValue(String rate);

  /// No description provided for @fieldTypeText.
  ///
  /// In zh, this message translates to:
  /// **'文字'**
  String get fieldTypeText;

  /// No description provided for @fieldTypeLink.
  ///
  /// In zh, this message translates to:
  /// **'連結'**
  String get fieldTypeLink;

  /// No description provided for @fieldTypeLatLng.
  ///
  /// In zh, this message translates to:
  /// **'經緯度'**
  String get fieldTypeLatLng;

  /// No description provided for @fieldTypeNumber.
  ///
  /// In zh, this message translates to:
  /// **'數字'**
  String get fieldTypeNumber;

  /// No description provided for @fieldTypeCheckbox.
  ///
  /// In zh, this message translates to:
  /// **'核取方塊'**
  String get fieldTypeCheckbox;

  /// No description provided for @folderKindItinerary.
  ///
  /// In zh, this message translates to:
  /// **'行程'**
  String get folderKindItinerary;

  /// No description provided for @folderKindPlaces.
  ///
  /// In zh, this message translates to:
  /// **'景點清單'**
  String get folderKindPlaces;

  /// No description provided for @folderKindWishlist.
  ///
  /// In zh, this message translates to:
  /// **'待選行程'**
  String get folderKindWishlist;

  /// No description provided for @schemaEditFolderTitle.
  ///
  /// In zh, this message translates to:
  /// **'新的{kind}放哪裡'**
  String schemaEditFolderTitle(String kind);

  /// No description provided for @schemaEditRateFetched.
  ///
  /// In zh, this message translates to:
  /// **'已填入 {date} 的匯率（{from} → {to}），確認後按「儲存」才會寫入'**
  String schemaEditRateFetched(String date, String from, String to);

  /// No description provided for @migrateUnreadable.
  ///
  /// In zh, this message translates to:
  /// **'這些筆記讀不出來，沒有檢查：{names}'**
  String migrateUnreadable(String names);

  /// No description provided for @migrateFailedSuffix.
  ///
  /// In zh, this message translates to:
  /// **'；{n} 份筆記寫入失敗（{error}）'**
  String migrateFailedSuffix(int n, String error);

  /// No description provided for @migrateDone.
  ///
  /// In zh, this message translates to:
  /// **'已更新 {n} 份筆記，原檔備份在 {path}'**
  String migrateDone(int n, String path);

  /// No description provided for @renameSection.
  ///
  /// In zh, this message translates to:
  /// **'區塊標題：{from} → {to}'**
  String renameSection(String from, String to);

  /// No description provided for @renameField.
  ///
  /// In zh, this message translates to:
  /// **'景點欄位：{from} → {to}'**
  String renameField(String from, String to);

  /// No description provided for @migrateHeadings.
  ///
  /// In zh, this message translates to:
  /// **'標題 {n} 處'**
  String migrateHeadings(int n);

  /// No description provided for @migrateFields.
  ///
  /// In zh, this message translates to:
  /// **'欄位 {n} 行'**
  String migrateFields(int n);

  /// No description provided for @titleWithDetail.
  ///
  /// In zh, this message translates to:
  /// **'{title}（{detail}）'**
  String titleWithDetail(String title, String detail);

  /// No description provided for @timeTidyStandard.
  ///
  /// In zh, this message translates to:
  /// **'HH:mm（24 小時制），範圍用「{separator}」'**
  String timeTidyStandard(String separator);

  /// No description provided for @timeTidyFailedSuffix.
  ///
  /// In zh, this message translates to:
  /// **'；{n} 份行程寫入失敗（{error}）'**
  String timeTidyFailedSuffix(int n, String error);

  /// No description provided for @timeTidyDone.
  ///
  /// In zh, this message translates to:
  /// **'已整理 {lines} 行（{files} 份行程），原檔備份在 {path}'**
  String timeTidyDone(int lines, int files, String path);

  /// No description provided for @viewerReadFailed.
  ///
  /// In zh, this message translates to:
  /// **'讀取檔案失敗:\n{error}'**
  String viewerReadFailed(String error);

  /// No description provided for @expensePickDateFor.
  ///
  /// In zh, this message translates to:
  /// **'選擇要記{keyword}的日期'**
  String expensePickDateFor(String keyword);

  /// No description provided for @todoCurrent.
  ///
  /// In zh, this message translates to:
  /// **'進行中'**
  String get todoCurrent;

  /// No description provided for @todoUpcoming.
  ///
  /// In zh, this message translates to:
  /// **'還沒到'**
  String get todoUpcoming;

  /// No description provided for @todoUndated.
  ///
  /// In zh, this message translates to:
  /// **'沒有日期'**
  String get todoUndated;

  /// No description provided for @distanceUnder100.
  ///
  /// In zh, this message translates to:
  /// **'不到 100 公尺'**
  String get distanceUnder100;

  /// No description provided for @distanceAboutM.
  ///
  /// In zh, this message translates to:
  /// **'約 {n} 公尺'**
  String distanceAboutM(int n);

  /// No description provided for @distanceAboutKm.
  ///
  /// In zh, this message translates to:
  /// **'約 {n} 公里'**
  String distanceAboutKm(String n);

  /// No description provided for @planBackup.
  ///
  /// In zh, this message translates to:
  /// **'備案'**
  String get planBackup;

  /// No description provided for @stayCancelBy.
  ///
  /// In zh, this message translates to:
  /// **'取消期限 {when}'**
  String stayCancelBy(String when);

  /// No description provided for @alternativesCount.
  ///
  /// In zh, this message translates to:
  /// **'{n} 個備案'**
  String alternativesCount(int n);

  /// No description provided for @leadMinutes.
  ///
  /// In zh, this message translates to:
  /// **'{n} 分鐘前'**
  String leadMinutes(int n);

  /// No description provided for @leadHours.
  ///
  /// In zh, this message translates to:
  /// **'{n} 小時前'**
  String leadHours(int n);

  /// No description provided for @leadHoursMinutes.
  ///
  /// In zh, this message translates to:
  /// **'{h} 小時 {m} 分鐘前'**
  String leadHoursMinutes(int h, int m);

  /// No description provided for @yearMonth.
  ///
  /// In zh, this message translates to:
  /// **'{year} 年 {month} 月'**
  String yearMonth(String year, String month);

  /// No description provided for @moveCarried.
  ///
  /// In zh, this message translates to:
  /// **'會一起搬：{items}'**
  String moveCarried(String items);

  /// No description provided for @moveToDate.
  ///
  /// In zh, this message translates to:
  /// **'移到 {date}'**
  String moveToDate(String date);

  /// No description provided for @pickOneKeep.
  ///
  /// In zh, this message translates to:
  /// **'留下：{value}'**
  String pickOneKeep(String value);

  /// No description provided for @minutesShort.
  ///
  /// In zh, this message translates to:
  /// **'{n} 分'**
  String minutesShort(int n);

  /// No description provided for @overlapWith.
  ///
  /// In zh, this message translates to:
  /// **'⚠ 和 {time} {title} 重疊'**
  String overlapWith(String time, String title);

  /// No description provided for @shopDeleteMessage.
  ///
  /// In zh, this message translates to:
  /// **'「{name}」會從筆記刪除{extra}。'**
  String shopDeleteMessage(String name, String extra);

  /// No description provided for @shopMigrateIntro.
  ///
  /// In zh, this message translates to:
  /// **'選擇要從行程筆記搬走的代購項目：原位置會移除，內容、狀態與子行原樣搬過去。修改前會先把原檔備份到 .vault_trip/backups/。'**
  String get shopMigrateIntro;

  /// No description provided for @labelValue.
  ///
  /// In zh, this message translates to:
  /// **'{label}：{value}'**
  String labelValue(String label, String value);

  /// No description provided for @clearNamed.
  ///
  /// In zh, this message translates to:
  /// **'清除{label}'**
  String clearNamed(String label);

  /// No description provided for @todoMigrateIntro.
  ///
  /// In zh, this message translates to:
  /// **'選擇要從其他區塊搬進來的核取項目：原位置會移除，勾選狀態與日期照舊。修改前會先把原檔備份到 .vault_trip/backups/。'**
  String get todoMigrateIntro;

  /// No description provided for @todoMigrateDue.
  ///
  /// In zh, this message translates to:
  /// **'替沒有日期的加上截止日：{date}'**
  String todoMigrateDue(String date);

  /// No description provided for @homeTimeNote.
  ///
  /// In zh, this message translates to:
  /// **'{time}（台灣 {home}）'**
  String homeTimeNote(String time, String home);

  /// No description provided for @overdueLabel.
  ///
  /// In zh, this message translates to:
  /// **'{date} 已逾期'**
  String overdueLabel(String date);

  /// No description provided for @linkOpenFailed.
  ///
  /// In zh, this message translates to:
  /// **'無法開啟：{url}'**
  String linkOpenFailed(String url);

  /// No description provided for @linkUnsupported.
  ///
  /// In zh, this message translates to:
  /// **'不支援的連結：{url}'**
  String linkUnsupported(String url);

  /// No description provided for @folderCreateSchemaAsk.
  ///
  /// In zh, this message translates to:
  /// **'目前使用內建 schema。要在資料夾建立一份 schema.yml 方便日後調整嗎？（不會覆蓋任何檔案）'**
  String get folderCreateSchemaAsk;

  /// No description provided for @folderCreateFailed.
  ///
  /// In zh, this message translates to:
  /// **'無法建立檔案：{error}'**
  String folderCreateFailed(String error);

  /// No description provided for @folderRecognized.
  ///
  /// In zh, this message translates to:
  /// **'辨識到：行程 {itineraries} 份、景點清單 {places} 份、其他 {others} 份。'**
  String folderRecognized(int itineraries, int places, int others);

  /// No description provided for @schemaStatusBroken.
  ///
  /// In zh, this message translates to:
  /// **'schema.yml 無法使用，目前改用內建 schema（唯讀，不會覆蓋你的檔案）。\n{error}'**
  String schemaStatusBroken(String error);

  /// No description provided for @schemaStatusFolder.
  ///
  /// In zh, this message translates to:
  /// **'使用旅途資料夾內的 schema.yml（版本 {version}）。'**
  String schemaStatusFolder(String version);

  /// No description provided for @schemaMissingFields.
  ///
  /// In zh, this message translates to:
  /// **'新版內建多了景點欄位：{fields}。你的 schema.yml 還沒有，加入才會有對應功能。'**
  String schemaMissingFields(String fields);

  /// No description provided for @timeTidyIntro.
  ///
  /// In zh, this message translates to:
  /// **'把行首的時間統一成 {standard}。只改時間那一段，其他文字不動；修改前會先把原檔備份到 .vault_trip/backups/。'**
  String timeTidyIntro(String standard);

  /// No description provided for @zoomSmall.
  ///
  /// In zh, this message translates to:
  /// **'小'**
  String get zoomSmall;

  /// No description provided for @zoomMedium.
  ///
  /// In zh, this message translates to:
  /// **'中'**
  String get zoomMedium;

  /// No description provided for @zoomLarge.
  ///
  /// In zh, this message translates to:
  /// **'大'**
  String get zoomLarge;

  /// No description provided for @dateThenTime.
  ///
  /// In zh, this message translates to:
  /// **'{date}{time}'**
  String dateThenTime(String date, String time);

  /// No description provided for @approxAmount.
  ///
  /// In zh, this message translates to:
  /// **'約 {amount}'**
  String approxAmount(String amount);

  /// No description provided for @aiAgentTitle.
  ///
  /// In zh, this message translates to:
  /// **'預設的 AI'**
  String get aiAgentTitle;

  /// No description provided for @aiProvideDownloadFile.
  ///
  /// In zh, this message translates to:
  /// **'下載檔案'**
  String get aiProvideDownloadFile;

  /// No description provided for @aiProvideDownloaded.
  ///
  /// In zh, this message translates to:
  /// **'已存到「下載」資料夾：{name}'**
  String aiProvideDownloaded(String name);

  /// No description provided for @aiProvideDownloadFailed.
  ///
  /// In zh, this message translates to:
  /// **'存檔失敗：{error}'**
  String aiProvideDownloadFailed(Object error);

  /// No description provided for @aiProvideOtherAgentNote.
  ///
  /// In zh, this message translates to:
  /// **'{agent} 分享時不能選對話。要放進原本的對話，請複製貼上，或下載檔案後再附上。'**
  String aiProvideOtherAgentNote(String agent);

  /// No description provided for @exportPdfDownload.
  ///
  /// In zh, this message translates to:
  /// **'下載 PDF'**
  String get exportPdfDownload;

  /// No description provided for @aiTitleOverview.
  ///
  /// In zh, this message translates to:
  /// **'旅途總覽'**
  String get aiTitleOverview;

  /// No description provided for @aiTitleShopping.
  ///
  /// In zh, this message translates to:
  /// **'代購'**
  String get aiTitleShopping;

  /// No description provided for @aiTitleStays.
  ///
  /// In zh, this message translates to:
  /// **'住宿'**
  String get aiTitleStays;

  /// No description provided for @aiTitlePlaces.
  ///
  /// In zh, this message translates to:
  /// **'景點 {name}'**
  String aiTitlePlaces(String name);

  /// No description provided for @aiTitlePlacesUnscheduled.
  ///
  /// In zh, this message translates to:
  /// **'景點 {name}，還沒排的'**
  String aiTitlePlacesUnscheduled(String name);

  /// No description provided for @aiTitlePlaceLists.
  ///
  /// In zh, this message translates to:
  /// **'景點清單'**
  String get aiTitlePlaceLists;

  /// No description provided for @aiMissingCode.
  ///
  /// In zh, this message translates to:
  /// **'代號 {code}（名稱可能改過，請重新提供總覽）'**
  String aiMissingCode(String code);

  /// No description provided for @shopPaidSum.
  ///
  /// In zh, this message translates to:
  /// **'實付總額（選填）'**
  String get shopPaidSum;

  /// No description provided for @shopPaidSumHelp.
  ///
  /// In zh, this message translates to:
  /// **'有折扣或免稅時照收據填；有填就以它為準，沒填用單項實付 × 數量'**
  String get shopPaidSumHelp;

  /// No description provided for @shoppingBudgetTotal.
  ///
  /// In zh, this message translates to:
  /// **'預算合計 {amount}'**
  String shoppingBudgetTotal(String amount);

  /// No description provided for @shoppingBudgetEach.
  ///
  /// In zh, this message translates to:
  /// **'單項預算 {each}（共 {total}）'**
  String shoppingBudgetEach(String each, String total);

  /// No description provided for @shoppingPaidEach.
  ///
  /// In zh, this message translates to:
  /// **'單項實付 {each}（共 {total}）'**
  String shoppingPaidEach(String each, String total);

  /// No description provided for @shoppingPaidSumAmount.
  ///
  /// In zh, this message translates to:
  /// **'實付總額 {amount}'**
  String shoppingPaidSumAmount(String amount);

  /// No description provided for @shoppingRenameTitle.
  ///
  /// In zh, this message translates to:
  /// **'整理代購欄位名稱'**
  String get shoppingRenameTitle;

  /// No description provided for @shoppingRenameBody.
  ///
  /// In zh, this message translates to:
  /// **'把舊筆記代購項目的「預算：」「實付：」改成「單項預算：」「單項實付：」，金額不變'**
  String get shoppingRenameBody;

  /// No description provided for @shoppingRenameNothing.
  ///
  /// In zh, this message translates to:
  /// **'沒有需要整理的代購欄位'**
  String get shoppingRenameNothing;

  /// No description provided for @shoppingRenameAsk.
  ///
  /// In zh, this message translates to:
  /// **'{lines} 行（{files} 份筆記）還在用舊的「預算：」「實付：」。要改成「單項預算：」「單項實付：」嗎？金額不變，景點清單的預算不會動，原檔會先備份。'**
  String shoppingRenameAsk(int lines, int files);

  /// No description provided for @shoppingRenameConfirm.
  ///
  /// In zh, this message translates to:
  /// **'整理'**
  String get shoppingRenameConfirm;

  /// No description provided for @shoppingRenameFailed.
  ///
  /// In zh, this message translates to:
  /// **'整理失敗'**
  String get shoppingRenameFailed;

  /// No description provided for @shoppingRenameFailedSuffix.
  ///
  /// In zh, this message translates to:
  /// **'；{n} 份筆記寫入失敗（{error}）'**
  String shoppingRenameFailedSuffix(int n, String error);

  /// No description provided for @shoppingRenameDone.
  ///
  /// In zh, this message translates to:
  /// **'已整理 {lines} 行（{files} 份筆記），原檔備份在 {path}'**
  String shoppingRenameDone(int lines, int files, String path);

  /// No description provided for @dayViewMap.
  ///
  /// In zh, this message translates to:
  /// **'地圖'**
  String get dayViewMap;

  /// No description provided for @mapNotScheduled.
  ///
  /// In zh, this message translates to:
  /// **'還沒排進任何一天'**
  String get mapNotScheduled;

  /// No description provided for @mapPlaceDetails.
  ///
  /// In zh, this message translates to:
  /// **'詳情'**
  String get mapPlaceDetails;

  /// No description provided for @mapAddToDay.
  ///
  /// In zh, this message translates to:
  /// **'加進當天'**
  String get mapAddToDay;

  /// No description provided for @dayMapStops.
  ///
  /// In zh, this message translates to:
  /// **'{count} 站'**
  String dayMapStops(int count);

  /// No description provided for @dayStatusBeforeFirst.
  ///
  /// In zh, this message translates to:
  /// **'下一站：{name}，還有 {time}'**
  String dayStatusBeforeFirst(String name, String time);

  /// No description provided for @dayStatusAtStopNext.
  ///
  /// In zh, this message translates to:
  /// **'在{here}，{time} 到{name}'**
  String dayStatusAtStopNext(String here, String time, String name);

  /// No description provided for @dayStatusAtStop.
  ///
  /// In zh, this message translates to:
  /// **'在{here}'**
  String dayStatusAtStop(String here);

  /// No description provided for @dayStatusFree.
  ///
  /// In zh, this message translates to:
  /// **'空檔，離{name}還有 {time}'**
  String dayStatusFree(String name, String time);

  /// No description provided for @dayStatusHeading.
  ///
  /// In zh, this message translates to:
  /// **'往{name}，還有 {time}'**
  String dayStatusHeading(String name, String time);

  /// No description provided for @dayStatusRideSoon.
  ///
  /// In zh, this message translates to:
  /// **'再 {time}：{item}'**
  String dayStatusRideSoon(String time, String item);

  /// No description provided for @dayStatusRiding.
  ///
  /// In zh, this message translates to:
  /// **'{item}，{time} 抵達'**
  String dayStatusRiding(String item, String time);

  /// No description provided for @dayStatusBusyNext.
  ///
  /// In zh, this message translates to:
  /// **'{item}中，{time} 到{name}'**
  String dayStatusBusyNext(String item, String time, String name);

  /// No description provided for @dayStatusBusy.
  ///
  /// In zh, this message translates to:
  /// **'{item}中'**
  String dayStatusBusy(String item);

  /// No description provided for @dayStatusUpcoming.
  ///
  /// In zh, this message translates to:
  /// **'下一個：{item}，還有 {time}'**
  String dayStatusUpcoming(String item, String time);

  /// No description provided for @stayUnlinked.
  ///
  /// In zh, this message translates to:
  /// **'沒對到景點清單，地圖檢視不會顯示這間'**
  String get stayUnlinked;

  /// No description provided for @stayLinkTitle.
  ///
  /// In zh, this message translates to:
  /// **'把這行改成景點連結？'**
  String get stayLinkTitle;

  /// No description provided for @stayLinkSame.
  ///
  /// In zh, this message translates to:
  /// **'這份筆記有 {count} 筆寫法相同的住宿，會一起改。'**
  String stayLinkSame(int count);

  /// No description provided for @stayLinkConfirm.
  ///
  /// In zh, this message translates to:
  /// **'改成連結'**
  String get stayLinkConfirm;

  /// No description provided for @dayStatusDone.
  ///
  /// In zh, this message translates to:
  /// **'今天的行程結束了'**
  String get dayStatusDone;

  /// No description provided for @dayStatusAtStopHotel.
  ///
  /// In zh, this message translates to:
  /// **'在{here}，之後回{hotel}'**
  String dayStatusAtStopHotel(String here, String hotel);

  /// No description provided for @dayStatusDoneHotel.
  ///
  /// In zh, this message translates to:
  /// **'今天的行程結束了，今晚住{hotel}'**
  String dayStatusDoneHotel(String hotel);

  /// No description provided for @durationMinutes.
  ///
  /// In zh, this message translates to:
  /// **'{minutes} 分鐘'**
  String durationMinutes(int minutes);

  /// No description provided for @durationHours.
  ///
  /// In zh, this message translates to:
  /// **'{hours} 小時'**
  String durationHours(int hours);

  /// No description provided for @durationHoursMinutes.
  ///
  /// In zh, this message translates to:
  /// **'{hours} 小時 {minutes} 分'**
  String durationHoursMinutes(int hours, int minutes);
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

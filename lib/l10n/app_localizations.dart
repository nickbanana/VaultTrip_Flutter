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
  /// **'紀錄存在 App 內部，不會寫進旅途資料夾；超過約 1 MB 會捨棄最舊的。'**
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
  /// **'貼進 Claude 專案的指示，設定一次就好'**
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

  /// No description provided for @folderNoSchemaBody.
  ///
  /// In zh, this message translates to:
  /// **'目前使用內建 schema。要在資料夾建立一份 schema.yml 方便日後調整嗎？（不會覆蓋任何檔案）'**
  String get folderNoSchemaBody;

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

  /// No description provided for @schemaStatusBroken.
  ///
  /// In zh, this message translates to:
  /// **'schema.yml 無法使用，目前改用內建 schema'**
  String get schemaStatusBroken;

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

  /// No description provided for @schemaStatusMissingFieldsHelp.
  ///
  /// In zh, this message translates to:
  /// **'你的 schema.yml 還沒有，加入才會有對應功能。'**
  String get schemaStatusMissingFieldsHelp;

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

  /// No description provided for @timeTidyBackupNote.
  ///
  /// In zh, this message translates to:
  /// **'修改前會先把原檔備份到 .vault_trip/backups/。'**
  String get timeTidyBackupNote;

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

  /// No description provided for @missingCoordsNote.
  ///
  /// In zh, this message translates to:
  /// **'座標會寫進筆記。'**
  String get missingCoordsNote;

  /// No description provided for @coordsNoFields.
  ///
  /// In zh, this message translates to:
  /// **'這份 schema 沒有經緯度欄位，無法寫入座標'**
  String get coordsNoFields;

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
  /// **'點地圖放上標記'**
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

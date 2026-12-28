// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get testBuildBanner => '測試版';

  @override
  String get navHome => '首頁';

  @override
  String get navItinerary => '行程導覽';

  @override
  String get navPlaces => '景點導覽';

  @override
  String get navShopping => '代購清單';

  @override
  String get navSettings => '設定';

  @override
  String get languageHeading => '語言';

  @override
  String get languageHelp => '只改畫面上的文字。筆記裡的欄位名稱（例如「出發：」）和 schema 不受影響。';

  @override
  String get languageSystem => '跟隨系統';

  @override
  String get languageZh => '繁體中文';

  @override
  String get languageEn => 'English';

  @override
  String get homeTitle => '首頁';

  @override
  String homeError(Object error) {
    return '發生錯誤：$error';
  }

  @override
  String homeFirstDay(String date, String weekday) {
    return '第一天 $date（$weekday）';
  }

  @override
  String get homeToday => '今天';

  @override
  String get homeTomorrow => '明天';

  @override
  String homeUnreadableTitle(int count) {
    return '$count 份筆記讀不出來，沒有顯示';
  }

  @override
  String homeUnreadableBody(String paths) {
    return '$paths\n請確認檔案是 UTF-8 編碼。';
  }

  @override
  String get homeNoNotes => '沒有找到行程筆記';

  @override
  String homeNotStarted(String which, String first, int left) {
    return '$which還沒出發，距離第一天（$first）還有 $left 天';
  }

  @override
  String homeTripEnded(String last) {
    return '行程已結束（最後一天是 $last）';
  }

  @override
  String homeNothingPlanned(String which) {
    return '$which沒有安排行程';
  }

  @override
  String get homeTodayInSentence => '今天';

  @override
  String get homeTomorrowInSentence => '明天';

  @override
  String weekdayShort(String day) {
    String _temp0 = intl.Intl.selectLogic(day, {
      '1': '一',
      '2': '二',
      '3': '三',
      '4': '四',
      '5': '五',
      '6': '六',
      'other': '日',
    });
    return '$_temp0';
  }

  @override
  String get welcomeTitle => '歡迎使用 Vault Trip';

  @override
  String get welcomeBody =>
      '先選一個旅途資料夾：可以是你的 Obsidian 旅途資料夾，也可以選一個空資料夾，填好日期就幫你建好新的旅途。';

  @override
  String get welcomePickFolder => '選擇旅途資料夾';
}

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

  @override
  String get reminderTitle => '待辦提醒';

  @override
  String get reminderBody =>
      '待辦寫了 ⏰ 時間，就在那個時間跳出通知。沒標 JST 的提醒依手機目前的時區計算，換時區會自動重排；在 Obsidian 改了待辦，要打開 app 才會更新通知。';

  @override
  String get reminderNoPermission => '沒有通知權限，無法開啟提醒。請到系統設定允許通知。';

  @override
  String get reminderExactOffTitle => '精確提醒未開啟';

  @override
  String get reminderExactOffBody =>
      '目前提醒可能會晚，螢幕關著時可能晚更久。允許「鬧鐘與提醒」後會準時，狀態列會多一個鬧鐘圖示。';

  @override
  String get reminderGoEnable => '前往開啟';

  @override
  String get reminderBatteryTitle => '電池最佳化';

  @override
  String get reminderBatteryBody => '部分手機的省電機制會延後或清掉提醒。把本 app 設成「不限制」比較可靠。';

  @override
  String get reminderGoSettings => '前往設定';

  @override
  String get diagLogBody => '記錄全部 log（含效能），出問題時用';

  @override
  String get diagPerfTitle => '效能';

  @override
  String get diagPerfBody => '只記效能相關紀錄，例如重新解析旅途資料夾花多久';

  @override
  String get diagNote =>
      '錯誤不用開開關，一律會記下來。紀錄存在 App 內部，不會寫進旅途資料夾；超過約 1 MB 會捨棄最舊的。';

  @override
  String get diagShare => '分享紀錄';

  @override
  String get diagEmpty => '目前沒有紀錄';

  @override
  String get diagClear => '清除紀錄';

  @override
  String get diagCleared => '已清除紀錄';

  @override
  String get schemaCreated => '已建立 schema.yml';

  @override
  String get schemaExists => '資料夾內已有 schema.yml，未覆蓋';

  @override
  String schemaCreateFailed(Object error) {
    return '無法建立 schema.yml：$error';
  }

  @override
  String get addFieldsTitle => '加入缺少的欄位';

  @override
  String addFieldsBody(String fields) {
    return '會在 schema.yml 的景點欄位加入：\n$fields\n\n只新增、放在「備註」之前，不動你改過的內容；加入前會先備份 schema.yml，既有的景點筆記不用改。';
  }

  @override
  String get commonCancel => '取消';

  @override
  String get commonAdd => '加入';

  @override
  String get addFieldsNone => '沒有需要加入的欄位';

  @override
  String addFieldsDone(String backup) {
    return '已加入，原檔備份在 $backup';
  }

  @override
  String addFieldsFailed(Object error) {
    return '無法加入欄位：$error';
  }

  @override
  String get settingsTitle => '設定';

  @override
  String get settingsTripData => '旅途資料';

  @override
  String get settingsVaultFolder => '旅途資料夾';

  @override
  String get accessLost => '資料夾的存取授權已失效（被撤銷，或資料夾被刪除、移走）。請重新選擇資料夾。';

  @override
  String get accessLegacy => '這是舊版設定的檔案路徑，新版不再要求「所有檔案存取」權限，請重新選擇資料夾。';

  @override
  String get settingsClearPath => '清除路徑設定';

  @override
  String get settingsSchemaHeading => '旅途 schema';

  @override
  String settingsSchemaLoadFailed(Object error) {
    return '無法載入 schema：$error';
  }

  @override
  String get settingsDisplay => '顯示';

  @override
  String get settingsAppearance => '外觀';

  @override
  String get settingsTimelineSize => '時間軸大小';

  @override
  String get settingsTimelineBody => '單日頁時間軸每小時的高度，會記住上次的選擇。單日頁右上角的「⋮」也能切換。';

  @override
  String get settingsReminders => '提醒';

  @override
  String get settingsUpdate => 'App 更新';

  @override
  String get settingsUpdateBody =>
      '啟動時會自動檢查 Google Play 有沒有新版。只有從 Google Play 安裝的版本才能更新。';

  @override
  String get settingsCheckUpdate => '檢查更新';

  @override
  String get settingsAi => 'AI 協作';

  @override
  String get settingsAdvanced => '進階';

  @override
  String get settingsBrowseNotes => '筆記瀏覽';

  @override
  String get settingsBrowseNotesBody => '瀏覽旅途資料夾裡的檔案，查看或複製原始 Markdown';

  @override
  String get aiGuideTitle => '給 AI 的規則';

  @override
  String get aiGuideFirst => '貼進 AI 專案的指示，設定一次就好';

  @override
  String get aiGuideOutdated => '規則有更新，請重新複製';

  @override
  String get aiGuideCurrent => '已複製過，目前是最新的';

  @override
  String get aiIndexTitle => '提供旅途總覽';

  @override
  String get aiIndexBody => '有哪些天、清單與待選行程，附上連結讓 AI 自己選';

  @override
  String get aiPasteTitle => '貼上 AI 的修改';

  @override
  String get aiPasteBody => '先在 AI 的對話裡複製回覆，看過差異再套用。用分享的也可以';

  @override
  String get themeSystem => '跟隨系統';

  @override
  String get themeLight => '淺色';

  @override
  String get themeDark => '深色';

  @override
  String get themeAmoled => '純黑';

  @override
  String get updateUnsupportedPlatform => '這個平台不支援 App 內更新';

  @override
  String get updateCheckFailed => '無法檢查更新。只有從 Google Play 安裝的版本才能用 App 內更新。';

  @override
  String get updateUpToDate => '已經是最新版';

  @override
  String get updateAvailable => '有新版本可以更新';

  @override
  String get updateAction => '更新';

  @override
  String get updateFailed => '更新失敗，請稍後再試';

  @override
  String get updateDownloaded => '新版本已下載完成';

  @override
  String get updateRestart => '重新啟動';

  @override
  String get updateInstallFailed => '安裝更新失敗，請稍後再試';

  @override
  String get searchHint => '搜尋行程、景點、待辦、筆記';

  @override
  String get searchClear => '清除';

  @override
  String get searchPrompt => '輸入關鍵字，多個關鍵字用空白分開';

  @override
  String get searchNoResults => '沒有找到符合的內容';

  @override
  String get searchCollapse => '收合';

  @override
  String get shareNoCoordinates => '取不到座標，請手動補上';

  @override
  String get shareAddPlace => '加入景點';

  @override
  String get shareUnsupported => '只支援 Google 地圖與 Tabelog 的分享';

  @override
  String get shareChooseFolderFirst => '請先選擇旅途資料夾';

  @override
  String get shareParsing => '解析中…';

  @override
  String get shareNoPlaceList => '還沒有景點清單，先建立一份';

  @override
  String get shareThisPlace => '這個地點';

  @override
  String get shareCreateList => '建立新清單';

  @override
  String get shareListNotFound => '找不到剛建立的清單';

  @override
  String get shareListName => '清單名稱';

  @override
  String get shareWhichFolder => '放在哪個資料夾';

  @override
  String get shareRootFolder => '（根目錄）';

  @override
  String get commonCreate => '建立';

  @override
  String get newTripDates => '出發日與回程日';

  @override
  String get newTripRateNotFound => '查不到匯率。可以自己填，或先留空，之後在設定裡再填';

  @override
  String get newTripNumberAboveZero => '請輸入大於 0 的數字';

  @override
  String get newTripPickDates => '先選日期';

  @override
  String get newTripAreaBadName => '區域的名稱不能當檔名';

  @override
  String get newTripCurrencyMissing => '幣別還沒填';

  @override
  String get newTripRateInvalid => '匯率不是有效的數字';

  @override
  String get newTripNameMissing => '旅途名稱還沒填';

  @override
  String get newTripNameBadName => '旅途名稱不能當檔名';

  @override
  String get newTripCreate => '建立旅途';

  @override
  String get newTripIntro => '這是空的資料夾。填好之後會幫你建立筆記，也可以在 Obsidian 裡改。';

  @override
  String get newTripDate => '日期';

  @override
  String get newTripPickRange => '選出發日與回程日';

  @override
  String get newTripAreas => '要去的區域（可不填）';

  @override
  String get newTripAreasHelp => '一區一份景點清單，之後也可以再加';

  @override
  String get newTripExpenseCurrency => '花費的幣別';

  @override
  String get newTripConvertTo => '換算成（和花費相同就不換算）';

  @override
  String get newTripItineraryNotes => '行程筆記';

  @override
  String get newTripOnePerDay => '一天一份';

  @override
  String get newTripOnePerDayHelp => '手機和電腦改不同天，不會互相衝突';

  @override
  String get newTripOneForTrip => '整趟一份';

  @override
  String get newTripOneForTripHelp => '在 Obsidian 可以一次看完';

  @override
  String get newTripName => '旅途名稱（當檔名）';

  @override
  String get newTripWillCreate => '會建立';

  @override
  String get newTripLoading => '載入中…';

  @override
  String get newTripSeeSample => '看看範例';

  @override
  String get newTripRetry => '再試一次';

  @override
  String get newTripUpdating => '更新中…';

  @override
  String get newTripFetchLatest => '抓最新';

  @override
  String get newTripOther => '其他';

  @override
  String get newTripCurrencyHint => '幣別（例如 英鎊，或代碼 GBP）';

  @override
  String searchShowAll(int count) {
    return '顯示全部 $count 筆';
  }

  @override
  String shareReadFailed(Object error) {
    return '無法讀取筆記：$error';
  }

  @override
  String shareWhichList(String place) {
    return '要把「$place」加到哪一份清單？';
  }

  @override
  String shareNearest(String distance) {
    return '最近 · $distance';
  }

  @override
  String shareCreateListFailed(Object error) {
    return '無法建立清單：$error';
  }

  @override
  String distanceMeters(int meters) {
    return '$meters 公尺';
  }

  @override
  String distanceKm(String km) {
    return '$km 公里';
  }

  @override
  String newTripMaxDays(int days) {
    return '最多 $days 天';
  }

  @override
  String newTripDayCount(int count) {
    return '（$count 天）';
  }

  @override
  String newTripWillCreateFiles(int count) {
    return '會建立 $count 個檔案';
  }

  @override
  String newTripRetryNote(String error) {
    return '$error\n再試一次會從沒建立的繼續，已經有的不會覆蓋。';
  }

  @override
  String newTripCreating(int done, String total) {
    return '建立中 $done／$total';
  }

  @override
  String newTripRateLabel(String from, String to) {
    return '1 $from = 幾 $to（空白先不換算）';
  }

  @override
  String get countdownBefore => '距離出發還有';

  @override
  String get countdownDays => '天';

  @override
  String get expenseAdd => '記一筆';

  @override
  String get expensePickDate => '選日期';

  @override
  String get todoWhichItinerary => '新增到哪一份行程？';

  @override
  String get todoSectionTitle => '待辦事項';

  @override
  String get todoEmpty => '還沒有待辦事項。';

  @override
  String get todoAdd => '新增待辦';

  @override
  String get discardTitle => '放棄修改？';

  @override
  String get discardKeepEditing => '繼續編輯';

  @override
  String get discardConfirm => '放棄';

  @override
  String get exportMenuTooltip => '匯出或提供給 AI';

  @override
  String get exportMenuAi => '提供給 AI';

  @override
  String get searchFabLabel => '搜尋';

  @override
  String get moreActions => '更多動作';

  @override
  String get viewSource => '查看原始檔';

  @override
  String get pathNotChosen => '未選擇';

  @override
  String get folderNoSchemaTitle => '沒有找到 schema.yml';

  @override
  String get folderCreateSchema => '建立 schema.yml';

  @override
  String get folderNotNow => '先不要';

  @override
  String get schemaStatusNoFolder => '尚未選擇旅途資料夾，目前使用內建 schema。';

  @override
  String get schemaStatusMissing => '資料夾內沒有 schema.yml，目前使用內建 schema。';

  @override
  String get schemaStatusCreate => '在資料夾建立 schema.yml';

  @override
  String get schemaEdit => '編輯 schema';

  @override
  String get timeTidyTitle => '整理時間寫法';

  @override
  String get selectAllNone => '全選／全不選';

  @override
  String get placesEmpty => '沒有找到景點筆記。\n請確保您的筆記符合景點清單模板的結構。';

  @override
  String get placesAll => '全部';

  @override
  String get placesFillCoordinates => '逐個補座標';

  @override
  String get missingCoordsTitle => '補上缺的座標';

  @override
  String get missingCoordsNoFields => '這份 schema 的景點沒有經緯度欄位，無法補座標。';

  @override
  String get missingCoordsAllDone => '所有景點都有座標了。';

  @override
  String get coordsPlaceChanged => '這個景點剛被改過，請回清單重新整理後再試';

  @override
  String get coordsFileChanged => '檔案剛被修改，請再試一次';

  @override
  String get mapPickerTitle => '在地圖上選位置';

  @override
  String get mapPickerHint => '拖動地圖，讓中央的圖釘對準位置';

  @override
  String get mapPickerUse => '使用這個位置';

  @override
  String get mapTapForDetails => '點這裡看詳情';

  @override
  String get mapTapToAddToDay => '點這裡加入當天';

  @override
  String get mapNoData => '無地圖資料';

  @override
  String get mapPlaceLocation => '景點位置';

  @override
  String get mapNoDataHere => '此區域無地圖資料';

  @override
  String get mapOpenGoogleFailed => '無法開啟 Google 地圖';

  @override
  String get mapOpenFailed => '無法開啟地圖';

  @override
  String get mapOpen => '開啟地圖';

  @override
  String get viewerCopied => '已複製 Markdown';

  @override
  String get viewerShare => '分享';

  @override
  String get viewerCopyMarkdown => '複製 Markdown';

  @override
  String get viewerShareText => '分享 Markdown 文字';

  @override
  String get viewerShareFile => '分享 .md 檔';

  @override
  String get markdownImage => '圖片';

  @override
  String get saveFailed => '儲存失敗';

  @override
  String get todoAddFailed => '新增待辦失敗';

  @override
  String get leaveReminderNeedsTime => '出門提醒需要項目有開始時間，這一天也要有日期';

  @override
  String get leaveReminderAddFailed => '新增出門提醒失敗';

  @override
  String get addFailed => '加入失敗';

  @override
  String get dayGone => '這一天已經不存在。';

  @override
  String get dayPrevious => '前一天';

  @override
  String get dayNext => '後一天';

  @override
  String get showModeTitle => '出示模式';

  @override
  String get dayExport => '匯出這一天';

  @override
  String get commonMore => '更多';

  @override
  String get dayPostpone => '順延後面的行程';

  @override
  String get dayWholeNote => '整份筆記';

  @override
  String get itemAdd => '新增項目';

  @override
  String get dayNoItems => '這一天還沒有項目。';

  @override
  String get commonDelete => '刪除';

  @override
  String get editBlockMode => '區塊編輯';

  @override
  String get editShowSource => '顯示原文';

  @override
  String get commonSave => '儲存';

  @override
  String get editCitePlace => '引用景點';

  @override
  String get editSortByTime => '依時間排序';

  @override
  String get editDayMarkdown => '這一天的行程（Markdown）';

  @override
  String get editBlockMarkdown => '這個區塊的內容（Markdown）';

  @override
  String get thisDay => '這一天';

  @override
  String get thisBlock => '這個區塊';

  @override
  String get editSetTime => '設定時間';

  @override
  String get editTimeOverlap => '與其他項目的時間重疊';

  @override
  String get editMoveUp => '上移';

  @override
  String get editMoveDown => '下移';

  @override
  String get editIndent => '縮排';

  @override
  String get editOutdent => '取消縮排';

  @override
  String get editChangePlace => '換景點';

  @override
  String get editItem => '項目';

  @override
  String get editKeptAsIs => '已原樣保留';

  @override
  String get editBlockDuplicated => '這個區塊在檔案裡出現多次，請到 Obsidian 修改';

  @override
  String get itemEdit => '編輯項目';

  @override
  String get itemChoosePlace => '選擇景點（選填）';

  @override
  String get itemClearPlace => '清除景點';

  @override
  String get itemTitle => '標題';

  @override
  String get itemTitleOptional => '標題（選填，留空就用景點名）';

  @override
  String get itemAllDay => '全日';

  @override
  String get itemNoTime => '不設定時間';

  @override
  String get itemNoEndTime => '結束時間未設定';

  @override
  String get itemNotes => '說明';

  @override
  String get itemNotesHelp => '一行一點；行首多打空白就是下一層；景點用「引用景點」插入';

  @override
  String get itemAddExpense => '記一筆花費';

  @override
  String get itemDelete => '刪除這個項目';

  @override
  String get tripExportAll => '匯出整份行程';

  @override
  String get todoEnableTitle => '啟用待辦事項';

  @override
  String get todoEnableBody => '旅途資料夾的 schema.yml 還沒有待辦區塊';

  @override
  String get commonEnable => '啟用';

  @override
  String get enableFailed => '啟用失敗';

  @override
  String get dayNew => '新增一天';

  @override
  String get dayDelete => '刪除這一天';

  @override
  String get dayNewWhich => '新增哪一天？';

  @override
  String get dayAddFailed => '無法新增';

  @override
  String get dayEmpty => '這一天沒有內容。';

  @override
  String get dayDeleteFailed => '無法刪除';

  @override
  String get wishlistTitle => '待選行程';

  @override
  String get itineraryExport => '匯出行程';

  @override
  String get listModeList => '清單模式';

  @override
  String get listModeCalendar => '月曆模式';

  @override
  String get itineraryEmpty => '沒有找到行程筆記。\n可以新增第一天，或確認筆記符合行程模板的結構。';

  @override
  String get itineraryUndated => '認不出日期的行程';

  @override
  String get itineraryWhole => '整份';

  @override
  String get itineraryNoItems => '還沒有項目';

  @override
  String get wishNew => '新增待選行程';

  @override
  String get commonSaving => '儲存中…';

  @override
  String get wishName => '名稱';

  @override
  String get wishArea => '區域（可不填）';

  @override
  String get wishAreaHelp => '有選景點時，會依景點所在的清單分區';

  @override
  String get wishNotes => '說明（可不填）';

  @override
  String get wishPlaces => '要去的點';

  @override
  String get commonRemove => '移除';

  @override
  String get wishTypePlace => '還沒建景點的直接打字';

  @override
  String get wishPickFromList => '從景點清單選';

  @override
  String get rescheduleLeaveKept => '，有出門提醒沒有刪掉，請自己確認';

  @override
  String get wishPickDayFailed => '就選這天失敗';

  @override
  String get rescheduleOriginalDay => '原本那天';

  @override
  String get rescheduleLeaveNotMoved => '，出門提醒沒有跟著改，請自己確認';

  @override
  String get moveDayFailed => '移到別天失敗';

  @override
  String get returnToWishlistFailed => '退回待選失敗';

  @override
  String get postponeNoUpcoming => '今天沒有還沒開始的項目';

  @override
  String get postponeNoTimed => '這一天沒有寫時間的項目';

  @override
  String get rescheduleLeaveNotChanged => '，有出門提醒沒有跟著改，請自己確認';

  @override
  String get postponeFailed => '順延失敗';

  @override
  String get shoppingCreateNoteFailed => '建立代購清單筆記失敗';

  @override
  String get shoppingNothingToMove => '行程筆記裡沒有可以搬的代購項目';

  @override
  String get moveFailed => '搬移失敗';

  @override
  String get shoppingMoveFromItinerary => '把行程筆記裡的代購搬進代購清單筆記';

  @override
  String get commonNew => '新增';

  @override
  String get shoppingByClient => '委託人';

  @override
  String get shoppingByPlace => '地點';

  @override
  String get shoppingByDate => '日期';

  @override
  String get shoppingUnboughtFirst => '未買優先';

  @override
  String get commonAll => '全部';

  @override
  String get shoppingUnbought => '未買';

  @override
  String get shoppingBought => '已買';

  @override
  String get shoppingUnreceived => '未收款';

  @override
  String get shoppingNoSection => '這個 schema 沒有代購區塊。';

  @override
  String get shoppingNoMatches => '沒有符合的代購項目。';

  @override
  String get shoppingSettle => '結算';

  @override
  String get shoppingReceivedUndo => '已收款（點一下改回未收）';

  @override
  String get shoppingUnreceivedMark => '未收款（點一下標記已收）';

  @override
  String get shoppingPickCandidate => '選一個候選景點開啟';

  @override
  String get settleRateUpdateFailed => '更新失敗，沿用原本的匯率';

  @override
  String get settleMarkTitle => '標為已收款？';

  @override
  String get settleMark => '標為已收款';

  @override
  String get settleMarked => '已標為已收款';

  @override
  String get settleNoBought => '沒有已買的項目。';

  @override
  String get settleFee => '手續費（%）';

  @override
  String get settleEnterNumber => '請輸入數字';

  @override
  String get settleShowRates => '列出匯率與手續費';

  @override
  String get settleShowRatesHelp => '關掉就只給合計與應付金額';

  @override
  String get settleShareContent => '分享的內容';

  @override
  String get settleNoneSelected => '還沒有勾選的項目。';

  @override
  String get settleInvalidNumbers => '匯率或手續費不是有效的數字。';

  @override
  String get settleReceivedMark => '收到錢了，把勾選的標為已收款';

  @override
  String get commonCopy => '複製';

  @override
  String get commonCopied => '已複製';

  @override
  String get settleNoActual => '沒填實付，不算進金額。點一下補上';

  @override
  String get settleReceived => '已收款';

  @override
  String get showModeEmpty => '這一天沒有可出示的資料。\n住宿、交通、引用的景點與航班會出現在這裡。';

  @override
  String get showModeFlights => '航班';

  @override
  String get showModeTapToZoom => '點一行可全螢幕放大';

  @override
  String get todoNothingToMigrate => '沒有可以搬入的核取項目';

  @override
  String get moveInFailed => '搬入失敗';

  @override
  String get leaveTimePassed => '這個出門時間已經過了，沒有加提醒';

  @override
  String get leaveReminderAdded => '已加入出門提醒待辦';

  @override
  String get wishChooseFolder => '選資料夾';

  @override
  String get wishOnlyUnscheduled => '只看還沒排的';

  @override
  String get wishAllScheduled => '待選行程都排進日子了。';

  @override
  String get wishScheduleToDay => '排進某天';

  @override
  String get expenseNoItem => '（未填品項）';

  @override
  String get expenseTotal => '合計';

  @override
  String get mapDayRoute => '整天路線';

  @override
  String get mapWalking => '步行';

  @override
  String get mapDriving => '開車';

  @override
  String get mapOpenDayRoute => '用 Google 地圖開整天路線';

  @override
  String get mapNextStopTransit => '到下一站（大眾運輸）';

  @override
  String get mapHotelTransit => '回今晚的飯店（大眾運輸）';

  @override
  String get placeNoCoords => '沒有座標';

  @override
  String get mapPickPoint => '選點';

  @override
  String get nearbyHelp => '還沒排進任何一天的景點，展開後也標在當天地圖上';

  @override
  String get pickDayNone => '還沒有可以加的日子（行程要有日期）';

  @override
  String get plansAdopt => '採用';

  @override
  String get dayOtherInfo => '其他資訊';

  @override
  String get dayStayTonight => '今晚住宿';

  @override
  String get dayStayPast => '（已過）';

  @override
  String get timelineList => '清單';

  @override
  String get timelineTimeline => '時間軸';

  @override
  String get commonEdit => '編輯';

  @override
  String get moreOperations => '更多操作';

  @override
  String get moveToOtherDay => '移到別天';

  @override
  String get returnToWishlist => '退回待選';

  @override
  String get postponeFromHere => '從這一項開始順延';

  @override
  String get pickThisDay => '就選這天，拿掉其他天的';

  @override
  String get navigateTransit => '導航（大眾運輸）';

  @override
  String get plansBackup => '備案';

  @override
  String get leaveReminder => '出門提醒';

  @override
  String get commonClose => '關閉';

  @override
  String get plansSwitchTo => '改用';

  @override
  String get todoShort => '待辦';

  @override
  String get transportToday => '今天的交通';

  @override
  String get transportDeparture => '出發';

  @override
  String get transportArrival => '抵達';

  @override
  String get leadSheetTitle => '出門前多久提醒？';

  @override
  String get expenseAmount => '金額';

  @override
  String get expenseItemOptional => '品項（選填）';

  @override
  String get calendarPrevMonth => '上個月';

  @override
  String get calendarToday => '回到今天';

  @override
  String get calendarNextMonth => '下個月';

  @override
  String get calendarTapHint => '點選日期查看當天行程';

  @override
  String get calendarNoItinerary => '這天沒有行程';

  @override
  String get moveDayLeaveDeleted => '出門提醒會刪除';

  @override
  String get newDayCreateFile => '建立新檔案';

  @override
  String get pickOneRemoveFrom => '從其他天拿掉：';

  @override
  String get pickOneLeaveDeleted => '出門提醒會一起刪除';

  @override
  String get pickOneNothingToRemove => '沒有要拿掉的';

  @override
  String get placePickerSearch => '搜尋景點、區塊或清單';

  @override
  String get placePickerNone => '旅途裡還沒有景點可以引用';

  @override
  String get placePickerNoMatch => '沒有符合的景點';

  @override
  String get placePickerListHint => '行程經過這份清單的任何景點都會提醒';

  @override
  String get postponePreselect => '寫了「時間暫定」的會先勾好，其他請自己勾';

  @override
  String get postponeCustom => '自訂';

  @override
  String get postponeNoneSelected => '沒有勾選要順延的';

  @override
  String get postponeHasBackup => '有備案';

  @override
  String get shopEditNoPlaceList => '旅途裡還沒有景點清單，沒辦法新增景點';

  @override
  String get shopEditWhichPlaceList => '加進哪一份景點清單？';

  @override
  String get shopEditWithNotes => '，連同底下的說明';

  @override
  String get shopEditDeleteTitle => '刪除這筆代購？';

  @override
  String get shopEditTitle => '編輯代購';

  @override
  String get shopAddTitle => '新增代購';

  @override
  String get shopItemName => '品名';

  @override
  String get shopClientHint => '委託人（沒寫就是自己的）';

  @override
  String get shopQuantity => '數量';

  @override
  String get shopBudget => '單項預算';

  @override
  String get shopActual => '單項實付';

  @override
  String get shopPlaceMulti => '地點（可加多個候選景點）';

  @override
  String get shopPickPlace => '選景點';

  @override
  String get placeAdd => '新增景點';

  @override
  String get shopPlannedDate => '預計購買日';

  @override
  String get shopDateUndecided => '還沒定哪天';

  @override
  String get shopClearDate => '清除日期';

  @override
  String get shopUrls => '參考網址（一行一個）';

  @override
  String get shopNote => '備註';

  @override
  String get shopImages => '圖片';

  @override
  String get shopImageGallery => '從相簿選';

  @override
  String get shopImageCamera => '拍照';

  @override
  String get shopImageRemove => '移除圖片';

  @override
  String shopImageFailed(int count) {
    return '$count 張圖片讀不出來，沒有加入';
  }

  @override
  String get shopImagePickFailed => '無法開啟相簿或相機';

  @override
  String get shopImageSaveFailed => '圖片沒有存成功，代購項目沒有變更';

  @override
  String get commonSelectAll => '全選';

  @override
  String get commonNoContent => '（沒有內容）';

  @override
  String get shopMigrateOldStyle => '舊寫法（沒有核取方塊）';

  @override
  String get timeStart => '開始';

  @override
  String get timeEnd => '結束';

  @override
  String get timeNotSet => '未設定';

  @override
  String get timeClearEnd => '清除結束時間';

  @override
  String get timeEndNextDay => '結束比開始早，會視為隔天結束';

  @override
  String get commonDone => '完成';

  @override
  String get todoPhoneZone => '手機時區';

  @override
  String get todoAddPhoneAlarm => '加到手機鬧鐘';

  @override
  String get alarmWithin24h => '鬧鐘只能設 24 小時內的時間';

  @override
  String get todoReminderNone => '提醒：沒有';

  @override
  String get todoClearReminder => '清除提醒';

  @override
  String get todoContent => '待辦內容';

  @override
  String get todoStartDate => '開始日';

  @override
  String get todoDueDate => '截止日';

  @override
  String get todoStartAfterDue => '開始日晚於截止日';

  @override
  String get todoMigrateDueNone => '替沒有日期的加上截止日：不加';

  @override
  String get todoMigrateNoDue => '不加截止日';

  @override
  String get expenseByCategory => '依分類';

  @override
  String get wishFolderTitle => '選待選行程的資料夾';

  @override
  String get wishFolderHelp => '一個檔案就是一個待選行程';

  @override
  String get wishFolderNone => '旅途裡沒有資料夾';

  @override
  String get wishChangeFolder => '換資料夾';

  @override
  String get wishReturnLeaveDeleted => '會一併刪除出門提醒';

  @override
  String get wishScheduleHelp => '原本的檔案不會改，那天只多一行連回它的連結';

  @override
  String get wishPickDay => '選一天';

  @override
  String get wishWhichPlaces => '要帶哪些點（有景點連結的，當天地圖與代購提醒才抓得到）';

  @override
  String get wishScheduleThisDay => '排進這一天';

  @override
  String get placeBadCoords => '認不出座標';

  @override
  String get placeDuplicate => '清單裡已經有這個地點';

  @override
  String get placeAddAnyway => '仍要新增';

  @override
  String get placeSaveAgain => '檔案剛被修改，請再按一次儲存';

  @override
  String get placeCoordsOrUrl => '座標或含座標的網址';

  @override
  String get placeEdit => '編輯景點';

  @override
  String get placeSection => '區塊';

  @override
  String get placeNameRequired => '名稱（必填）';

  @override
  String get placeNoUrl => '沒有提供網址';

  @override
  String get placeNoName => '無名稱';

  @override
  String get placeOpenUrl => '開啟網址';

  @override
  String get blockEmpty => '此區塊沒有內容。';

  @override
  String get cantRead => '無法讀取';

  @override
  String get aiApplyClipboardEmpty => '剪貼簿是空的。先在 AI 的對話裡複製回覆，再回來貼上。';

  @override
  String get aiApplyAllRemoved => '都移除了，沒有要套用的。';

  @override
  String get aiApplyWriting => '寫入中…';

  @override
  String get aiApplyNoneSelected => '沒有勾選要套用的';

  @override
  String get aiApplyTitle => '套用 AI 的修改';

  @override
  String get aiApplyRemoveFromList => '從清單移除（不會刪筆記）';

  @override
  String get aiApplyNoChange => '沒有變動';

  @override
  String get aiApplyPutIn => '放進';

  @override
  String get aiApplyCategory => '類別';

  @override
  String get aiApplyCreateNote => '建立新筆記';

  @override
  String get aiApplyNewFileName => '新筆記的檔名';

  @override
  String get aiApplyUndoAll => '全部復原';

  @override
  String get aiApplyUndo => '復原';

  @override
  String get aiApplyChangedRecheck => '筆記剛被修改，什麼都還沒寫入。下面是最新的差異，請重新看一次。';

  @override
  String get aiProvideLoading => '讀取中…';

  @override
  String get aiProvideStayFlightTransport => '附上當天的住宿、航班與交通';

  @override
  String get aiProvidePlaceDetails => '附上引用景點的地址與備註';

  @override
  String get aiProvideHideCodesNote =>
      '只會隱藏有寫欄位名稱的代碼，寫在其他文字裡的不會，送出前請看一下。送出後由對方的 app 處理。';

  @override
  String get aiProvideLongUseFile => '內容較長，建議用「分享檔案」或「下載檔案」';

  @override
  String get aiProvideCopiedPaste => '已複製，回到 AI 貼上';

  @override
  String get aiProvideShareFile => '分享檔案';

  @override
  String get commonSelectNone => '全不選';

  @override
  String get exportOnlyThisTrip => '只這份行程';

  @override
  String get exportRestoreDefaults => '還原預設';

  @override
  String get exportTime => '時間';

  @override
  String get exportBackupFlights => '備案班次';

  @override
  String get exportOtherBlocks => '其他區塊';

  @override
  String get exportOtherBlocksHelp => '航班、交通、住宿、備註中寫到這一天的部分';

  @override
  String get exportConfirmCodes => '訂房代碼等確認碼';

  @override
  String get exportExpenses => '花費';

  @override
  String get exportAllItemsAtEnd => '全部項目放在最後';

  @override
  String get exportItemsPlannedToday => '預計這天買的項目';

  @override
  String get exportShoppingAmounts => '代購金額（預算、實付）';

  @override
  String get exportPlaceAddress => '景點附地址與地圖連結';

  @override
  String get exportAllPlans => '列出全部方案';

  @override
  String get exportAllPlansHelp => '關閉時，已採用方案以外的方案不輸出';

  @override
  String get exportPickOneDay => '請至少選一天。';

  @override
  String get schemaEditorChanged => 'schema.yml 剛被其他程式改過，請回上一頁重新進入再試';

  @override
  String get schemaEditSectionTitle => '區塊標題';

  @override
  String get schemaEditTitleBlank => '標題不可以空白';

  @override
  String get schemaEditSectionDup => '已經有同名的區塊';

  @override
  String get schemaEditRenameSectionHelp => '改名後，既有筆記裡的標題可以一起改。';

  @override
  String get schemaEditFieldLabel => '欄位標籤';

  @override
  String get schemaEditFieldDup => '已經有同名的欄位';

  @override
  String get schemaEditRenameFieldHelp => '只改標籤；改名後，既有筆記裡的欄位行可以一起改。';

  @override
  String get schemaEditorNone => '目前沒有可以編輯的 schema.yml。請先在設定頁建立，或修正檔案內容。';

  @override
  String get schemaEditDayItems => '單日項目';

  @override
  String get schemaEditTimeSeparator => '行首時間的分隔符號';

  @override
  String get schemaEditTidyTitle => '整理既有行程的時間寫法';

  @override
  String get schemaEditRate => '花費的匯率';

  @override
  String get schemaEditNoRate => '沒有設定匯率，不換算';

  @override
  String get schemaEditNewNoteLocation => '新筆記的位置';

  @override
  String get schemaEditNoLocation => '沒有設定，依現有的筆記判斷';

  @override
  String get schemaEditTopLevel => '最上層';

  @override
  String get schemaEditItinerarySections => '行程筆記的區塊';

  @override
  String get schemaEditPlaceSections => '景點清單的區塊';

  @override
  String get schemaEditPlaceFields => '景點項目的欄位';

  @override
  String get schemaEditorIntro => '區塊標題與欄位標籤可以改名（點一下）；其他設定目前只能查看，之後會陸續開放編輯。';

  @override
  String get schemaTypeItemList => '項目清單';

  @override
  String get schemaTypeFreeText => '自由文字';

  @override
  String get schemaEditFolder => '資料夾';

  @override
  String get schemaEditFolderCreated => '還不存在的，第一次新增時會建立';

  @override
  String get schemaEditFolderBlank => '空白是最上層；還不存在的，第一次新增時會建立';

  @override
  String get schemaEditAffectsNew => '只影響之後新增的，現有的筆記不會搬動。';

  @override
  String get schemaEditUpdateFromNet => '從網路更新';

  @override
  String get schemaEditCurrencyCode => '幣別代碼';

  @override
  String get schemaEditConvertTo => '換算成';

  @override
  String get schemaEditUpdateRate => '更新匯率';

  @override
  String get schemaEditCustomKeepSpaces => '自訂（前後空白會保留）';

  @override
  String get schemaEditAffectsNewTimes => '只影響之後新寫入的時間；已有的時間不會被改動。';

  @override
  String get migrateCheckFailed => 'schema 已更新，但無法檢查既有筆記';

  @override
  String get migrateFailed => '遷移失敗';

  @override
  String get migrateTitle => '讓既有筆記跟上新的 schema？';

  @override
  String get migrateAffects => 'schema 的改動會影響既有筆記';

  @override
  String get migrateBody => '筆記裡還是舊的寫法，不改的話 App 會認不得。要一起改成：';

  @override
  String get migrateOnlyLabels => '只改標題或標籤那幾個字；改之前會先備份原檔。';

  @override
  String get migrateManual => '需要自己處理：';

  @override
  String get commonLater => '稍後';

  @override
  String get commonGotIt => '知道了';

  @override
  String get migrateAction => '遷移';

  @override
  String get timeTidyFailed => '整理失敗';

  @override
  String get timeTidyAskTitle => '整理既有行程的時間？';

  @override
  String get timeTidyPreview => '預覽並整理';

  @override
  String homeExpenseToday(String amount) {
    return '今天 $amount';
  }

  @override
  String homeExpenseTrip(String amount) {
    return '旅途合計 $amount';
  }

  @override
  String homeShoppingAllBought(int count) {
    return '全部買好了（$count 項）';
  }

  @override
  String homeShoppingLeft(int left, int bought, int total) {
    return '還剩 $left 項沒買，已買 $bought／$total';
  }

  @override
  String todoDoneCount(int count) {
    return '已完成（$count）';
  }

  @override
  String homeTodoShowRecent(int count) {
    return '只顯示最近 $count 筆';
  }

  @override
  String homeTodoMoreShowAll(int count) {
    return '還有 $count 筆，顯示全部';
  }

  @override
  String dayTimelineZoom(String level) {
    return '時間軸：$level';
  }

  @override
  String editOverlapCount(int count) {
    return '有 $count 組時間重疊';
  }

  @override
  String cantReadWithError(Object error) {
    return '無法讀取：$error';
  }

  @override
  String editDeleteWithChildren(int count) {
    return '刪除這個項目與它的 $count 個子項目？';
  }

  @override
  String shoppingBoughtOf(int bought, int total) {
    return '已買 $bought／$total';
  }

  @override
  String todoMoveInCount(int count) {
    return '從其他區塊搬入（$count）';
  }

  @override
  String todoEnabledBackup(String backup) {
    return '已啟用待辦事項，原檔備份在 $backup';
  }

  @override
  String dayDeleted(String title) {
    return '已刪除「$title」';
  }

  @override
  String dayDeleteQuestion(String title) {
    return '刪除「$title」？';
  }

  @override
  String dayDeleteLines(int count) {
    return '會一併刪除底下 $count 行內容，無法復原。';
  }

  @override
  String itineraryDayCount(int count) {
    return '共 $count 天行程';
  }

  @override
  String dayAlreadyExists(String date) {
    return '已經有 $date 了';
  }

  @override
  String wishSaveFailed(Object error) {
    return '沒有存成：$error';
  }

  @override
  String shoppingMoved(int count, String target, String backup) {
    return '已搬 $count 項到 $target，原檔備份在 $backup';
  }

  @override
  String todoMoved(int count, String backup) {
    return '已搬入 $count 項待辦，原檔備份在 $backup';
  }

  @override
  String postponed(int count, int minutes, String suffix) {
    return '已把 $count 項延後 $minutes 分鐘$suffix';
  }

  @override
  String movedTo(String to, String suffix) {
    return '已移到 $to$suffix';
  }

  @override
  String movedCopyKept(String to, String from) {
    return '已加進 $to，但 $from 的那一份沒拿掉，現在兩天都有';
  }

  @override
  String wishCopyKept(String to, String from) {
    return '已加進 $to，但 $from 的那一份沒拿掉，現在兩邊都有';
  }

  @override
  String pickOneRemoved(String days, String suffix) {
    return '已從 $days 拿掉$suffix';
  }

  @override
  String pickOneNoMatch(String mark) {
    return '別天沒有同樣寫了「$mark」的這一項';
  }

  @override
  String shoppingBudgetAmount(String amount) {
    return '預算 $amount';
  }

  @override
  String shoppingReceivableAmount(String amount) {
    return '應收 $amount';
  }

  @override
  String shoppingCollectedAmount(String amount) {
    return '已收 $amount';
  }

  @override
  String shoppingPaidAmount(String amount) {
    return '實付 $amount';
  }

  @override
  String shoppingOpenPlace(String name) {
    return '開啟景點：$name';
  }

  @override
  String settleTitle(String client) {
    return '和$client結算';
  }

  @override
  String settleNotBought(int count) {
    return '還有 $count 項沒買，不列入。';
  }

  @override
  String settleShareTitle(String client) {
    return '$client的代購';
  }

  @override
  String settleMarkBody(int count) {
    return '勾選的 $count 項會在筆記裡寫上「已收款：是」。';
  }

  @override
  String wishChangeFailed(Object error) {
    return '沒有換成：$error';
  }

  @override
  String wishAdded(String path) {
    return '已新增 $path';
  }

  @override
  String wishScheduled(String title, String date) {
    return '已把「$title」排進 $date';
  }

  @override
  String wishPointCount(int count) {
    return '$count 個點';
  }

  @override
  String wishScheduledOn(String dates) {
    return '已排 $dates';
  }

  @override
  String placeAdded(String name) {
    return '已新增「$name」';
  }

  @override
  String cantSave(Object error) {
    return '無法儲存：$error';
  }

  @override
  String placeOpenUrlFailed(String url) {
    return '無法開啟網址: $url';
  }

  @override
  String placeDeleteQuestion(String name) {
    return '刪除「$name」？';
  }

  @override
  String placesNoCoordsCount(int count) {
    return '沒座標 ($count)';
  }

  @override
  String placesTotalCount(int count) {
    return '共 $count 個景點';
  }

  @override
  String coordsSaved(String name) {
    return '已把座標寫進「$name」';
  }

  @override
  String coordsSaveFailed(Object error) {
    return '無法寫入座標：$error';
  }

  @override
  String shareFailed(Object error) {
    return '分享失敗：$error';
  }

  @override
  String folderReadFailed(Object error) {
    return '無法讀取資料夾：$error';
  }

  @override
  String aiProvideCharCount(int count) {
    return '$count 字';
  }

  @override
  String aiProvideHideCodes(int count) {
    return '隱藏訂房代碼（$count 處）';
  }

  @override
  String aiProvideHideClients(int count) {
    return '隱藏委託人（$count 處）';
  }

  @override
  String aiApplyWarned(int count) {
    return '勾選的有 $count 段有警告，套用前請先看過';
  }

  @override
  String aiApplyCount(int count) {
    return '套用 $count 段';
  }

  @override
  String aiApplied(int count) {
    return '已套用 $count 段';
  }

  @override
  String aiRemovedCount(int count) {
    return '已移除 $count 段';
  }

  @override
  String aiRemovedTitle(String title) {
    return '已從清單移除「$title」';
  }

  @override
  String aiUnchangedLines(int count) {
    return '…$count 行沒有變動';
  }

  @override
  String aiNotWritten(Object error) {
    return '沒有寫入：$error';
  }

  @override
  String exportPickDates(int picked, int total) {
    return '選擇日期（$picked / $total 天）';
  }

  @override
  String exportPdfFailed(Object error) {
    return '產生 PDF 失敗：$error';
  }

  @override
  String schemaUpdatedBackup(String backup) {
    return '已更新 schema.yml，原檔備份在 $backup';
  }

  @override
  String schemaWriteFailed(Object error) {
    return '無法寫入 schema.yml：$error';
  }

  @override
  String schemaRateLabel(String from, String to) {
    return '1 $from = 幾 $to';
  }

  @override
  String migrateWillChange(int count) {
    return '會修改 $count 份筆記：';
  }

  @override
  String timeTidyNothing(String standard) {
    return '沒有需要整理的時間：都已是 $standard';
  }

  @override
  String timeTidyAskBody(int count) {
    return '既有行程有 $count 行時間的寫法和標準格式不同。要現在預覽並整理嗎？（可以略過，之後從編輯器也能整理）';
  }

  @override
  String expenseAddKeyword(String keyword) {
    return '記一筆$keyword';
  }

  @override
  String expenseTodayKeyword(String keyword) {
    return '今日$keyword';
  }

  @override
  String tripExpenseTotal(String keyword) {
    return '旅途$keyword合計';
  }

  @override
  String mapMissingCount(int count) {
    return '$count 個景點沒有座標';
  }

  @override
  String mapDayMap(int count) {
    return '當天地圖（$count 個景點）';
  }

  @override
  String mapStopsRange(int from, int to) {
    return '第 $from–$to 站';
  }

  @override
  String mapTransitLegs(int count) {
    return '一段一段看大眾運輸（$count 段）';
  }

  @override
  String nearbyTitle(int count) {
    return '這附近還有（$count）';
  }

  @override
  String nearbyFrom(String name, String distance) {
    return '離$name$distance';
  }

  @override
  String plansItemCount(int count) {
    return '$count 項';
  }

  @override
  String dayShoppingPassBy(int count) {
    return '這天會經過、有要買的（$count）';
  }

  @override
  String stayCheckIn(String when) {
    return '入住 $when';
  }

  @override
  String stayCheckOut(String when) {
    return '退房 $when';
  }

  @override
  String stayConfirmation(String code) {
    return '訂房代碼 $code';
  }

  @override
  String transportConfirmation(String code) {
    return '訂位代號 $code';
  }

  @override
  String transportSeat(String seat) {
    return '座位 $seat';
  }

  @override
  String transportLuggage(String luggage) {
    return '行李 $luggage';
  }

  @override
  String plansCount(int count) {
    return '$count 個方案';
  }

  @override
  String planAdopted(String id) {
    return 'Plan $id 已採用';
  }

  @override
  String timelinePlaceLabel(String name) {
    return '景點：$name';
  }

  @override
  String newDayTitle(String date) {
    return '新增 $date';
  }

  @override
  String newDayAddTo(String title) {
    return '加進 $title';
  }

  @override
  String pickOneTitle(String title) {
    return '就選這天：$title';
  }

  @override
  String summaryDetailLines(int count) {
    return '說明 $count 行';
  }

  @override
  String pickOneExpenses(int count) {
    return '有 $count 筆花費，拿掉後不算進旅途合計';
  }

  @override
  String pickOneRemoveCount(int count) {
    return '拿掉其他天的 $count 項';
  }

  @override
  String placePickerLoadFailed(Object error) {
    return '讀取景點失敗：$error';
  }

  @override
  String placePickerWholeArea(String name) {
    return '整個區域：$name';
  }

  @override
  String postponeTitle(String date) {
    return '順延 $date';
  }

  @override
  String postponeMinutesShort(int minutes) {
    return '$minutes 分';
  }

  @override
  String postponeLess(int minutes) {
    return '少 $minutes 分鐘';
  }

  @override
  String postponeMore(int minutes) {
    return '多 $minutes 分鐘';
  }

  @override
  String postponeCount(int count) {
    return '順延 $count 項';
  }

  @override
  String shopEditSaveClient(String name) {
    return '把「$name」存進委託人名單';
  }

  @override
  String shopMigrateInto(String target) {
    return '搬進「$target」';
  }

  @override
  String moveInCount(int count) {
    return '搬入（$count）';
  }

  @override
  String moveFrom(String title) {
    return '從 $title';
  }

  @override
  String todoMigrateInto(String heading) {
    return '搬入「$heading」';
  }

  @override
  String todoWithChildren(int count) {
    return '含 $count 個子項目';
  }

  @override
  String todoReminderAt(String when) {
    return '提醒：$when';
  }

  @override
  String todoDeleteWithChildren(int count) {
    return '刪除這個待辦與它的 $count 個子項目？';
  }

  @override
  String wishReturnTitle(String title) {
    return '退回待選：$title';
  }

  @override
  String wishReturnExisting(String path) {
    return '已經有：$path';
  }

  @override
  String wishReturnNewFile(String path) {
    return '建立新檔案：$path';
  }

  @override
  String wishReturnAppendNotes(int count) {
    return '把說明補到檔案最後（$count 行）';
  }

  @override
  String wishReturnNotesDeleted(int count) {
    return '這 $count 行會跟著刪掉（原檔有備份）';
  }

  @override
  String wishReturnExpenses(int count) {
    return '有 $count 筆花費，退回後不算進旅途合計';
  }

  @override
  String wishScheduleTitle(String title) {
    return '排進某天：$title';
  }

  @override
  String moveDayTitle(String title) {
    return '移到別天：$title';
  }

  @override
  String moveDayKeepTime(String time) {
    return '保留時間 $time';
  }

  @override
  String summaryExpenseCount(int count) {
    return '花費 $count 筆';
  }

  @override
  String placeShoppingTitle(int count) {
    return '要買的代購（$count）';
  }

  @override
  String placesCountShort(int count) {
    return '$count 個景點';
  }

  @override
  String mapPlaceN(int n) {
    return '景點 $n';
  }

  @override
  String wikiNoteNotFound(String name) {
    return '找不到筆記：$name';
  }

  @override
  String wikiPlaceNotFound(String name) {
    return '找不到「$name」的景點資料';
  }

  @override
  String imageLoadFailed(String name) {
    return '$name（載入失敗）';
  }

  @override
  String imageTapToLoad(String name, String host) {
    return '$name（點一下從 $host 載入）';
  }

  @override
  String imageNotFound(String name) {
    return '找不到圖片：$name';
  }

  @override
  String get imageOpenFull => '放大圖片';

  @override
  String imageViewerCount(int index, int total) {
    return '$index／$total';
  }

  @override
  String openFailed(String url) {
    return '無法開啟：$url';
  }

  @override
  String folderTripCreated(int count) {
    return '旅途建好了，共 $count 個檔案';
  }

  @override
  String folderCreateFilesFailed(Object error) {
    return '無法建立檔案：$error';
  }

  @override
  String folderFilesCreated(int count) {
    return '已建立 $count 個檔案';
  }

  @override
  String timeTidyCount(int count) {
    return '整理（$count 行）';
  }

  @override
  String dateWithWeekday(String date, String weekday) {
    return '$date（$weekday）';
  }

  @override
  String closedOn(String name, String weekday) {
    return '$name週$weekday公休';
  }

  @override
  String stayCancelDeadline(String name) {
    return '住宿取消期限：$name';
  }

  @override
  String get notifyChannelDescription => '行程待辦事項的提醒';

  @override
  String get widgetExpiredHeader => '行程已過期';

  @override
  String get widgetExpiredTitle => '開啟 app 更新行程';

  @override
  String widgetTodayLabel(String date) {
    return '今天 $date';
  }

  @override
  String get widgetNothingPlanned => '今天沒有安排行程';

  @override
  String get widgetNothingMore => '今天沒有更多行程';

  @override
  String get widgetNext => '下一個';

  @override
  String get widgetOngoing => '進行中';

  @override
  String errRateNotFound(String from, String to) {
    return '查不到 $from → $to 的匯率，請確認幣別代碼';
  }

  @override
  String errRateBadStatus(int code) {
    return '匯率服務回應異常（$code）';
  }

  @override
  String get errRateUnreadable => '看不懂匯率服務的回應';

  @override
  String get errRateTimeout => '連線逾時，沿用原本的匯率';

  @override
  String get errRateOffline => '連不上匯率服務（可能沒有網路），沿用原本的匯率';

  @override
  String get errRateUnreachable => '連不上匯率服務，沿用原本的匯率';

  @override
  String get errListNameRequired => '清單名稱必填';

  @override
  String get errListNameChars => '清單名稱不可包含 \\ / : * ? \" < > | 或換行';

  @override
  String errNoteExists(String title) {
    return '已經有「$title」這份筆記';
  }

  @override
  String errNotPlaceSection(String heading) {
    return '「$heading」不是放景點的區塊';
  }

  @override
  String errSectionNotFound(String heading) {
    return '找不到區塊「$heading」';
  }

  @override
  String get errUnfinishedSave => '這個檔案上次沒有存完，請再試一次';

  @override
  String errPrepareSave(String error) {
    return '無法準備存檔：$error';
  }

  @override
  String errNotUtf8(String error) {
    return '不是有效的 UTF-8 文字檔：$error';
  }

  @override
  String get errNotesHaveHeadings => '說明裡有單日或景點的標題，會被認成行程或景點清單';

  @override
  String get errRatePositive => '匯率必須是大於 0 的數字';

  @override
  String get errTextControlChars => '文字不可以包含換行或控制字元';

  @override
  String errSchemaReloadFailed(String error) {
    return '改完的 schema.yml 無法載入：$error';
  }

  @override
  String errSchemaLoadFailed(String error) {
    return 'schema.yml 無法載入：$error';
  }

  @override
  String get errNoSchemaFile => '旅途資料夾沒有 schema.yml';

  @override
  String get errSchemaChangedElsewhere => 'schema.yml 已經被其他程式改過，請確認後再改一次';

  @override
  String get errSchemaHasTodo => 'schema.yml 已經有待辦區塊';

  @override
  String originalLabel(String value) {
    return '原本：$value';
  }

  @override
  String aiApplyNothingFound(String mark) {
    return '找不到 AI 的修改。\n請複製「$mark」開頭到「$mark end」的內容，複製整則回覆也可以。';
  }

  @override
  String aiApplySemantic(String title) {
    return '套用 $title';
  }

  @override
  String aiApplyNewList(String name) {
    return '建立新清單：$name';
  }

  @override
  String get commonNone => '沒有';

  @override
  String get listSeparator => '、';

  @override
  String aiApplyInterrupted(String error, String written, String remaining) {
    return '寫到一半失敗：$error\n已寫入：$written\n還沒寫入：$remaining';
  }

  @override
  String aiApplyBackupAt(String path) {
    return '原檔備份在 $path';
  }

  @override
  String aiLinkUnknown(String value) {
    return '看不懂：$value';
  }

  @override
  String aiLinkMissing(String value) {
    return '找不到：$value';
  }

  @override
  String get aiShareSubject => '旅途資料';

  @override
  String get exportShareSubject => '行程';

  @override
  String get errFileJustChanged => '檔案剛被修改，請再試一次';

  @override
  String errWithReason(String what, String error) {
    return '$what：$error';
  }

  @override
  String get errStaleReloaded => '內容剛在別處改過，已重新載入，請再試一次。還是不行就到 Obsidian 修改';

  @override
  String get errSectionNotEditable =>
      '這個區塊無法在此修改：內容已變更。請回行程頁下拉重新整理，或到 Obsidian 修改';

  @override
  String get errDayNotEditable => '這一天無法在此修改：內容已變更。請回行程頁下拉重新整理，或到 Obsidian 修改';

  @override
  String get errPlaceNotEditable =>
      '這個景點無法在此修改：內容已變更，或由兩段合併顯示。請回清單重新整理，或到 Obsidian 修改';

  @override
  String get errNoDayDate =>
      '單日標題沒有年月日欄位，無法使用月曆與新增單日。可在 schema.yml 的 day_item.roles.date 指定';

  @override
  String editEmpty(String what) {
    return '$what還沒有內容。\n按「新增項目」或「引用景點」開始。';
  }

  @override
  String get itemDeleteTitle => '刪除這個項目？';

  @override
  String itemDeleteWithChildren(int n) {
    return '刪除這個項目與它的 $n 個子項目？';
  }

  @override
  String editNamed(String name) {
    return '編輯 $name';
  }

  @override
  String moreNamed(String name) {
    return '更多 $name';
  }

  @override
  String dayPageNamed(String name) {
    return '單日頁 $name';
  }

  @override
  String boughtOfFull(int bought, int total) {
    return '已買 $bought／$total';
  }

  @override
  String get todoEnableMessage =>
      '會在旅途資料夾的 schema.yml 加入「✅ 待辦事項」區塊（只加兩行，其餘不動）。修改前會先把原檔備份到 .vault_trip/backups/ 底下。';

  @override
  String get timesUnsorted => '時間沒有依順序排列';

  @override
  String timesOverlap(int n) {
    return '$n 組時間重疊';
  }

  @override
  String get wishNameHint => '川越一日';

  @override
  String willSaveAs(String path) {
    return '存成 $path';
  }

  @override
  String pickOnePartly(String done, String left) {
    return '已從 $done 拿掉，但 $left 還在，請再試一次';
  }

  @override
  String returnedToWishlist(String name) {
    return '已退回待選：$name';
  }

  @override
  String get errSaveFailed => '儲存失敗';

  @override
  String get errRosterFailed => '存進名單失敗';

  @override
  String shoppingGroupMoney(String receivable, String collected) {
    return '應收 $receivable　已收 $collected';
  }

  @override
  String get rateLatest => '最新';

  @override
  String settleRateFetched(String date) {
    return '$date 的匯率，只用在這次結算';
  }

  @override
  String settleRateLabel(String from, String to) {
    return '1 $from = 幾 $to（空白不換算）';
  }

  @override
  String settleFixedFee(String unit) {
    return '固定手續費（$unit）';
  }

  @override
  String get phoneAlarmAdded => '已送給手機的時鐘 app，請在時鐘確認鬧鐘';

  @override
  String get phoneAlarmOutOfRange => '鬧鐘只能設 24 小時內的時間';

  @override
  String get phoneAlarmUnavailable => '找不到可以設鬧鐘的時鐘 app';

  @override
  String wishNoFolder(String folder) {
    return '還沒有待選行程的資料夾。\n可以直接新增，會建立「$folder」；\n或選一個現有的資料夾，一個檔案就是一個待選行程。';
  }

  @override
  String wishFolderEmpty(String folder) {
    return '「$folder」裡沒有待選行程。\n可以直接新增，或換一個資料夾。';
  }

  @override
  String placeSaved(String name) {
    return '已儲存「$name」';
  }

  @override
  String placeRenameTitle(String from, String to) {
    return '把「$from」改名為「$to」？';
  }

  @override
  String placeRenameAsk(int files, int links) {
    return '會一起更新 $files 份筆記裡的 $links 個連結，原檔會先備份。';
  }

  @override
  String get placeRenameConfirm => '改名並更新連結';

  @override
  String get placeRenameFailedTitle => '有些連結沒有更新';

  @override
  String placeRenameFailed(String paths) {
    return '景點已經改名，但這些筆記沒有改成，裡面的連結要自己改：\n$paths';
  }

  @override
  String errPlaceRenameTaken(String name) {
    return '清單裡已經有「$name」，連結會分不出是哪一個，請換個名稱';
  }

  @override
  String get filterAll => '全部';

  @override
  String get filterReserved => '已預約';

  @override
  String get filterUnreserved => '未預約';

  @override
  String get filterNoCoordinates => '沒座標';

  @override
  String budgetOf(String amount) {
    return '預算 $amount';
  }

  @override
  String budgetTotal(String total, String reserved, String unreserved) {
    return '預算合計 $total（已預約 $reserved，未預約 $unreserved）';
  }

  @override
  String missingCoordsIntro(int n) {
    return '$n 個景點沒有座標。點一個，在地圖上點選位置，座標會寫進筆記。';
  }

  @override
  String get errNoLatLngField => '這份 schema 沒有經緯度欄位，無法寫入座標';

  @override
  String newTripRateOf(String date) {
    return '$date 的匯率';
  }

  @override
  String get newTripAreasHint => '東京、箱根';

  @override
  String get newTripNameHint => '東京冬遊';

  @override
  String newTripFileNames(String first, String last, int n) {
    return '$first … $last（$n 份）';
  }

  @override
  String get schemaEditIntro =>
      '修改只會動 schema.yml 裡對應的那個值，註解與排版不變；存檔前會先把原檔備份在 .vault_trip/backups/。';

  @override
  String schemaEditTimeExample(String range) {
    return '新寫入的時間範圍：$range';
  }

  @override
  String schemaEditTidyBody(String separator) {
    return '統一成 HH:mm（24 小時制），範圍用「$separator」；先預覽、逐行勾選，修改前備份原檔';
  }

  @override
  String schemaEditRateValue(String rate) {
    return '$rate（固定匯率，只求大概）';
  }

  @override
  String get fieldTypeText => '文字';

  @override
  String get fieldTypeLink => '連結';

  @override
  String get fieldTypeLatLng => '經緯度';

  @override
  String get fieldTypeNumber => '數字';

  @override
  String get fieldTypeCheckbox => '核取方塊';

  @override
  String get folderKindItinerary => '行程';

  @override
  String get folderKindPlaces => '景點清單';

  @override
  String get folderKindWishlist => '待選行程';

  @override
  String schemaEditFolderTitle(String kind) {
    return '新的$kind放哪裡';
  }

  @override
  String schemaEditRateFetched(String date, String from, String to) {
    return '已填入 $date 的匯率（$from → $to），確認後按「儲存」才會寫入';
  }

  @override
  String migrateUnreadable(String names) {
    return '這些筆記讀不出來，沒有檢查：$names';
  }

  @override
  String migrateFailedSuffix(int n, String error) {
    return '；$n 份筆記寫入失敗（$error）';
  }

  @override
  String migrateDone(int n, String path) {
    return '已更新 $n 份筆記，原檔備份在 $path';
  }

  @override
  String renameSection(String from, String to) {
    return '區塊標題：$from → $to';
  }

  @override
  String renameField(String from, String to) {
    return '景點欄位：$from → $to';
  }

  @override
  String migrateHeadings(int n) {
    return '標題 $n 處';
  }

  @override
  String migrateFields(int n) {
    return '欄位 $n 行';
  }

  @override
  String titleWithDetail(String title, String detail) {
    return '$title（$detail）';
  }

  @override
  String timeTidyStandard(String separator) {
    return 'HH:mm（24 小時制），範圍用「$separator」';
  }

  @override
  String timeTidyFailedSuffix(int n, String error) {
    return '；$n 份行程寫入失敗（$error）';
  }

  @override
  String timeTidyDone(int lines, int files, String path) {
    return '已整理 $lines 行（$files 份行程），原檔備份在 $path';
  }

  @override
  String viewerReadFailed(String error) {
    return '讀取檔案失敗:\n$error';
  }

  @override
  String expensePickDateFor(String keyword) {
    return '選擇要記$keyword的日期';
  }

  @override
  String get todoCurrent => '進行中';

  @override
  String get todoUpcoming => '還沒到';

  @override
  String get todoUndated => '沒有日期';

  @override
  String get distanceUnder100 => '不到 100 公尺';

  @override
  String distanceAboutM(int n) {
    return '約 $n 公尺';
  }

  @override
  String distanceAboutKm(String n) {
    return '約 $n 公里';
  }

  @override
  String get planBackup => '備案';

  @override
  String stayCancelBy(String when) {
    return '取消期限 $when';
  }

  @override
  String alternativesCount(int n) {
    return '$n 個備案';
  }

  @override
  String leadMinutes(int n) {
    return '$n 分鐘前';
  }

  @override
  String leadHours(int n) {
    return '$n 小時前';
  }

  @override
  String leadHoursMinutes(int h, int m) {
    return '$h 小時 $m 分鐘前';
  }

  @override
  String yearMonth(String year, String month) {
    return '$year 年 $month 月';
  }

  @override
  String moveCarried(String items) {
    return '會一起搬：$items';
  }

  @override
  String moveToDate(String date) {
    return '移到 $date';
  }

  @override
  String pickOneKeep(String value) {
    return '留下：$value';
  }

  @override
  String minutesShort(int n) {
    return '$n 分';
  }

  @override
  String overlapWith(String time, String title) {
    return '⚠ 和 $time $title 重疊';
  }

  @override
  String shopDeleteMessage(String name, String extra) {
    return '「$name」會從筆記刪除$extra。';
  }

  @override
  String get shopMigrateIntro =>
      '選擇要從行程筆記搬走的代購項目：原位置會移除，內容、狀態與子行原樣搬過去。修改前會先把原檔備份到 .vault_trip/backups/。';

  @override
  String labelValue(String label, String value) {
    return '$label：$value';
  }

  @override
  String clearNamed(String label) {
    return '清除$label';
  }

  @override
  String get todoMigrateIntro =>
      '選擇要從其他區塊搬進來的核取項目：原位置會移除，勾選狀態與日期照舊。修改前會先把原檔備份到 .vault_trip/backups/。';

  @override
  String todoMigrateDue(String date) {
    return '替沒有日期的加上截止日：$date';
  }

  @override
  String homeTimeNote(String time, String home) {
    return '$time（台灣 $home）';
  }

  @override
  String overdueLabel(String date) {
    return '$date 已逾期';
  }

  @override
  String linkOpenFailed(String url) {
    return '無法開啟：$url';
  }

  @override
  String linkUnsupported(String url) {
    return '不支援的連結：$url';
  }

  @override
  String get folderCreateSchemaAsk =>
      '目前使用內建 schema。要在資料夾建立一份 schema.yml 方便日後調整嗎？（不會覆蓋任何檔案）';

  @override
  String folderCreateFailed(String error) {
    return '無法建立檔案：$error';
  }

  @override
  String folderRecognized(int itineraries, int places, int others) {
    return '辨識到：行程 $itineraries 份、景點清單 $places 份、其他 $others 份。';
  }

  @override
  String schemaStatusBroken(String error) {
    return 'schema.yml 無法使用，目前改用內建 schema（唯讀，不會覆蓋你的檔案）。\n$error';
  }

  @override
  String schemaStatusFolder(String version) {
    return '使用旅途資料夾內的 schema.yml（版本 $version）。';
  }

  @override
  String schemaMissingFields(String fields) {
    return '新版內建多了景點欄位：$fields。你的 schema.yml 還沒有，加入才會有對應功能。';
  }

  @override
  String timeTidyIntro(String standard) {
    return '把行首的時間統一成 $standard。只改時間那一段，其他文字不動；修改前會先把原檔備份到 .vault_trip/backups/。';
  }

  @override
  String get zoomSmall => '小';

  @override
  String get zoomMedium => '中';

  @override
  String get zoomLarge => '大';

  @override
  String dateThenTime(String date, String time) {
    return '$date$time';
  }

  @override
  String approxAmount(String amount) {
    return '約 $amount';
  }

  @override
  String get aiAgentTitle => '預設的 AI';

  @override
  String get aiProvideDownloadFile => '下載檔案';

  @override
  String aiProvideDownloaded(String name) {
    return '已存到「下載」資料夾：$name';
  }

  @override
  String aiProvideDownloadFailed(Object error) {
    return '存檔失敗：$error';
  }

  @override
  String aiProvideOtherAgentNote(String agent) {
    return '$agent 分享時不能選對話。要放進原本的對話，請複製貼上，或下載檔案後再附上。';
  }

  @override
  String get exportPdfDownload => '下載 PDF';

  @override
  String get aiTitleOverview => '旅途總覽';

  @override
  String get aiTitleShopping => '代購';

  @override
  String get aiTitleStays => '住宿';

  @override
  String aiTitlePlaces(String name) {
    return '景點 $name';
  }

  @override
  String aiTitlePlacesUnscheduled(String name) {
    return '景點 $name，還沒排的';
  }

  @override
  String get aiTitlePlaceLists => '景點清單';

  @override
  String aiMissingCode(String code) {
    return '代號 $code（名稱可能改過，請重新提供總覽）';
  }

  @override
  String get shopPaidSum => '實付總額（選填）';

  @override
  String get shopPaidSumHelp => '有折扣或免稅時照收據填；有填就以它為準，沒填用單項實付 × 數量';

  @override
  String shoppingBudgetTotal(String amount) {
    return '預算合計 $amount';
  }

  @override
  String shoppingBudgetEach(String each, String total) {
    return '單項預算 $each（共 $total）';
  }

  @override
  String shoppingPaidEach(String each, String total) {
    return '單項實付 $each（共 $total）';
  }

  @override
  String shoppingPaidSumAmount(String amount) {
    return '實付總額 $amount';
  }

  @override
  String get shoppingRenameTitle => '整理代購欄位名稱';

  @override
  String get shoppingRenameBody => '把舊筆記代購項目的「預算：」「實付：」改成「單項預算：」「單項實付：」，金額不變';

  @override
  String get shoppingRenameNothing => '沒有需要整理的代購欄位';

  @override
  String shoppingRenameAsk(int lines, int files) {
    return '$lines 行（$files 份筆記）還在用舊的「預算：」「實付：」。要改成「單項預算：」「單項實付：」嗎？金額不變，景點清單的預算不會動，原檔會先備份。';
  }

  @override
  String get shoppingRenameConfirm => '整理';

  @override
  String get shoppingRenameFailed => '整理失敗';

  @override
  String shoppingRenameFailedSuffix(int n, String error) {
    return '；$n 份筆記寫入失敗（$error）';
  }

  @override
  String shoppingRenameDone(int lines, int files, String path) {
    return '已整理 $lines 行（$files 份筆記），原檔備份在 $path';
  }

  @override
  String get dayViewMap => '地圖';

  @override
  String get mapNotScheduled => '還沒排進任何一天';

  @override
  String get mapPlaceDetails => '詳情';

  @override
  String get mapAddToDay => '加進當天';

  @override
  String dayMapStops(int count) {
    return '$count 站';
  }

  @override
  String dayStatusBeforeFirst(String name, String time) {
    return '下一站：$name，還有 $time';
  }

  @override
  String dayStatusAtStopNext(String here, String time, String name) {
    return '在$here，$time 到$name';
  }

  @override
  String dayStatusAtStop(String here) {
    return '在$here';
  }

  @override
  String dayStatusFree(String name, String time) {
    return '空檔，離$name還有 $time';
  }

  @override
  String dayStatusHeading(String name, String time) {
    return '往$name，還有 $time';
  }

  @override
  String dayStatusRideSoon(String time, String item) {
    return '再 $time：$item';
  }

  @override
  String dayStatusRiding(String item, String time) {
    return '$item，$time 抵達';
  }

  @override
  String dayStatusBusyNext(String item, String time, String name) {
    return '$item中，$time 到$name';
  }

  @override
  String dayStatusBusy(String item) {
    return '$item中';
  }

  @override
  String dayStatusUpcoming(String item, String time) {
    return '下一個：$item，還有 $time';
  }

  @override
  String get stayUnlinked => '沒對到景點清單，地圖檢視不會顯示這間';

  @override
  String get stayLinkTitle => '把這行改成景點連結？';

  @override
  String stayLinkSame(int count) {
    return '這份筆記有 $count 筆寫法相同的住宿，會一起改。';
  }

  @override
  String get stayLinkConfirm => '改成連結';

  @override
  String get dayStatusDone => '今天的行程結束了';

  @override
  String dayStatusAtStopHotel(String here, String hotel) {
    return '在$here，之後回$hotel';
  }

  @override
  String dayStatusDoneHotel(String hotel) {
    return '今天的行程結束了，今晚住$hotel';
  }

  @override
  String durationMinutes(int minutes) {
    return '$minutes 分鐘';
  }

  @override
  String durationHours(int hours) {
    return '$hours 小時';
  }

  @override
  String durationHoursMinutes(int hours, int minutes) {
    return '$hours 小時 $minutes 分';
  }
}

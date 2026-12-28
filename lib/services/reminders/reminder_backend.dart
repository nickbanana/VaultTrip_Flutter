import 'reminder_plan.dart';

/// 通知的系統端：排程（[ReminderScheduler]）加上權限、時區與點通知的處理。
/// Android 用 `flutter_local_notifications` 實作；其他平台與測試用不做事的版本。
abstract class ReminderBackend implements ReminderScheduler {
  /// 是否有這個平台的通知功能
  bool get supported;

  /// 初始化；[onOpen] 在使用者點通知時收到行程筆記路徑
  Future<void> init(void Function(String path) onOpen);

  /// 介面語言換了：更新系統設定裡看得到的文字（通知頻道的名稱與說明）
  Future<void> updateLanguage();

  /// 請求通知權限（Android 13 以上會跳系統對話框）。回傳是否已授予
  Future<bool> requestPermission();

  /// 讓排程用手機「現在」的時區，回傳排程實際用的時區代碼（查不到為 null）。
  /// 每次對帳前呼叫；和上次不同時，已排的提醒要重排。
  Future<String?> refreshTimezone();

  /// 是否可以排「精確」提醒（Android 12 以上要使用者在系統設定開啟「鬧鐘與提醒」）。
  /// 不行時提醒會退回不精確模式，可能晚幾分鐘。
  Future<bool> exactAlarmsAllowed();

  /// 開系統設定頁讓使用者允許精確鬧鐘。回來之後用 [exactAlarmsAllowed] 再查
  Future<void> requestExactAlarms();

  /// 開系統的電池最佳化設定頁，讓使用者把本 app 設成「不限制」
  Future<void> openBatterySettings();

  /// 用手機內建的時鐘 app 設一個鬧鐘（不分品牌的標準 intent）。
  /// 只能設時和分，會響在下一個到來的那一刻；設好之後 app 管不到。回傳是否送出
  Future<bool> addPhoneAlarm({
    required int hour,
    required int minute,
    required String label,
  });

  /// 因為點通知而啟動 app 時，要開的行程筆記路徑；否則 null
  Future<String?> launchPath();
}

/// 不支援通知的平台（以及測試預設值）：什麼都不做
class NoopReminderBackend implements ReminderBackend {
  const NoopReminderBackend();

  @override
  bool get supported => false;
  @override
  Future<void> init(void Function(String path) onOpen) async {}
  @override
  Future<void> updateLanguage() async {}
  @override
  Future<bool> requestPermission() async => false;
  @override
  Future<String?> refreshTimezone() async => null;
  @override
  Future<String?> launchPath() async => null;
  @override
  Future<bool> exactAlarmsAllowed() async => false;
  @override
  Future<void> requestExactAlarms() async {}
  @override
  Future<void> openBatterySettings() async {}
  @override
  Future<bool> addPhoneAlarm({
    required int hour,
    required int minute,
    required String label,
  }) async => false;
  @override
  Future<List<PlannedReminder>> pending() async => const [];
  @override
  Future<void> schedule(PlannedReminder reminder) async {}
  @override
  Future<void> cancel(int id) async {}
}

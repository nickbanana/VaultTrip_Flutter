import 'reminder_plan.dart';

/// 通知的系統端：排程（[ReminderScheduler]）加上權限、時區與點通知的處理。
/// Android 用 `flutter_local_notifications` 實作；其他平台與測試用不做事的版本。
abstract class ReminderBackend implements ReminderScheduler {
  /// 是否有這個平台的通知功能
  bool get supported;

  /// 初始化；[onOpen] 在使用者點通知時收到行程筆記路徑
  Future<void> init(void Function(String path) onOpen);

  /// 通知權限目前是否已授予
  Future<bool> permissionGranted();

  /// 請求通知權限（Android 13 以上會跳系統對話框）。回傳是否已授予
  Future<bool> requestPermission();

  /// 讓排程用手機「現在」的時區。每次對帳前呼叫，才會跟著換時區
  Future<void> refreshTimezone();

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
  Future<bool> permissionGranted() async => false;
  @override
  Future<bool> requestPermission() async => false;
  @override
  Future<void> refreshTimezone() async {}
  @override
  Future<String?> launchPath() async => null;
  @override
  Future<List<PlannedReminder>> pending() async => const [];
  @override
  Future<void> schedule(PlannedReminder reminder) async {}
  @override
  Future<void> cancel(int id) async {}
}

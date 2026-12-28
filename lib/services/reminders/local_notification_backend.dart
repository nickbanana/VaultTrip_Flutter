import 'package:android_intent_plus/android_intent.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/timezone.dart' as tz;

import 'package:vault_trip/l10n/app_localizations.dart';
import 'package:vault_trip/l10n/zh_l10n.dart';

import 'reminder_backend.dart';
import 'reminder_payload.dart';
import 'reminder_plan.dart';
import 'reminder_time.dart';

const _channelId = 'todo_reminders';

/// 排程方式。有精確鬧鐘權限就用鬧鐘等級（`setAlarmClock`）：
/// 有些手機（ASUS，Android 16 實測）螢幕關閉時會扣住一般的精確鬧鐘，
/// 可能晚好幾分鐘，鬧鐘等級不受影響。代價是狀態列會出現鬧鐘圖示。
AndroidScheduleMode reminderScheduleMode({required bool exact}) => exact
    ? AndroidScheduleMode.alarmClock
    : AndroidScheduleMode.inexactAllowWhileIdle;

/// Android 的實作：本機排程通知。使用者允許「鬧鐘與提醒」（精確鬧鐘）就準時，
/// 沒有就退回不精確模式（可能晚幾分鐘）。
class LocalNotificationBackend implements ReminderBackend {
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  /// 通知頻道的名稱與說明用的語言（每次取目前的介面語言）
  final AppLocalizations Function() l10n;

  LocalNotificationBackend({AppLocalizations Function()? l10n})
    : l10n = l10n ?? (() => zhL10n);

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  @override
  bool get supported => true;

  @override
  Future<void> init(void Function(String path) onOpen) async {
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
      onDidReceiveNotificationResponse: (response) {
        final p = decodeReminderPayload(response.payload);
        if (p != null) onOpen(p.path);
      },
    );
    // 主動建立通知頻道：不然要等到第一則通知排程或送出才有，
    // 系統設定的 app 通知頁會顯示「未發布任何通知」，看不出是否正常
    await updateLanguage();
  }

  /// 建立通知頻道；已經有的話，系統只更新名稱與說明
  @override
  Future<void> updateLanguage() async {
    await _android?.createNotificationChannel(
      AndroidNotificationChannel(
        _channelId,
        l10n().reminderTitle,
        description: l10n().notifyChannelDescription,
        importance: Importance.high,
      ),
    );
  }

  @override
  Future<bool> requestPermission() async =>
      await _android?.requestNotificationsPermission() ?? false;

  @override
  Future<bool> exactAlarmsAllowed() async =>
      await _android?.canScheduleExactNotifications() ?? false;

  @override
  Future<void> requestExactAlarms() async =>
      await _android?.requestExactAlarmsPermission();

  @override
  Future<void> openBatterySettings() => const AndroidIntent(
    action: 'android.settings.IGNORE_BATTERY_OPTIMIZATION_SETTINGS',
  ).launch();

  @override
  Future<bool> addPhoneAlarm({
    required int hour,
    required int minute,
    required String label,
  }) async {
    try {
      await AndroidIntent(
        action: 'android.intent.action.SET_ALARM',
        arguments: <String, dynamic>{
          'android.intent.extra.alarm.HOUR': hour,
          'android.intent.extra.alarm.MINUTES': minute,
          'android.intent.extra.alarm.MESSAGE': label,
          // 各家時鐘不一定遵守；不遵守就會跳出時鐘畫面讓使用者確認
          'android.intent.extra.alarm.SKIP_UI': true,
        },
      ).launch();
      return true;
    } catch (_) {
      // 沒有時鐘 app 接這個 intent
      return false;
    }
  }

  @override
  Future<String?> refreshTimezone() async {
    ensureTimezonesLoaded();
    final info = await FlutterTimezone.getLocalTimezone();
    try {
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } on tz.LocationNotFoundException {
      // 認不得的時區代碼：沿用上一次的設定
    }
    return tz.local.name;
  }

  @override
  Future<String?> launchPath() async {
    final details = await _plugin.getNotificationAppLaunchDetails();
    if (details?.didNotificationLaunchApp != true) return null;
    return decodeReminderPayload(details!.notificationResponse?.payload)?.path;
  }

  @override
  Future<List<PlannedReminder>> pending() async {
    final result = <PlannedReminder>[];
    for (final p in await _plugin.pendingNotificationRequests()) {
      final r = reminderFromPending(
        id: p.id,
        title: p.title,
        body: p.body,
        payload: p.payload,
      );
      if (r != null) {
        result.add(r);
      } else {
        // 不是我們排的、或格式壞掉的待發通知：取消，避免殘留
        await _plugin.cancel(id: p.id);
      }
    }
    return result;
  }

  @override
  Future<void> schedule(PlannedReminder r) async {
    // 查不到或沒權限就退回不精確，不然系統會丟例外、整個提醒排不進去
    final exact = await exactAlarmsAllowed();
    await _plugin.zonedSchedule(
      id: r.id,
      title: r.title,
      body: r.body,
      payload: encodeReminderPayload(r.payload, r.at, zone: r.zone),
      scheduledDate: _scheduledDate(r),
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          l10n().reminderTitle,
          channelDescription: l10n().notifyChannelDescription,
          importance: Importance.high,
          priority: Priority.high,
        ),
      ),
      androidScheduleMode: reminderScheduleMode(exact: exact),
    );
  }

  /// 排程的時間點：有標時區就用那個時區，否則用手機當下的時區
  tz.TZDateTime _scheduledDate(PlannedReminder r) {
    ensureTimezonesLoaded();
    var location = tz.local;
    if (r.zone != null) {
      try {
        location = tz.getLocation(r.zone!);
      } on tz.LocationNotFoundException {
        // 認不得的時區代碼：當作手機時區
      }
    }
    return tz.TZDateTime(
      location,
      r.at.year,
      r.at.month,
      r.at.day,
      r.at.hour,
      r.at.minute,
    );
  }

  @override
  Future<void> cancel(int id) => _plugin.cancel(id: id);
}

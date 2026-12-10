import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'reminder_backend.dart';
import 'reminder_payload.dart';
import 'reminder_plan.dart';

const _channelId = 'todo_reminders';

/// Android 的實作：本機排程通知，一般通知、不精確（可能晚幾分鐘），
/// 所以不需要「精確鬧鐘」權限。
class LocalNotificationBackend implements ReminderBackend {
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _timezonesLoaded = false;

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
    await _android?.createNotificationChannel(
      const AndroidNotificationChannel(
        _channelId,
        '待辦提醒',
        description: '行程待辦事項的提醒',
        importance: Importance.high,
      ),
    );
  }

  @override
  Future<bool> permissionGranted() async =>
      await _android?.areNotificationsEnabled() ?? false;

  @override
  Future<bool> requestPermission() async =>
      await _android?.requestNotificationsPermission() ?? false;

  @override
  Future<void> refreshTimezone() async {
    if (!_timezonesLoaded) {
      tzdata.initializeTimeZones();
      _timezonesLoaded = true;
    }
    final info = await FlutterTimezone.getLocalTimezone();
    try {
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } on tz.LocationNotFoundException {
      // 認不得的時區代碼：沿用上一次的設定
    }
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
  Future<void> schedule(PlannedReminder r) => _plugin.zonedSchedule(
    id: r.id,
    title: r.title,
    body: r.body,
    payload: encodeReminderPayload(r.payload, r.at),
    scheduledDate: tz.TZDateTime(
      tz.local,
      r.at.year,
      r.at.month,
      r.at.day,
      r.at.hour,
      r.at.minute,
    ),
    notificationDetails: const NotificationDetails(
      android: AndroidNotificationDetails(
        _channelId,
        '待辦提醒',
        channelDescription: '行程待辦事項的提醒',
        importance: Importance.high,
        priority: Priority.high,
      ),
    ),
    androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
  );

  @override
  Future<void> cancel(int id) => _plugin.cancel(id: id);
}

import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vault_trip/providers/locale_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/services/itinerary/note_stays.dart';
import 'package:vault_trip/services/itinerary/note_todos.dart';
import 'package:vault_trip/services/reminders/local_notification_backend.dart';
import 'package:vault_trip/services/reminders/reminder_backend.dart';
import 'package:vault_trip/services/reminders/reminder_plan.dart';
import 'package:vault_trip/services/reminders/reminder_time.dart';

const String _enabledKey = 'todo_reminders_enabled';

/// 上一次排程用的是不是精確模式；變了（使用者開或關了精確鬧鐘權限）就要全部重排。
/// 精確模式的排程方式改了就換一個 key：舊版排好的提醒查不到記錄，更新後會重排一次。
/// （舊的 `todo_reminders_scheduled_exact` 是改用鬧鐘等級之前的記錄。）
const String _exactKey = 'todo_reminders_scheduled_alarm_clock';

/// 上一次排程用的手機時區。沒標時區的提醒跟著手機，換了時區就要全部重排：
/// 待辦寫的「08:30」沒變，對帳看不出來，但已經是另一個時間點。
/// 沒開 app 時由 Android 端的 `TimezoneChangedReceiver` 處理。
const String _zoneKey = 'todo_reminders_scheduled_zone';

/// 「加到手機鬧鐘」的結果
enum PhoneAlarmResult { added, outOfRange, unavailable }

/// 精確鬧鐘權限現在有沒有開。設定頁用；從系統設定回到 app 時要 invalidate
final exactAlarmsAllowedProvider = FutureProvider<bool>(
  (ref) => ref.read(reminderBackendProvider).exactAlarmsAllowed(),
);

/// 通知的系統端。只有 Android 有實作；其他平台與測試預設不做事，測試可以 override。
/// 用真正的作業系統判斷，不看 `defaultTargetPlatform`（widget 測試裡它預設是 Android）。
final reminderBackendProvider = Provider<ReminderBackend>(
  (ref) => !kIsWeb && Platform.isAndroid
      ? LocalNotificationBackend(
          l10n: () => currentL10n(ref.read(languageProvider)),
        )
      : const NoopReminderBackend(),
);

/// 使用者有沒有開啟待辦提醒（預設關閉；開啟時才會請求通知權限）
class RemindersEnabledNotifier extends AsyncNotifier<bool> {
  @override
  Future<bool> build() async {
    try {
      return await SharedPreferencesAsync().getBool(_enabledKey) ?? false;
    } catch (e) {
      debugPrint('讀取提醒設定失敗：$e');
      return false;
    }
  }

  Future<void> save(bool value) async {
    // 先等第一次讀取完成，否則它晚到的結果會蓋掉這裡設定的值
    await future;
    state = AsyncData(value);
    try {
      await SharedPreferencesAsync().setBool(_enabledKey, value);
    } catch (e) {
      debugPrint('儲存提醒設定失敗：$e');
    }
  }
}

final remindersEnabledProvider =
    AsyncNotifierProvider<RemindersEnabledNotifier, bool>(
      RemindersEnabledNotifier.new,
    );

/// 把檔案裡的待辦提醒和系統排程對齊
class ReminderController {
  final Ref ref;
  ReminderController(this.ref);

  Future<void> _queue = Future.value();

  /// 重新算出該有的提醒並對帳。同時多次呼叫會排隊依序做；失敗只記錄，不影響畫面。
  Future<void> sync() {
    final run = _queue.then((_) => _sync());
    _queue = run.catchError((Object e) {
      debugPrint('同步待辦提醒失敗：$e');
    });
    return _queue;
  }

  /// 介面語言換了：通知頻道換成新語言；已排的通知標題還是舊語言，全部取消再重排
  Future<void> resyncForLanguage() {
    final run = _queue.then((_) async {
      final backend = ref.read(reminderBackendProvider);
      if (!backend.supported) return;
      await backend.updateLanguage();
      await reconcileReminders(backend, const []);
      await _sync();
    });
    _queue = run.catchError((Object e) {
      debugPrint('語言切換後重排提醒失敗：$e');
    });
    return _queue;
  }

  Future<void> _sync() async {
    final backend = ref.read(reminderBackendProvider);
    if (!backend.supported) return;
    final enabled = await ref.read(remindersEnabledProvider.future);
    final zone = await backend.refreshTimezone();
    if (!enabled) {
      await reconcileReminders(backend, const []);
      return;
    }
    await _clearIfOutdated(backend, zone);
    final parsed = await ref.read(parsedNotesProvider.future);
    final schema = (await ref.read(schemaStatusProvider.future)).schema;
    final notes = parsed.notes.whereType<ItineraryNote>().toList();
    await reconcileReminders(
      backend,
      planReminders(
        collectTodos(notes, schema),
        DateTime.now(),
        stays: collectStays(notes, schema),
        l10n: currentL10n(ref.read(languageProvider)),
      ),
    );
  }

  /// 精確／不精確模式或手機時區 [zone] 和上次排程時不同：已排的提醒全部取消，
  /// 接著由對帳重排
  Future<void> _clearIfOutdated(ReminderBackend backend, String? zone) async {
    try {
      final exact = await backend.exactAlarmsAllowed();
      final prefs = SharedPreferencesAsync();
      final sameZone = zone == null || await prefs.getString(_zoneKey) == zone;
      if (sameZone && await prefs.getBool(_exactKey) == exact) return;
      await reconcileReminders(backend, const []);
      await prefs.setBool(_exactKey, exact);
      if (zone != null) await prefs.setString(_zoneKey, zone);
    } catch (e) {
      debugPrint('檢查精確鬧鐘模式與時區失敗：$e');
    }
  }

  /// 在手機內建時鐘設一個鬧鐘，時間取自提醒 [at]（時區 [zone]）。
  /// 內建鬧鐘只有時和分，所以超過 24 小時或已過去的提醒回傳 [PhoneAlarmResult.outOfRange]
  Future<PhoneAlarmResult> addPhoneAlarm({
    required DateTime at,
    String? zone,
    required String label,
  }) async {
    final time = phoneAlarmTime(at, zone, DateTime.now());
    if (time == null) return PhoneAlarmResult.outOfRange;
    final ok = await ref
        .read(reminderBackendProvider)
        .addPhoneAlarm(hour: time.hour, minute: time.minute, label: label);
    return ok ? PhoneAlarmResult.added : PhoneAlarmResult.unavailable;
  }

  /// 開啟或關閉提醒。開啟時先請求通知權限，沒授予就不開，回傳是否已開啟。
  Future<bool> setEnabled(bool value) async {
    final backend = ref.read(reminderBackendProvider);
    if (value && !await backend.requestPermission()) return false;
    await ref.read(remindersEnabledProvider.notifier).save(value);
    await sync();
    return value;
  }
}

final reminderControllerProvider = Provider<ReminderController>(
  ReminderController.new,
);

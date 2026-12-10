import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vault_trip/models/parsed_notes.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/services/itinerary/note_todos.dart';
import 'package:vault_trip/services/reminders/local_notification_backend.dart';
import 'package:vault_trip/services/reminders/reminder_backend.dart';
import 'package:vault_trip/services/reminders/reminder_plan.dart';

const String _enabledKey = 'todo_reminders_enabled';

/// 通知的系統端。只有 Android 有實作；其他平台與測試預設不做事，測試可以 override。
/// 用真正的作業系統判斷，不看 `defaultTargetPlatform`（widget 測試裡它預設是 Android）。
final reminderBackendProvider = Provider<ReminderBackend>(
  (ref) => !kIsWeb && Platform.isAndroid
      ? LocalNotificationBackend()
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

  Future<void> _sync() async {
    final backend = ref.read(reminderBackendProvider);
    if (!backend.supported) return;
    final enabled = await ref.read(remindersEnabledProvider.future);
    await backend.refreshTimezone();
    if (!enabled) {
      await reconcileReminders(backend, const []);
      return;
    }
    final parsed = await ref.read(parsedNotesProvider.future);
    final schema = (await ref.read(schemaStatusProvider.future)).schema;
    final todos = collectTodos(parsed.notes.whereType<ItineraryNote>(), schema);
    await reconcileReminders(backend, planReminders(todos, DateTime.now()));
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

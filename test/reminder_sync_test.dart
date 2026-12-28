import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart'
    show AndroidScheduleMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:vault_trip/providers/parsed_notes_provider.dart';
import 'package:vault_trip/providers/reminder_provider.dart';
import 'package:vault_trip/providers/schema_provider.dart';
import 'package:vault_trip/providers/settings_provider.dart';
import 'package:vault_trip/services/reminders/local_notification_backend.dart';
import 'package:vault_trip/services/reminders/reminder_backend.dart';

import 'reminders/reminder_plan_test.dart' show FakeScheduler;
import 'support/fakes.dart';

class FakeBackend extends FakeScheduler implements ReminderBackend {
  bool grant = true;
  int tzRefreshes = 0;

  /// 手機的時區
  String zone = 'Asia/Taipei';

  @override
  bool get supported => true;
  @override
  Future<void> init(void Function(String path) onOpen) async {}
  int languageUpdates = 0;
  @override
  Future<void> updateLanguage() async => languageUpdates++;
  @override
  Future<bool> requestPermission() async => grant;
  @override
  Future<String?> refreshTimezone() async {
    tzRefreshes++;
    return zone;
  }

  @override
  Future<String?> launchPath() async => null;
  bool exact = false;
  final alarms = <(int, int, String)>[];
  @override
  Future<bool> exactAlarmsAllowed() async => exact;
  @override
  Future<void> requestExactAlarms() async {}
  @override
  Future<void> openBatterySettings() async {}
  @override
  Future<bool> addPhoneAlarm({
    required int hour,
    required int minute,
    required String label,
  }) async {
    alarms.add((hour, minute, label));
    return true;
  }
}

void main() {
  late Directory vault;
  late File trip;
  late FakeBackend backend;

  setUp(() async {
    vault = await Directory.systemTemp.createTemp('vault_trip_reminder');
    addTearDown(() => vault.delete(recursive: true));
    final soon = DateTime.now().add(const Duration(days: 3));
    final ymd =
        '${soon.year}-${soon.month.toString().padLeft(2, '0')}-${soon.day.toString().padLeft(2, '0')}';
    trip = File('${vault.path}/trip.md')
      ..writeAsStringSync(
        '# 行程\n\n## 📋 行程概要\n\n\n### 📆 2025/10/18（六）\n- 早餐\n\n'
        '## ✅ 待辦事項\n\n'
        '- [ ] 買 Suica ⏰ $ymd 08:30\n'
        '- [x] 已做完 ⏰ $ymd 09:00\n'
        '- [ ] 沒提醒\n',
      );
    backend = FakeBackend();
  });

  ProviderContainer container() {
    final c = ProviderContainer(
      overrides: [
        settingsProvider.overrideWith(() => FakeSettings(vault.path)),
        builtInSchemaSourceProvider.overrideWith(
          (ref) async => builtInSchemaSource,
        ),
        reminderBackendProvider.overrideWithValue(backend),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  test('預設關閉：同步時什麼都不排', () async {
    final c = container();
    await c.read(reminderControllerProvider).sync();
    expect(backend.store, isEmpty);
    expect(backend.tzRefreshes, 1);
  });

  test('開啟：只排未完成且有提醒的；關閉後全部取消', () async {
    final c = container();
    final ctl = c.read(reminderControllerProvider);
    expect(await ctl.setEnabled(true), isTrue);
    expect(backend.store.length, 1);
    final r = backend.store.values.single;
    expect(r.title, '買 Suica');
    expect(r.at.hour, 8);
    expect(r.at.minute, 30);
    expect(r.payload, endsWith('trip.md'));

    expect(await ctl.setEnabled(false), isFalse);
    expect(backend.store, isEmpty);
  });

  test('沒有通知權限：不開啟、不排程', () async {
    backend.grant = false;
    final c = container();
    expect(await c.read(reminderControllerProvider).setEnabled(true), isFalse);
    expect(await c.read(remindersEnabledProvider.future), isFalse);
    expect(backend.store, isEmpty);
  });

  test('換介面語言：更新通知頻道的文字，提醒重排；提醒關著也更新頻道', () async {
    final c = container();
    final ctl = c.read(reminderControllerProvider);
    await ctl.resyncForLanguage();
    expect(backend.languageUpdates, 1);
    expect(backend.store, isEmpty);

    await ctl.setEnabled(true);
    final id = backend.store.keys.single;
    backend.log.clear();
    await ctl.resyncForLanguage();
    expect(backend.languageUpdates, 2);
    expect(backend.log, ['cancel $id', 'schedule $id']);
  });

  test('檔案改了待辦再同步：取消舊的、補上新的；沒變就不動', () async {
    final c = container();
    final ctl = c.read(reminderControllerProvider);
    await ctl.setEnabled(true);
    final first = backend.store.keys.single;
    backend.log.clear();
    await ctl.sync();
    expect(backend.log, isEmpty);

    // 完成待辦（只改方括號）
    trip.writeAsStringSync(
      trip.readAsStringSync().replaceFirst('- [ ] 買 Suica', '- [x] 買 Suica'),
    );
    await c.read(parsedNotesProvider.notifier).updateNotes();
    await ctl.sync();
    expect(backend.store, isEmpty);
    expect(backend.log, contains('cancel $first'));
  });

  test('精確鬧鐘權限開關後：已排的提醒全部重排', () async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    final c = container();
    final ctl = c.read(reminderControllerProvider);
    await ctl.setEnabled(true);
    final id = backend.store.keys.single;
    backend.log.clear();
    await ctl.sync();
    expect(backend.log, isEmpty, reason: '模式沒變就不動');

    backend.exact = true;
    await ctl.sync();
    expect(backend.log, ['cancel $id', 'schedule $id']);
    backend.log.clear();
    await ctl.sync();
    expect(backend.log, isEmpty);
  });

  test('手機換時區後打開 app：已排的提醒全部重排', () async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    final c = container();
    final ctl = c.read(reminderControllerProvider);
    await ctl.setEnabled(true);
    final id = backend.store.keys.single;
    backend.log.clear();
    await ctl.sync();
    expect(backend.log, isEmpty, reason: '時區沒變就不動');

    // 待辦寫的時間沒變，但同樣的 08:30 已經是另一個時間點
    backend.zone = 'Asia/Tokyo';
    await ctl.sync();
    expect(backend.log, ['cancel $id', 'schedule $id']);
    backend.log.clear();
    await ctl.sync();
    expect(backend.log, isEmpty);
  });

  test('時區和精確模式同時變：只重排一次', () async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    final c = container();
    final ctl = c.read(reminderControllerProvider);
    await ctl.setEnabled(true);
    final id = backend.store.keys.single;
    backend.log.clear();
    backend
      ..zone = 'Asia/Tokyo'
      ..exact = true;
    await ctl.sync();
    expect(backend.log, ['cancel $id', 'schedule $id']);
  });

  test('有精確鬧鐘權限就用鬧鐘等級排程；沒有就退回不精確', () {
    expect(reminderScheduleMode(exact: true), AndroidScheduleMode.alarmClock);
    expect(
      reminderScheduleMode(exact: false),
      AndroidScheduleMode.inexactAllowWhileIdle,
    );
  });

  test('從舊版更新：用舊方式排好的精確提醒會重排一次', () async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    backend.exact = true;
    final c = container();
    final ctl = c.read(reminderControllerProvider);
    await ctl.setEnabled(true);
    final id = backend.store.keys.single;

    // 舊版留下的狀態：只記了「已用精確模式排程」，沒有鬧鐘等級的記錄
    final prefs = SharedPreferencesAsync();
    await prefs.clear();
    await prefs.setBool('todo_reminders_scheduled_exact', true);
    backend.log.clear();
    await ctl.sync();
    expect(backend.log, ['cancel $id', 'schedule $id']);
    backend.log.clear();
    await ctl.sync();
    expect(backend.log, isEmpty, reason: '只重排一次');
  });

  test('加到手機鬧鐘：24 小時內送出時和分；超過或已過去不送', () async {
    final c = container();
    final ctl = c.read(reminderControllerProvider);
    final soon = DateTime.now().add(const Duration(hours: 3));
    final at = DateTime(
      soon.year,
      soon.month,
      soon.day,
      soon.hour,
      soon.minute,
    );
    // 剛好整分，之後的 now 一定比 at 早（at 最多比 soon 早不到一分鐘，仍在 2 小時以上之後）
    expect(
      await ctl.addPhoneAlarm(at: at, label: '早班車'),
      PhoneAlarmResult.added,
    );
    expect(backend.alarms.single, (at.hour, at.minute, '早班車'));

    expect(
      await ctl.addPhoneAlarm(
        at: DateTime.now().add(const Duration(days: 2)),
        label: 'x',
      ),
      PhoneAlarmResult.outOfRange,
    );
    expect(
      await ctl.addPhoneAlarm(
        at: DateTime.now().subtract(const Duration(hours: 1)),
        label: 'x',
      ),
      PhoneAlarmResult.outOfRange,
    );
    expect(backend.alarms.length, 1);
  });
}
